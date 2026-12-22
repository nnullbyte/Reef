"""What a person, a project or a plugin adds to the agent, all of it plain files:

    skills/<name>/SKILL.md    instructions (and scripts) for one kind of task. Only its name and
                              description are in the prompt; the rest loads when a task matches
    commands/<name>.md        a saved prompt, run as /<name>; $ARGUMENTS, $1, $2… are what follows it
    agents/<name>.md          a subagent: a role with its own context, tools and model
    rules/<name>.md           instructions for certain files (`paths: ["*.qml", "docs/**"]`), given
                              when the agent first touches one; without paths, always
    hooks.json                scripts that run on events (hooks.py)
    mcp.json                  MCP servers (mcp.py)

They're looked for in Coral itself (builtin/), the plugins that are on (plugins.py), ~/.config/coral
and the folder's .coral (also .claude, and .agents for skills); a later one replaces an earlier one
of the same name. Each file starts with a few `key: value` lines between --- marks.

A folder's hooks, MCP servers, check command and `allow` rules run things, so they only count
once the person trusts the folder (trust below), and again whenever they change.
"""
from __future__ import annotations

import hashlib
import json
import re
from dataclasses import dataclass, field
from pathlib import Path

from .config import CONFIG_DIR, DATA_DIR

BUILTIN = Path(__file__).parent / "builtin"
TRUST_FILE = DATA_DIR / "trust.json"
RUNS_THINGS = (".coral/hooks.json", ".coral/mcp.json", ".coral/config.json", ".coral/permissions.json", ".mcp.json")
NAME = re.compile(r"^[\w][\w.:-]{0,63}$")


# ── files with a header ───────────────────────────────────────────────
def _value(s: str):
    s = s.strip()
    if len(s) > 1 and s[0] == s[-1] and s[0] in "\"'":
        return s[1:-1]
    if s.startswith("[") and s.endswith("]"):
        return [_value(x) for x in re.findall(r"\"[^\"]*\"|'[^']*'|[^,]+", s[1:-1]) if x.strip()]
    if s.lower() in ("true", "false"):
        return s.lower() == "true"
    return int(s) if re.fullmatch(r"-?\d+", s) else s


def front(text: str) -> tuple[dict, str]:
    """(the header, the rest) of a Markdown file."""
    m = re.match(r"\A\ufeff?---[ \t]*\r?\n(.*?)\r?\n---[ \t]*(?:\r?\n|\Z)(.*)\Z", text, re.S)
    if not m:
        return {}, text.strip()
    head: dict = {}
    key = ""
    for line in m[1].splitlines():
        if item := re.match(r"\s+-\s+(.*)|-\s+(.*)", line):
            if key:
                if not isinstance(head.get(key), list):
                    head[key] = []
                head[key].append(_value(item[1] or item[2] or ""))
        elif kv := re.match(r"([\w-]+)\s*:\s*(.*)", line):
            key = kv[1].lower().replace("_", "-")
            v = kv[2].strip()
            head[key] = "" if v in ("|", ">", "|-", ">-", "") else _value(v)
        elif key and line.strip() and isinstance(head.get(key), str):     # a value that goes on
            head[key] = (head[key] + " " + line.strip()).strip()
    return head, m[2].strip()


def as_list(v) -> list[str]:
    if isinstance(v, str):
        return [x.strip() for x in v.split(",") if x.strip()]
    return [str(x) for x in v] if isinstance(v, list) else []


@dataclass
class Item:
    name: str
    description: str
    body: str
    path: Path
    source: str                      # coral | you | project | a plugin's name
    head: dict = field(default_factory=dict)

    def public(self) -> dict:
        return {"name": self.name, "description": self.description, "source": self.source, "path": str(self.path)}


def _item(p: Path, name: str, source: str) -> Item | None:
    try:
        head, body = front(p.read_text(errors="replace"))
    except OSError:
        return None
    name = str(head.get("name") or name).strip().replace(" ", "-")
    if not NAME.match(name) or not body:
        return None
    first = next((x.strip("# ").strip() for x in body.splitlines() if x.strip()), "")
    return Item(name, str(head.get("description") or first)[:500], body, p, source, head)


# ── where they are ────────────────────────────────────────────────────
def roots(cwd: Path | None) -> list[tuple[str, Path]]:
    from . import plugins
    out = [("coral", BUILTIN)] + [(p.name, p.path) for p in plugins.installed() if p.on] + [("you", CONFIG_DIR)]
    if cwd:
        out += [("project", cwd / d) for d in (".claude", ".agents", ".coral")]
    return out


