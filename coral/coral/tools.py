"""The agent's own tools. Four, on purpose: a small model picks well among few.

    read     a file, with line numbers, or what a folder holds
    search   text in files (a regular expression), or files by name
    edit     replace an exact piece of a file, or make a new one
    shell    a command, in the sandbox (sandbox.py); `outside` leaves it, and asks

With the web on (Settings.web), two more: `web_search` and `fetch`, a page as text (web.py). `todo`
(a visible plan) can be turned on (Settings.extra_tools). What else a session has (skills, subagents, memory, MCP, the computer,
pictures) comes from their own modules and only when there's something to use.
"""
from __future__ import annotations

import ast
import asyncio
import codecs
import difflib
import fnmatch
import json
import os
import re
import shutil
import signal
import tempfile
from pathlib import Path

import httpx

from . import context, sandbox, web

MAX_OUT = 8000                 # characters of a tool's output the model gets (Settings.tool_output)
KEEP_OUT = 2_000_000           # characters of a command's output kept at all
SKIP_DIRS = {".git", "node_modules", "__pycache__", ".venv", "venv", ".mypy_cache", "dist", "build", ".next", "target", ".cache"}


def _fn(name, desc, props, required=()):
    return {"type": "function", "function": {"name": name, "description": desc, "parameters": {
        "type": "object", "properties": props, "required": list(required), "additionalProperties": False}}}


S, I, B = {"type": "string"}, {"type": "integer"}, {"type": "boolean"}
SCHEMAS = [
    _fn("read", "Read a file (numbered lines) or list a folder.",
        {"path": S, "offset": I | {"description": "first line, from 1"}, "limit": I | {"description": "how many lines"}}, ["path"]),
    _fn("search", "Search file contents with a regular expression, or find files by name with only `files`.",
        {"pattern": S | {"description": "regular expression"}, "files": S | {"description": "file names, like *.py or src/**/*.ts"},
         "path": S | {"description": "folder to look in"}, "ignore_case": B}),
    _fn("edit", "Replace an exact piece of a file. `old` is copied from the file and appears once in it (or set all). "
        "To make a new file, leave `old` empty.",
        {"path": S, "old": S, "new": S, "all": B | {"description": "replace every occurrence"}}, ["path", "old", "new"]),
    _fn("shell", "Run a bash command in the folder: tests, builds, git. It's sandboxed: no network, only the folder can change.",
        {"command": S, "timeout": I | {"description": "seconds, 120 by default"},
         "outside": B | {"description": "needs the network or to write elsewhere: runs unsandboxed, the user is asked"}}, ["command"]),
]
WEB = [
    _fn("web_search", "Search the web. Gives titles, addresses and a line of each page; read the best ones with fetch.",
        {"query": S | {"description": "a few words, as in a search engine"}}, ["query"]),
    _fn("fetch", "Read a web page or a PDF as text. Use an address from web_search, a page or the user.",
        {"url": S, "offset": I | {"description": "where to go on in a long page"},
         "links": B | {"description": "list the page's links instead of its text"}}, ["url"]),
]
EXTRA = {
    "todo": _fn("todo", "Replace the visible plan, for work of several steps. One item in_progress at a time.",
                {"todos": {"type": "array", "items": {"type": "object", "properties": {
                    "content": S, "status": {"type": "string", "enum": ["pending", "in_progress", "completed"]}},
                    "required": ["content", "status"]}}}, ["todos"]),
}


