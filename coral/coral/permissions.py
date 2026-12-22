"""What the agent may do without asking: modes, and rules per command or path.

Modes
    plan    looks but changes nothing: no edits; commands run with the folder read-only
    build   works in the folder: edits (asking first while Settings.ask_edits is on); commands ask,
            except ones that only look
    auto    edits in the folder and commands in the sandbox don't ask; anything outside it does
    all     nothing asks, not even the screen, pointer and keyboard (deny rules still hold)

Rules, in ~/.config/coral/permissions.json and a folder's .coral/permissions.json (its `allow`
only counts once the folder is trusted: trust.py):

    {"allow": ["shell(git status*)", "shell(npm test)", "edit(docs/**)", "mcp__github__*"],
     "ask":   ["shell(git push*)"],
     "deny":  ["edit(.env)", "read(secrets/**)", "shell(rm -rf*)"]}

`tool` alone is every use of it. shell(…) is matched against each command of a line: every one
has to be allowed, one denied is enough. A line with $( ), backticks or a redirection is only
allowed by a rule for exactly that line. `outside(…)` is the same for commands that leave the
sandbox. Paths are globs from the folder, or from ~ or /. Deny comes before ask, ask before
allow, and a rule before the mode.

The web: searching doesn't ask. `fetch` opens what the person wrote, a search found or a page links
to; an address the model made up asks (it could carry something out), and so does one on this
computer or its network. `fetch(https://docs.python.org/*)` allows a site.
"""
from __future__ import annotations

import fnmatch
import json
import os
import re
import shlex
from dataclasses import dataclass, field
from pathlib import Path
from urllib.parse import urlsplit

from . import web
from .config import CONFIG_DIR, HOME

FILE = CONFIG_DIR / "permissions.json"
MODES = ("plan", "build", "auto", "all")
OLD_MODES = {"ask": "build", "edits": "build", "yolo": "auto"}
READS = {"read", "search", "web_search", "fetch", "todo", "skill", "remember", "agent"}
LISTS = ("allow", "ask", "deny")

# Never read or changed by the file tools, whatever the mode (a rule can't allow it either).
SECRETS = ["~/.ssh/**", "~/.gnupg/**", "~/.aws/**", "~/.config/reef/keys/**", "~/.config/coral/keys/**", "~/.config/coral/config.json",
           "~/.config/gh/**", "~/.local/share/keyrings/**", "~/.password-store/**", "~/.netrc", "~/.git-credentials"]
# In the folder, but they decide what may run: changing them always asks.
PROTECTED = [".git/**", ".coral/**", ".mcp.json"]

# Commands that only look. (They still run in the sandbox; without one they ask.)
SAFE = {"ls", "cat", "head", "tail", "wc", "pwd", "echo", "printf", "rg", "grep", "file", "stat", "du", "df", "date", "uname", "tree",
        "which", "true", "sort", "uniq", "cut", "diff", "cmp", "basename", "dirname", "realpath", "nl", "md5sum", "sha256sum", "jq"}
SAFE_GIT = {"status", "diff", "log", "show", "blame", "ls-files", "rev-parse", "describe", "shortlog", "grep"}
# Their first word says nothing about what they do: "Always" remembers the whole line.
WRAPPERS = {"sudo", "doas", "env", "bash", "sh", "zsh", "fish", "xargs", "find", "python", "python3", "node", "perl", "ruby", "eval", "exec",
            "time", "nohup", "ssh", "curl", "wget", "rm", "dd", "chmod", "chown"}
TWO_WORDS = {"git", "npm", "pnpm", "yarn", "bun", "cargo", "go", "docker", "podman", "uv", "pip", "make", "gh", "systemctl", "pacman", "just",
             "poetry", "dotnet", "mvn", "gradle", "cmake", "kubectl", "terraform", "rustup", "deno"}


def mode(m: str | None) -> str:
    """A mode, taking the names of before (ask, edits, yolo)."""
    m = OLD_MODES.get(m or "", m)
    return m if m in MODES else "build"


