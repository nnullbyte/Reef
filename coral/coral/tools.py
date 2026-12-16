"""Built-in agent tools — file ops, search, shell, web — Claude-Code style."""
from __future__ import annotations

import asyncio
import difflib
import fnmatch
import html
import os
import re
import shutil
from pathlib import Path

import httpx

MAX_OUT = 30_000
SKIP_DIRS = {".git", "node_modules", "__pycache__", ".venv", "venv", ".mypy_cache", "dist", "build", ".next", "target"}


def _fn(name, desc, props, required=()):
    return {"type": "function", "function": {"name": name, "description": desc, "parameters": {
        "type": "object", "properties": props, "required": list(required)}}}


S, I, B = {"type": "string"}, {"type": "integer"}, {"type": "boolean"}
SCHEMAS = [
    _fn("read_file", "Read a text file. Returns numbered lines. Use offset/limit for big files.",
        {"path": S, "offset": I | {"description": "1-based start line"}, "limit": I}, ["path"]),
    _fn("write_file", "Create or overwrite a file with the given content.", {"path": S, "content": S}, ["path", "content"]),
    _fn("edit_file", "Replace an exact string in a file. old_string must match exactly and be unique unless replace_all=true. Read the file first.",
        {"path": S, "old_string": S, "new_string": S, "replace_all": B}, ["path", "old_string", "new_string"]),
    _fn("list_dir", "List a directory (non-recursive) with sizes.", {"path": S}),
    _fn("glob", "Find files by glob pattern, e.g. '**/*.py'. Sorted by most recently modified.", {"pattern": S, "path": S}, ["pattern"]),
    _fn("grep", "Search file contents with a regex (ripgrep). Returns path:line:text.",
        {"pattern": S, "path": S, "glob": S | {"description": "file filter like *.ts"}, "ignore_case": B}, ["pattern"]),
    _fn("bash", "Run a shell command in the working directory (bash -lc). Use for git, builds, tests, package managers.",
        {"command": S, "timeout": I | {"description": "seconds, default 120"}}, ["command"]),
    _fn("web_fetch", "Fetch a URL and return its readable text.", {"url": S}, ["url"]),
    _fn("todo_write", "Replace the visible task list. Use for multi-step work; keep exactly one item in_progress.",
        {"todos": {"type": "array", "items": {"type": "object", "properties": {
            "content": S, "status": {"type": "string", "enum": ["pending", "in_progress", "completed"]}},
            "required": ["content", "status"]}}}, ["todos"]),
]

# permission class per tool
KIND = {"read_file": "read", "list_dir": "read", "glob": "read", "grep": "read", "todo_write": "read",
        "web_fetch": "read", "write_file": "edit", "edit_file": "edit", "bash": "exec"}


