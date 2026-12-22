"""Hooks: the person's own scripts, run on events.

~/.config/coral/hooks.json, a trusted folder's .coral/hooks.json, and plugins':

    {"before_tool": [{"match": "shell(git push*)", "command": "./check-branch.sh"}],
     "after_edit":  [{"match": "edit(**/*.py)", "command": "ruff format \\"$CORAL_FILE\\""}],
     "session_end": [{"command": "notify-send Coral done"}]}

    session_start   a conversation's first message   · what it prints is added to the message
    prompt          each message sent                · what it prints is added to the message
    before_tool     a tool is about to run           · exit 2 stops it; what it wrote to stderr is the reason
    after_tool      a tool has run                   · what it prints is added to the result
    after_edit      a file was changed (CORAL_FILE)  · what it prints is added to the result
    stop            the turn is ending               · exit 2 sends it on, with stderr as what's left to do
    session_end     the conversation closes

`match` is written like a permission rule (permissions.py); without one, always. Each gets the event
as JSON on stdin, runs in the folder, outside the sandbox, for at most `timeout` seconds (30).
"""
from __future__ import annotations

import asyncio
import json
import os
import signal
from dataclasses import dataclass
from pathlib import Path

from . import permissions
from .config import CONFIG_DIR
from .tools import plain

EVENTS = ("session_start", "prompt", "before_tool", "after_tool", "after_edit", "stop", "session_end")
# The names Claude Code's plugins use.
THEIRS = {"SessionStart": "session_start", "UserPromptSubmit": "prompt", "PreToolUse": "before_tool", "PostToolUse": "after_tool",
          "Stop": "stop", "SessionEnd": "session_end"}
FILE = CONFIG_DIR / "hooks.json"


@dataclass
class Hook:
    command: str
    match: str = ""
    timeout: int = 30
    source: str = "you"
    root: Path | None = None


def read(path: Path | None, source: str, root: Path | None = None) -> dict[str, list[Hook]]:
    try:
        d = json.loads(path.read_text()) if path else {}
    except (OSError, ValueError):
        return {}
    d = d.get("hooks", d) if isinstance(d, dict) else {}
    out: dict[str, list[Hook]] = {}
    for event, rows in d.items() if isinstance(d, dict) else []:
        event = THEIRS.get(event, event)
        if event not in EVENTS or not isinstance(rows, list):
            continue
        for r in rows:
            if not isinstance(r, dict):
                continue
            # Claude Code nests the commands: {"matcher": "Edit|Write", "hooks": [{"command": …}]}
            for h in r["hooks"] if isinstance(r.get("hooks"), list) else [r]:
                if isinstance(h, dict) and h.get("command"):
                    t = h.get("timeout")
                    out.setdefault(event, []).append(Hook(str(h["command"]), str(r.get("match") or r.get("matcher") or ""),
                                                          min(600, max(1, t)) if isinstance(t, int) else 30, source, root))
    return out


def load(cwd: Path) -> dict[str, list[Hook]]:
    from . import extras, plugins
    sets = [read(p.file("hooks.json", "hooks/hooks.json"), p.name, p.path) for p in plugins.installed() if p.on] + [read(FILE, "you")]
    if extras.trusted(cwd):
        sets.append(read(cwd / ".coral/hooks.json", "project"))
    out: dict[str, list[Hook]] = {}
    for s in sets:
        for e, hs in s.items():
            out.setdefault(e, []).extend(hs)
    return out


def _fits(h: Hook, tool: str, args: dict, cwd: Path) -> bool:
    from .toolcall import ALIASES
    if not h.match or h.match == "*":
        return True
    return any(permissions.matches(m if "(" in m or m in ("*", tool) else ALIASES.get(m.lower(), m.lower()), tool, args, cwd, False)
               for m in ([h.match] if "(" in h.match else h.match.split("|")))


@dataclass
class Outcome:
    blocked: bool = False
    text: str = ""


async def run(have: dict[str, list[Hook]], event: str, cwd: Path, data: dict, tool: str = "", args: dict | None = None) -> Outcome:
    """Run an event's hooks in order; the first that blocks ends it."""
    out = Outcome()
    for h in have.get(event, []):
        if tool and not _fits(h, tool, args or {}, cwd):
            continue
        env = os.environ | {"CORAL_EVENT": event, "CORAL_FOLDER": str(cwd), "CORAL_FILE": str(data.get("file") or "")}
        if h.root:
            env |= {"PLUGIN": str(h.root), "CLAUDE_PLUGIN_ROOT": str(h.root)}
        try:
            p = await asyncio.create_subprocess_exec("bash", "-c", h.command, cwd=cwd, env=env, stdin=asyncio.subprocess.PIPE,
                                                     stdout=asyncio.subprocess.PIPE, stderr=asyncio.subprocess.PIPE, start_new_session=True)
        except OSError as e:
            out.text += f"\n(hook {h.command[:60]} didn't start: {e})"
            continue
        try:
            o, e = await asyncio.wait_for(p.communicate(json.dumps({"event": event, "folder": str(cwd), "tool": tool, "args": args or {}, **data}).encode()), h.timeout)
        except BaseException as ex:
            try:
                os.killpg(p.pid, signal.SIGKILL)
            except (ProcessLookupError, PermissionError):
                pass
            if isinstance(ex, asyncio.TimeoutError):
                out.text += f"\n(hook {h.command[:60]} took longer than {h.timeout} s)"
                continue
            raise
        said = plain(o.decode(errors="replace")).strip()[:4000]
        if p.returncode == 2:
            return Outcome(True, plain(e.decode(errors="replace")).strip()[:2000] or said or f"The hook {h.command[:60]} doesn't allow it.")
        if said:
            out.text += "\n" + said
    out.text = out.text.strip()
    return out