@dataclass
class Rules:
    allow: list[str] = field(default_factory=list)
    ask: list[str] = field(default_factory=list)
    deny: list[str] = field(default_factory=list)

    def add(self, other: "Rules", allow: bool = True) -> "Rules":
        self.deny += other.deny
        self.ask += other.ask
        if allow:
            self.allow += other.allow
        return self


def clean(raw) -> Rules:
    raw = raw if isinstance(raw, dict) else {}
    return Rules(**{k: [str(r).strip() for r in raw.get(k) or [] if str(r).strip()] for k in LISTS if isinstance(raw.get(k) or [], list)})


def load(path: Path = FILE) -> Rules:
    try:
        return clean(json.loads(path.read_text()))
    except (OSError, ValueError):
        return Rules()


def save(r: Rules, path: Path = FILE) -> None:
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_text(json.dumps({k: list(dict.fromkeys(getattr(r, k))) for k in LISTS}, indent=2) + "\n")


def remember(rule: str) -> None:
    """Keep a rule the person chose to allow for good."""
    r = load()
    if rule not in r.allow:
        r.allow.append(rule)
        save(r)


# ── shell lines ───────────────────────────────────────────────────────
def split(cmd: str) -> tuple[list[str], bool]:
    """(the commands of a line, whether it's plain): not plain with substitutions,
    redirections to a file, or quotes that don't close."""
    parts, cur, q, i, plain = [], "", "", 0, True
    while i < len(cmd):
        c = cmd[i]
        if c == "\\" and q != "'" and i + 1 < len(cmd):
            cur += cmd[i:i + 2]
            i += 2
            continue
        if q:
            if c == q:
                q = ""
            elif q == '"' and (c == "`" or cmd.startswith("$(", i)):
                plain = False
            cur += c
        elif c in "'\"":
            q = c
            cur += c
        elif c in ";\n" or c in "&|":
            if c == "&" and (cmd[i - 1:i] in ("<", ">") or cmd[i + 1:i + 2] == ">"):      # 2>&1, &>file
                cur += c
            else:
                parts.append(cur)
                cur = ""
                i += 1
                while i < len(cmd) and cmd[i] in "&|;":
                    i += 1
                continue
        else:
            if c == "`" or c in "()" or cmd.startswith("$(", i):
                plain = False
            if c in "<>" and not re.match(r">&\d|>\s*/dev/null", cmd[i:]):
                plain = False
            cur += c
        i += 1
    parts.append(cur)
    return [p.strip() for p in parts if p.strip()], plain and not q


def _words(cmd: str) -> list[str]:
    try:
        w = shlex.split(cmd)
    except ValueError:
        w = cmd.split()
    while w and re.match(r"^\w+=", w[0]):       # VAR=value before the command
        w = w[1:]
    return w


def looks_only(cmd: str) -> bool:
    """Whether every command of a line only looks."""
    parts, plain = split(cmd)
    if not parts or not plain:
        return False
    for p in parts:
        w = _words(p)
        if not w or p.split()[0] != w[0]:
            return False
        if w[0] == "git" and len(w) > 1 and w[1] in SAFE_GIT and not any(x.startswith("--output") or x == "--ext-diff" for x in w):
            continue
        if w[0] == "cd" or w[0] in SAFE and not (w[0] == "rg" and any(x.startswith("--pre") for x in w)) \
                and not (w[0] == "sort" and any(x.startswith("-o") or x.startswith("--output") for x in w)):
            continue
        return False
    return True


def always_rule(tool: str, args: dict, cwd: Path) -> str:
    """The rule "Always" stands for."""
    if tool in ("shell", "outside"):
        cmd = str(args.get("command") or "").strip()
        parts, plain = split(cmd)
        w = _words(parts[0]) if len(parts) == 1 and plain else []
        if not w or w[0] in WRAPPERS or parts[0].split()[0] != w[0]:
            return f"{tool}({cmd})"
        head = " ".join(w[:2]) if w[0] in TWO_WORDS and len(w) > 1 and not w[1].startswith("-") else w[0]
        if w[0] in TWO_WORDS and head == w[0] and len(w) > 1:
            return f"{tool}({cmd})"
        return f"{tool}({head}*)" if len(w) <= len(head.split()) else f"{tool}({head} *)"
    if tool == "edit":
        p = _path(args.get("path"), cwd)
        return "edit(**)" if _inside(p, cwd) else f"edit({_short(p)})"
    if tool == "fetch":
        u = urlsplit(web.clean(args.get("url")))
        return f"fetch({u.scheme}://{u.netloc}/*)"
    return tool