class Workspace:
    def __init__(self, cwd: Path):
        self.cwd = cwd.resolve()
        self.todos: list[dict] = []
        self.read_files: set[Path] = set()

    def path(self, p: str | None) -> Path:
        q = Path(os.path.expanduser(p or "."))
        return (q if q.is_absolute() else self.cwd / q).resolve()

    def inside(self, p: Path) -> bool:
        return p == self.cwd or self.cwd in p.parents

    # ── previews for the permission dialog ─────────────────────────────
    def preview(self, name: str, a: dict) -> str:
        try:
            if name == "write_file":
                p = self.path(a.get("path"))
                old = p.read_text(errors="replace") if p.exists() else ""
                return _diff(old, a.get("content", ""), p.name) or "(no change)"
            if name == "edit_file":
                p = self.path(a.get("path"))
                old = p.read_text(errors="replace")
                new = old.replace(a.get("old_string", ""), a.get("new_string", ""), -1 if a.get("replace_all") else 1)
                return _diff(old, new, p.name) or "(old_string not found)"
            if name == "bash":
                return "$ " + a.get("command", "")
        except Exception as e:
            return f"(preview failed: {e})"
        return str(a)

    # ── tool implementations ───────────────────────────────────────────
    async def run(self, name: str, a: dict) -> str:
        fn = getattr(self, "t_" + name, None)
        if not fn:
            return f"ERROR: unknown tool {name}"
        try:
            out = await fn(**a)
        except TypeError as e:
            return f"ERROR: bad arguments: {e}"
        except Exception as e:
            return f"ERROR: {type(e).__name__}: {e}"
        return out if len(out) <= MAX_OUT else out[:MAX_OUT] + f"\n… [truncated {len(out) - MAX_OUT} chars]"

    async def t_read_file(self, path, offset=1, limit=2000):
        p = self.path(path)
        if p.is_dir():
            return f"ERROR: {p} is a directory"
        lines = p.read_text(errors="replace").splitlines()
        self.read_files.add(p)
        start = max(1, int(offset or 1))
        chunk = lines[start - 1:start - 1 + int(limit or 2000)]
        body = "\n".join(f"{i:>6}\t{l[:2000]}" for i, l in enumerate(chunk, start))
        more = f"\n… ({len(lines)} lines total)" if start - 1 + len(chunk) < len(lines) else ""
        return (body or "(empty file)") + more

    async def t_write_file(self, path, content):
        p = self.path(path)
        p.parent.mkdir(parents=True, exist_ok=True)
        existed = p.exists()
        p.write_text(content)
        self.read_files.add(p)
        return f"{'Updated' if existed else 'Created'} {p} ({len(content.splitlines())} lines)"

    async def t_edit_file(self, path, old_string, new_string, replace_all=False):
        p = self.path(path)
        text = p.read_text()
        n = text.count(old_string)
        if n == 0:
            return "ERROR: old_string not found. Re-read the file and copy the exact text (including indentation)."
        if n > 1 and not replace_all:
            return f"ERROR: old_string occurs {n} times; add surrounding context or set replace_all=true."
        p.write_text(text.replace(old_string, new_string) if replace_all else text.replace(old_string, new_string, 1))
        return f"Edited {p} ({n if replace_all else 1} replacement{'s' if replace_all and n > 1 else ''})"

    async def t_list_dir(self, path="."):
        p = self.path(path)
        rows = []
        for e in sorted(p.iterdir(), key=lambda x: (not x.is_dir(), x.name.lower()))[:500]:
            if e.is_dir():
                rows.append(f"{e.name}/")
            else:
                rows.append(f"{e.name}  ({_hsize(e.stat().st_size)})")
        return f"{p}\n" + "\n".join(rows) if rows else f"{p} (empty)"

    async def t_glob(self, pattern, path="."):
        root = self.path(path)
        hits = [h for h in root.glob(pattern) if not (set(h.relative_to(root).parts) & SKIP_DIRS)]
        hits.sort(key=lambda h: h.stat().st_mtime if h.exists() else 0, reverse=True)
        return "\n".join(str(h.relative_to(self.cwd) if self.inside(h) else h) for h in hits[:300]) or "No matches."

    async def t_grep(self, pattern, path=".", glob=None, ignore_case=False):
        root = self.path(path)
        rg = shutil.which("rg")
        if rg:
            cmd = [rg, "-n", "--no-heading", "--color=never", "-m", "50", "--max-columns", "300"]
            cmd += ["-i"] if ignore_case else []
            cmd += ["-g", glob] if glob else []
            cmd += ["-e", pattern, str(root)]
            p = await asyncio.create_subprocess_exec(*cmd, stdout=asyncio.subprocess.PIPE, stderr=asyncio.subprocess.PIPE)
            out, err = await p.communicate()
            text = out.decode(errors="replace")
            text = text.replace(str(self.cwd) + "/", "")
            return text[:MAX_OUT] or (err.decode() or "No matches.")
        rx = re.compile(pattern, re.I if ignore_case else 0)
        res = []
        for dp, dns, fns in os.walk(root):
            dns[:] = [d for d in dns if d not in SKIP_DIRS]
            for fn in fns:
                if glob and not fnmatch.fnmatch(fn, glob):
                    continue
                fp = Path(dp) / fn
                try:
                    for i, line in enumerate(fp.read_text(errors="ignore").splitlines(), 1):
                        if rx.search(line):
                            res.append(f"{fp.relative_to(self.cwd) if self.inside(fp) else fp}:{i}:{line[:300]}")
                            if len(res) >= 400:
                                return "\n".join(res)
                except Exception:
                    continue
        return "\n".join(res) or "No matches."

    async def t_bash(self, command, timeout=120):
        p = await asyncio.create_subprocess_exec(
            "bash", "-lc", command, cwd=self.cwd, stdout=asyncio.subprocess.PIPE, stderr=asyncio.subprocess.STDOUT,
            env=os.environ | {"TERM": "dumb", "NO_COLOR": "1", "PAGER": "cat", "GIT_PAGER": "cat"})
        try:
            out, _ = await asyncio.wait_for(p.communicate(), timeout=int(timeout or 120))
        except asyncio.TimeoutError:
            p.kill()
            return f"ERROR: timed out after {timeout}s"
        text = out.decode(errors="replace")
        return f"{text}\n[exit {p.returncode}]" if text else f"[exit {p.returncode}, no output]"

    async def t_web_fetch(self, url):
        async with httpx.AsyncClient(follow_redirects=True, timeout=30, headers={"User-Agent": "Mozilla/5.0 coral"}) as c:
            r = await c.get(url)
        ct = r.headers.get("content-type", "")
        t = r.text
        if "html" in ct:
            t = re.sub(r"(?is)<(script|style|noscript|svg|head)[^>]*>.*?</\1>", " ", t)
            t = re.sub(r"(?i)<br\s*/?>|</(p|div|h\d|li|tr)>", "\n", t)
            t = html.unescape(re.sub(r"<[^>]+>", " ", t))
            t = re.sub(r"[ \t]+", " ", t)
            t = re.sub(r"\n\s*\n+", "\n\n", t)
        return f"[{r.status_code}] {url}\n\n{t.strip()[:20000]}"

    async def t_todo_write(self, todos):
        self.todos = todos
        icon = {"completed": "✔", "in_progress": "▶", "pending": "○"}
        return "\n".join(f"{icon.get(t.get('status'), '○')} {t.get('content')}" for t in todos)


def _diff(a: str, b: str, name: str) -> str:
    d = difflib.unified_diff(a.splitlines(), b.splitlines(), f"a/{name}", f"b/{name}", lineterm="", n=2)
    return "\n".join(list(d)[:400])


def _hsize(n: float) -> str:
    for u in ("B", "K", "M", "G"):
        if n < 1024:
            return f"{n:.0f}{u}"
        n /= 1024
    return f"{n:.1f}T"