def _collect(kind: str, cwd: Path | None, off: list[str] | None = None) -> dict[str, Item]:
    out: dict[str, Item] = {}
    for source, root in roots(cwd):
        d = root / kind
        if not d.is_dir() or root.name == ".agents" and kind != "skills":
            continue
        files = [(p, p.parent.name) for p in sorted(d.glob("*/SKILL.md"))] if kind == "skills" else \
            [(p, ":".join(p.relative_to(d).with_suffix("").parts)) for p in sorted(d.rglob("*.md"))]
        for p, name in files:
            if (it := _item(p, name, source)) and it.name not in (off or []):
                out[it.name] = it
    return out


def skills(cwd: Path | None, off: list[str] | None = None) -> dict[str, Item]:
    return _collect("skills", cwd, off)


def commands(cwd: Path | None) -> dict[str, Item]:
    return _collect("commands", cwd)


def agents(cwd: Path | None) -> dict[str, Item]:
    return _collect("agents", cwd)


def rules(cwd: Path | None) -> dict[str, Item]:
    return _collect("rules", cwd)


# ── skills ────────────────────────────────────────────────────────────
_STOP = set("a an and are as at be by for from in is it its of on or that the this to use used uses using when with you your user asks ask any".split())


def _words(t: str) -> set[str]:
    return {re.sub(r"(ing|ed|es|s)$", "", w) for w in re.findall(r"[^\W\d_]{3,}", t.lower()) if w not in _STOP}


def match_skill(text: str, have: dict[str, Item]) -> Item | None:
    """The skill a request clearly calls for: small models forget to look at the list."""
    asked = _words(text)
    best, score = None, 0.0
    for s in have.values():
        if re.search(rf"(?<!\w)[/$]{re.escape(s.name)}\b", text):
            return s
        words, title = _words(s.description), _words(s.name.replace("-", " "))
        n = len(asked & words) + 2 * len(asked & title)
        if n >= 3 and n / (len(words) ** 0.5 + 1) > score:
            best, score = s, n / (len(words) ** 0.5 + 1)
    return best


def skill_text(s: Item) -> str:
    files = [str(p.relative_to(s.path.parent)) for p in sorted(s.path.parent.rglob("*")) if p.is_file() and p != s.path][:40]
    return f"# Skill: {s.name}\n{s.body}" + (f"\n\nIts files are in {s.path.parent}: {', '.join(files)}" if files else "")


# ── commands ──────────────────────────────────────────────────────────
def fill(body: str, args: str) -> str:
    """A command's prompt with what was typed after its name."""
    words = args.split()
    used = re.search(r"\$(ARGUMENTS|\d)", body)
    out = re.sub(r"\$(ARGUMENTS|\d)", lambda m: args if m[1] == "ARGUMENTS" else (words[int(m[1]) - 1] if 0 < int(m[1]) <= len(words) else ""), body)
    return out if used or not args else f"{out}\n\n{args}"


# ── the project ───────────────────────────────────────────────────────
def project_config(cwd: Path) -> dict:
    """The folder's .coral/config.json: {"verify": "npm test"}. Empty until it's trusted."""
    try:
        d = json.loads((cwd / ".coral/config.json").read_text())
        return d if isinstance(d, dict) and trusted(cwd) else {}
    except (OSError, ValueError):
        return {}


def _fingerprint(cwd: Path) -> tuple[str, list[str]]:
    h, what = hashlib.sha256(), []
    for n in RUNS_THINGS:
        try:
            data = (cwd / n).read_bytes()
        except OSError:
            continue
        h.update(n.encode() + b"\0" + data + b"\0")
        what.append(n)
    return h.hexdigest(), what


def _trust() -> dict:
    try:
        d = json.loads(TRUST_FILE.read_text())
        return d if isinstance(d, dict) else {}
    except (OSError, ValueError):
        return {}


def trusted(cwd: Path) -> bool:
    """Whether what the folder's files would run is what the person agreed to."""
    fp, what = _fingerprint(cwd)
    return not what or _trust().get(str(cwd.resolve())) == fp


def trust(cwd: Path, on: bool = True) -> None:
    d = _trust()
    d.pop(str(cwd.resolve()), None)
    if on:
        d[str(cwd.resolve())] = _fingerprint(cwd)[0]
    TRUST_FILE.parent.mkdir(parents=True, exist_ok=True)
    TRUST_FILE.write_text(json.dumps(d, indent=1))


def trust_state(cwd: Path) -> dict:
    what = _fingerprint(cwd)[1]
    return {"files": what, "trusted": trusted(cwd)}