# ── matching ──────────────────────────────────────────────────────────
def _path(raw, cwd: Path) -> Path:
    q = Path(os.path.expanduser(str(raw or ".")))
    return Path(os.path.realpath(q if q.is_absolute() else cwd / q))


def _inside(p: Path, top: Path) -> bool:
    return p == top or top in p.parents


def _short(p: Path) -> str:
    return "~/" + str(p.relative_to(HOME)) if _inside(p, HOME) and p != HOME else str(p)


def glob(pattern: str) -> re.Pattern:
    """** crosses folders, * doesn't."""
    out, i = "", 0
    while i < len(pattern):
        if pattern.startswith("**/", i):
            out, i = out + "(?:.*/)?", i + 3
        elif pattern.startswith("**", i):
            out, i = out + ".*", i + 2
        elif pattern[i] == "*":
            out, i = out + "[^/]*", i + 1
        elif pattern[i] == "?":
            out, i = out + "[^/]", i + 1
        elif pattern[i] == "{" and "}" in pattern[i:]:
            end = pattern.index("}", i)
            out, i = out + "(?:" + "|".join(re.escape(x) for x in pattern[i + 1:end].split(",")) + ")", end + 1
        else:
            out, i = out + re.escape(pattern[i]), i + 1
    return re.compile(out + r"\Z", re.S)


def path_matches(pattern: str, p: Path, cwd: Path) -> bool:
    if pattern.startswith(("~", "/")):
        full = os.path.expanduser(pattern)
        # The place itself may be a link (/home → /var/home).
        base = full.split("*")[0].rstrip("/")
        real = os.path.realpath(base) + full[len(base):] if base else full
        hit = lambda g: bool(glob(g).match(str(p)))
        return hit(full) or hit(real) or full.endswith("/**") and (hit(full[:-3]) or hit(real[:-3]))
    if not _inside(p, cwd):
        return False
    rel = str(p.relative_to(cwd))
    if "/" not in pattern.rstrip("/") and pattern != "**":      # a bare name: anywhere in the folder
        return any(fnmatch.fnmatchcase(x, pattern) for x in Path(rel).parts) or rel == "."
    return bool(glob(pattern.removeprefix("./")).match(rel)) or pattern.endswith("/**") and rel == pattern[:-3].removeprefix("./")


_RULE = re.compile(r"^([\w*\-]+)(?:\((.*)\))?$", re.S)


def matches(rule: str, tool: str, args: dict, cwd: Path, every: bool) -> bool:
    """Whether a rule covers a use of a tool. `every` (allow): all of a line's commands."""
    m = _RULE.match(rule)
    if not m or not fnmatch.fnmatchcase(tool, m[1]):
        return False
    what = m[2]
    if what is None or what == "":
        return True
    if tool in ("shell", "outside"):
        cmd = str(args.get("command") or "").strip()
        if cmd == what:
            return True
        parts, plain = split(cmd)
        # Substitutions are commands too: look inside for deny and ask.
        hit = [fnmatch.fnmatchcase(" ".join(p.split()), what) or what.endswith(" *") and " ".join(p.split()) == what[:-2] for p in parts]
        if every:
            return plain and bool(hit) and all(hit)
        inner = re.findall(r"\$\(([^()]*)\)|`([^`]*)`", cmd)
        return any(hit) or any(fnmatch.fnmatchcase((a or b).strip(), what) for a, b in inner)
    if "path" in args or tool in ("read", "edit", "search"):
        return path_matches(what, _path(args.get("path"), cwd), cwd)
    if tool == "fetch":
        u = web.clean(args.get("url"))
        return fnmatch.fnmatchcase(u if urlsplit(u).path else u + "/", what)
    return fnmatch.fnmatchcase(json.dumps(args, sort_keys=True), what)