class Workspace:
    def __init__(self, cwd: Path):
        self.cwd = cwd.resolve()
        self.todos: list[dict] = []
        self.limit = MAX_OUT
        self.sandbox = True                # wanted (Settings.sandbox); used when it works here
        self.network = False
        self.writable: list[str] = []
        self.timeout = 120
        self.outputs: Path | None = None   # where output that was cut is kept whole
        self.on_output = None              # called with a command's output as it comes
        self._n = 0
        self.changed: list[Path] = []      # files edited since it was last emptied
        self.searxng = ""                  # where web_search asks, instead of DuckDuckGo
        self.seen: set[str] = set()        # addresses that came from the person, a search or a page (web.key)
        self._pages: dict[str, web.Page] = {}

    def path(self, p: str | None) -> Path:
        q = Path(os.path.expanduser(p or "."))
        return (q if q.is_absolute() else self.cwd / q).resolve()

    def inside(self, p: Path) -> bool:
        return p == self.cwd or self.cwd in p.parents

    def short(self, p: Path) -> str:
        return str(p.relative_to(self.cwd)) if self.inside(p) and p != self.cwd else str(p)

    @property
    def sandboxed(self) -> bool:
        return self.sandbox and sandbox.ok()[0]

    # ── what a use will do, for the person who's asked ──────────────────
    def preview(self, name: str, a: dict) -> str:
        try:
            if name == "edit":
                p = self.path(a.get("path"))
                old = p.read_text(errors="replace") if p.is_file() else ""
                new, err = self._replaced(p, old, a.get("old", ""), a.get("new", ""), bool(a.get("all")))
                return err or diff(old, new, p.name) or "(no change)"
            if name == "shell":
                return "$ " + a.get("command", "")
        except (OSError, ValueError) as e:
            return f"(no preview: {e})"
        return "\n".join(f"{k}: {v if isinstance(v, str) else json.dumps(v)}" for k, v in a.items())[:4000]

    # ── running them ────────────────────────────────────────────────────
    async def run(self, name: str, a: dict, readonly: bool = False) -> str:
        fn = getattr(self, "t_" + name, None)
        if not fn:
            return f"ERROR: there's no tool called {name}"
        try:
            out = await (fn(**a, readonly=readonly) if name == "shell" else fn(**a))
        except UnicodeDecodeError:
            return "ERROR: that file isn't text"
        except re.error as e:
            return f"ERROR: that isn't a valid regular expression: {e}"
        except (OSError, httpx.HTTPError, ValueError) as e:
            return f"ERROR: {getattr(e, 'strerror', None) or e or type(e).__name__}"
        if len(out) <= self.limit:
            return out
        self._n += 1
        return context.clip(out, self.limit, self.outputs / f"{self._n}-{name}.txt" if self.outputs and name not in ("read", "fetch") else None)

    async def t_read(self, path, offset=1, limit=0):
        p = self.path(path)
        if p.is_dir():
            return self._list(p)
        if not p.exists():
            near = difflib.get_close_matches(p.name, [x.name for x in p.parent.iterdir()] if p.parent.is_dir() else [], 3, 0.5)
            return f"ERROR: {path} doesn't exist." + (f" Close to it: {', '.join(near)}" if near else "")
        data = p.read_bytes()
        if b"\0" in data[:4096]:
            return f"ERROR: {path} isn't text ({_hsize(len(data))})"
        lines = data.decode(errors="replace").splitlines()
        start = max(1, int(offset or 1))
        rows, used = [], 0
        for i, line in enumerate(lines[start - 1:start - 1 + (int(limit or 0) or 2000)], start):
            row = f"{i:>5}\t{line if len(line) <= 1000 else line[:1000] + ' … (a longer line)'}"
            used += len(row) + 1
            if used > self.limit - 200 and rows:
                break
            rows.append(row)
        end = start - 1 + len(rows)
        if not lines:
            return "(empty file)"
        if not rows:
            return f"ERROR: the file has {len(lines)} lines"
        return "\n".join(rows) + (f"\n… lines {start}–{end} of {len(lines)}. Go on with offset {end + 1}." if end < len(lines) else "")

    def _list(self, p: Path) -> str:
        rows = [e.name + "/" if e.is_dir() else f"{e.name}  {_hsize(e.stat().st_size) if e.exists() else '(broken link)'}"
                for e in sorted(p.iterdir(), key=lambda x: (not x.is_dir(), x.name.lower()))]
        more = f"\n… and {len(rows) - 200} more" if len(rows) > 200 else ""
        return f"{self.short(p)}:\n" + "\n".join(rows[:200]) + more if rows else f"{self.short(p)} is empty"

    async def t_search(self, pattern="", files="", path=".", ignore_case=False):
        root = self.path(path)
        if not root.exists():
            return f"ERROR: {path} doesn't exist"
        if not pattern:
            if not files:
                return "ERROR: give a pattern (text in files) or files (names)"
            hits = await asyncio.to_thread(self._names, root, files)
            return "\n".join(hits[:200]) + (f"\n… and {len(hits) - 200} more" if len(hits) > 200 else "") if hits else "Nothing found."
        rg = shutil.which("rg")
        if rg:
            cmd = [rg, "-n", "--no-heading", "--color=never", "-m", "40", "--max-columns", "240", "--max-columns-preview", "--sort", "path"]
            cmd += (["-i"] if ignore_case else ["-S"]) + (["-g", files] if files else []) + ["-e", pattern, "--", str(root)]
            p = await asyncio.create_subprocess_exec(*cmd, stdin=asyncio.subprocess.DEVNULL, stdout=asyncio.subprocess.PIPE, stderr=asyncio.subprocess.PIPE)
            try:
                out, err = await asyncio.wait_for(p.communicate(), 60)
            except BaseException:
                p.kill()
                raise
            text = out.decode(errors="replace").replace(str(self.cwd) + "/", "")
            if text:
                return text.rstrip()
            msg = err.decode(errors="replace").strip()
            return "ERROR: " + msg[:600] if p.returncode == 2 and msg else "Nothing found."
        return await asyncio.to_thread(self._grep, root, re.compile(pattern, re.I if ignore_case else 0), files)

    def _walk(self, root: Path):
        if root.is_file():
            yield root
            return
        for dp, dns, fns in os.walk(root):
            dns[:] = sorted(d for d in dns if d not in SKIP_DIRS and not d.startswith("."))
            for f in sorted(fns):
                yield Path(dp) / f

    def _names(self, root: Path, files: str) -> list[str]:
        from .permissions import glob
        rx = glob(files if "/" in files or files.startswith("**") else "**/" + files)
        hits = [p for p in self._walk(root) if rx.match(str(p.relative_to(root) if p != root else p.name))]
        hits.sort(key=lambda h: h.stat().st_mtime if h.exists() else 0, reverse=True)
        return [self.short(h) for h in hits]

    def _grep(self, root: Path, rx: re.Pattern, files: str) -> str:
        rows = []
        for p in self._walk(root):
            if files and not fnmatch.fnmatch(p.name, files.rsplit("/", 1)[-1]):
                continue
            try:
                for i, line in enumerate(p.read_text().splitlines(), 1):
                    if rx.search(line):
                        rows.append(f"{self.short(p)}:{i}:{line[:240]}")
                        if len(rows) >= 300:
                            return "\n".join(rows)
            except (OSError, UnicodeDecodeError):
                continue
        return "\n".join(rows) or "Nothing found."

    # ── edit ────────────────────────────────────────────────────────────
    def _replaced(self, p: Path, text: str, old: str, new: str, every: bool) -> tuple[str, str]:
        """(the new text, what's wrong)."""
        if old == "":
            return (new, "") if text.strip() == "" else ("", f"ERROR: {self.short(p)} already exists. Put the exact text to replace in `old`.")
        crlf = "\r\n" in text
        body = text.replace("\r\n", "\n") if crlf else text
        old, new = old.replace("\r\n", "\n"), new.replace("\r\n", "\n")
        n = body.count(old)
        if n == 0:
            # Copied with read's line numbers.
            rows = old.split("\n")
            if all(re.match(r"\s*\d+\t", r) for r in rows if r.strip()):
                bare = lambda t: "\n".join(re.sub(r"^\s*\d+\t", "", r) for r in t.split("\n"))
                old, new = bare(old), bare(new)
                n = body.count(old) if old else 0
        if n == 0:
            return "", "ERROR: `old` isn't in the file. " + self._nearest(body, old)
        if n > 1 and not every:
            at = [str(body[:m.start()].count("\n") + 1) for m in re.finditer(re.escape(old), body)][:8]
            return "", (f"ERROR: `old` is in the file {n} times (lines {', '.join(at)}). Put the line above or below the one you mean in `old` too, "
                        "so it fits only there. (Set all only if every one of them should change.)")
        if old == new:
            return "", "ERROR: `old` and `new` are the same: nothing would change."
        out = body.replace(old, new) if every else body.replace(old, new, 1)
        return (out.replace("\n", "\r\n") if crlf else out), ""

    @staticmethod
    def _nearest(text: str, old: str) -> str:
        """The lines most like what was asked for, to copy from."""
        lines, want = text.split("\n"), [r.strip() for r in old.strip("\n").split("\n")]
        k = min(len(want), 12)
        best, at = 0.0, -1
        for i in range(max(1, len(lines) - k + 1)):
            here = [r.strip() for r in lines[i:i + k]]
            if want[0] and here and difflib.SequenceMatcher(None, want[0], here[0]).quick_ratio() < 0.5:
                continue
            r = difflib.SequenceMatcher(None, "\n".join(want[:k]), "\n".join(here)).ratio()
            if r > best:
                best, at = r, i
        if best < 0.55:
            return "Read the file again and copy the text exactly."
        return f"The closest is at line {at + 1}; copy it exactly:\n" + "\n".join(lines[at:at + k])

    async def t_edit(self, path, old, new, all=False):
        p = self.path(path)
        if p.is_dir():
            return f"ERROR: {path} is a folder"
        existed = p.is_file()
        with (p.open(newline="") if existed else open(os.devnull)) as f:
            text = f.read()
        out, err = self._replaced(p, text, old, new, all)
        if err:
            return err
        p.parent.mkdir(parents=True, exist_ok=True)
        _write(p, out)
        if p not in self.changed:
            self.changed.append(p)
        note = syntax(p, out)
        what = "Changed" if existed else "Made"
        return f"{what} {self.short(p)}." + (f"\nBut it doesn't parse now: {note}\nFix it." if note and not syntax(p, text) else "")

    # ── shell ───────────────────────────────────────────────────────────
    async def t_shell(self, command, timeout=0, outside=False, readonly=False):
        inside = self.sandboxed and not outside
        code, text = await self.execute(command, int(timeout or self.timeout), inside, write=not readonly)
        if code is None:
            return f"{text}\nERROR: it took more than {timeout or self.timeout} s and was stopped"
        hint = ""
        if inside and (code or "Read-only file system" in text) and re.search(r"Read-only file system|Could not resolve host|Network is unreachable|Temporary failure in name|"
                                         r"network error|getaddrinfo|ENOTFOUND|EAI_AGAIN|EROFS", text):
            hint = "\n(The sandbox has no network and only the folder can change. If this needs more, run it again with outside set to true.)"
        return (f"{text.rstrip()}\n[exit {code}]" if text.strip() else f"[exit {code}, no output]") + hint

    async def execute(self, command: str, timeout: int, inside: bool, write: bool = True) -> tuple[int | None, str]:
        """(its exit code, or None when time ran out; what it wrote). Everything it started ends with it."""
        cmd = sandbox.command(command, self.cwd, write=write, network=self.network, extra=self.writable) if inside else ["bash", "-lc", command]
        p = await asyncio.create_subprocess_exec(*cmd, cwd=self.cwd, stdin=asyncio.subprocess.DEVNULL, stdout=asyncio.subprocess.PIPE,
                                                 stderr=asyncio.subprocess.STDOUT, env=sandbox.env(inside), start_new_session=True)
        dec = codecs.getincrementaldecoder("utf-8")("replace")
        got, size = [], 0

        async def pump() -> None:
            nonlocal size
            while chunk := await p.stdout.read(65536):
                t = dec.decode(chunk)
                size += len(t)
                if size <= KEEP_OUT:
                    got.append(t)
                if self.on_output:
                    await self.on_output(t)
            await p.wait()
        try:
            await asyncio.wait_for(pump(), max(1, timeout))
        except asyncio.TimeoutError:
            return None, plain("".join(got))
        finally:
            try:
                os.killpg(p.pid, signal.SIGKILL)      # what it left running, or itself when it's stopped
            except (ProcessLookupError, PermissionError):
                pass
        return p.returncode, plain("".join(got))

    # ── the web, and the plan ───────────────────────────────────────────
    async def t_web_search(self, query):
        rows = await web.search(query, self.searxng)
        self.seen |= {web.key(r["url"]) for r in rows}
        if not rows:
            return "Nothing found. Try fewer or other words."
        return f"[{web.NOTE}]\n\n" + "\n\n".join(f"{i}. {r['title']}\n{r['url']}\n{r['text'][:300]}".rstrip() for i, r in enumerate(rows, 1))

    async def t_fetch(self, url, offset=0, links=False):
        k = web.key(url)
        start = max(0, int(offset or 0))
        p = self._pages.get(k) if start or links else None         # going on in the page that was read
        if not p:
            p = await web.fetch(url)
            self._pages = dict([*self._pages.items(), (k, p)][-4:])
            self.seen |= {k, web.key(p.url)}
        head = f"[{p.url}{' · ' + p.title if p.title else ''}. {web.NOTE}]\n\n"
        if links:
            rows = p.links[:web.LINKS]
            self.seen |= {web.key(u) for _, u in rows}
            more = f"\n… and {len(p.links) - len(rows)} more" if len(p.links) > len(rows) else ""
            return head + "\n".join(f"- {t}: {u}" for t, u in rows) + more if rows else head + "It has no links."
        if start and start >= len(p.text):
            return f"ERROR: the page has {len(p.text)} characters"
        room = max(500, self.limit - len(head) - 200)
        part = p.text[start:start + room]
        if start + room < len(p.text):
            part = part[:part.rfind("\n") + 1 or part.rfind(" ") + 1 or room] if max(part.rfind("\n"), part.rfind(" ")) > room // 2 else part
        end = start + len(part)
        more = f"\n\n… {end} of {len(p.text)} characters. Go on with offset {end}." if end < len(p.text) else ""
        return head + (part.strip() or "(no text)") + (f"\n\n{p.note}" if p.note else "") + more

    async def t_todo(self, todos):
        self.todos = todos
        icon = {"completed": "✔", "in_progress": "▶"}
        return "\n".join(f"{icon.get(t.get('status'), '○')} {t.get('content')}" for t in todos)