def _allowed(rules: list[str], tool: str, args: dict, cwd: Path) -> str:
    """The allow rule that covers it: for a shell line, its commands may be covered by different ones."""
    for r in rules:
        if matches(r, tool, args, cwd, True):
            return r
    if tool in ("shell", "outside"):
        parts, plain = split(str(args.get("command") or ""))
        if plain and len(parts) > 1:
            hits = [next((r for r in rules if matches(r, tool, {"command": p}, cwd, True)), "") or (looks_only(p) and "a command that only looks") for p in parts]
            if all(hits):
                return hits[0]
    return ""


@dataclass
class Decision:
    action: str               # allow | ask | deny
    why: str = ""             # for the model (deny) or the person (ask)


def decide(tool: str, args: dict, *, mode: str, cwd: Path, rules: Rules, sandboxed: bool, ask_edits: bool = True,
           readonly_mcp: bool = False, computer: bool = False, asks: bool = False, seen: set[str] | frozenset = frozenset()) -> Decision:
    """What happens with a use of a tool. `sandboxed`: commands really run in one; `computer`: the
    screen, pointer and keyboard; `asks`: a tool that always asks but in `all`; `seen`: the web
    addresses that didn't come from the model (web.key)."""
    outside = tool == "shell" and bool(args.get("outside"))
    as_tool = "outside" if outside else tool
    if tool in ("read", "edit", "search"):
        p = _path(args.get("path"), cwd)
        if any(path_matches(s, p, cwd) for s in SECRETS):
            return Decision("deny", "That holds the user's keys: it's never read or changed.")
    for r in rules.deny:
        if matches(r, as_tool, args, cwd, False) or outside and matches(r, "shell", args, cwd, False):
            return Decision("deny", f"The user's rules don't allow it ({r}).")
    if mode == "plan":
        if tool == "edit":
            return Decision("deny", "Plan mode is read-only: don't change files. Say what you would change instead.")
        if outside:
            return Decision("deny", "Plan mode is read-only: nothing runs outside the sandbox.")
        if tool == "shell":
            if not sandboxed and not looks_only(str(args.get("command") or "")):
                return Decision("deny", "Plan mode is read-only, and without a sandbox only commands that just look can run.")
            return Decision("allow") if sandboxed else Decision("ask", "There's no sandbox on this computer")
    if mode == "all":
        return Decision("allow")
    for r in rules.ask:
        if matches(r, as_tool, args, cwd, False) or outside and matches(r, "shell", args, cwd, False):
            return Decision("ask", f"Your rule {r}")
    if _allowed(rules.allow, as_tool, args, cwd):
        if not (tool == "edit" and any(path_matches(x, _path(args.get("path"), cwd), cwd) for x in PROTECTED)):
            return Decision("allow")
    if computer or asks:
        return Decision("ask")
    if tool == "fetch":
        if web.local(args.get("url")):
            return Decision("ask", "It's on this computer or its network")
        if web.key(args.get("url")) not in seen:
            return Decision("ask", "Coral wrote this address itself, and the site gets to see all of it")
    if tool in READS:
        return Decision("allow")
    if tool == "edit":
        p = _path(args.get("path"), cwd)
        if not _inside(p, cwd):
            return Decision("ask", "It's outside the folder")
        if any(path_matches(x, p, cwd) for x in PROTECTED):
            return Decision("ask", "It decides what may run here")
        return Decision("ask") if mode == "build" and ask_edits else Decision("allow")
    if tool == "shell":
        if outside:
            return Decision("ask", "It runs outside the sandbox")
        if sandboxed and (mode == "auto" or looks_only(str(args.get("command") or ""))):
            return Decision("allow")
        return Decision("ask", "" if sandboxed else "There's no sandbox on this computer")
    return Decision("allow" if readonly_mcp else "ask")