def _write(p: Path, text: str) -> None:
    """Replaced whole, keeping its permissions; a link keeps pointing where it did."""
    p = p.resolve()
    fd, tmp = tempfile.mkstemp(dir=p.parent, prefix=f".{p.name}.")
    try:
        with os.fdopen(fd, "w", newline="") as f:
            f.write(text)
        os.chmod(tmp, p.stat().st_mode & 0o7777 if p.exists() else 0o666 & ~_umask())
        os.replace(tmp, p)
    except BaseException:
        Path(tmp).unlink(missing_ok=True)
        raise


def _umask() -> int:
    m = os.umask(0o022)
    os.umask(m)
    return m


def syntax(p: Path, text: str) -> str:
    """What stops a file from parsing, for the kinds that are checked at once ("" when it's fine)."""
    try:
        if p.suffix == ".py":
            ast.parse(text)
        elif p.suffix == ".json" and p.name not in ("tsconfig.json", "jsconfig.json") and text.strip():
            json.loads(text)
        elif p.suffix == ".toml":
            import tomllib
            tomllib.loads(text)
    except SyntaxError as e:
        return f"line {e.lineno}: {e.msg}"
    except ValueError as e:
        return str(e)[:200]
    return ""


def plain(text: str) -> str:
    """Without colors, and with progress bars as their last state."""
    text = re.sub(r"\x1b(?:\[[0-?]*[ -/]*[@-~]|\][^\x07\x1b]*(?:\x07|\x1b\\)|[@-Z\\-_])", "", text).replace("\r\n", "\n")
    return "\n".join(line.rsplit("\r", 1)[-1] for line in text.split("\n")) if "\r" in text else text


def diff(a: str, b: str, name: str, lines: int = 400) -> str:
    d = difflib.unified_diff(a.splitlines(), b.splitlines(), f"a/{name}", f"b/{name}", lineterm="", n=2)
    return "\n".join(list(d)[:lines])


def _hsize(n: float) -> str:
    for u in ("B", "K", "M", "G"):
        if n < 1024:
            return f"{n:.0f}{u}"
        n /= 1024
    return f"{n:.1f}T"
