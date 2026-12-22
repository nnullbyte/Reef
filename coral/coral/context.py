"""The context budget: how many tokens things take, long output cut down, old turns compacted.

    clip()       a tool's output, its start and end kept; all of it goes to a file the model can read
    Budget       how full the context is (measured by the server, estimated in between)
    shed()       old tool results made short: the cheap half of compaction
    cut()        where the kept end of a conversation may start
"""
from __future__ import annotations

import json
from pathlib import Path

CHARS_PER_TOKEN = 3.6         # until the server's own counts say otherwise
STUB = "[older output removed to save room: run it again if you need it]"


def clip(text: str, limit: int, keep: Path | None = None) -> str:
    """At most about `limit` characters: errors are usually at the end, what it is at the start."""
    if len(text) <= limit:
        return text
    where = ""
    if keep:
        try:
            keep.parent.mkdir(parents=True, exist_ok=True)
            keep.write_text(text)
            where = f" All of it: read {keep} with offset."
        except OSError:
            pass
    head, tail = text[: int(limit * 0.55)], text[-int(limit * 0.45):]
    head, tail = head[: head.rfind("\n") + 1] or head, tail[tail.find("\n") + 1:] or tail
    left = text.count("\n") - head.count("\n") - tail.count("\n")
    return f"{head}… [{left} lines left out.{where}]\n{tail}"


def size(m: dict) -> int:
    """Characters of a message as the model gets it (a picture counts as about 1000 tokens)."""
    c = m.get("content")
    n = len(c) if isinstance(c, str) else sum(len(p.get("text", "")) if p.get("type") == "text" else 3600 for p in c or [])
    return n + sum(len(t["function"]["name"]) + len(t["function"]["arguments"]) + 20 for t in m.get("tool_calls") or []) + 16


class Budget:
    def __init__(self, ctx: int):
        self.ctx = ctx
        self.used = 0                     # tokens, as the server last counted them
        self._chars = 0                   # what we'd sent when it did
        self.rate = CHARS_PER_TOKEN

    def sent(self, chars: int) -> None:
        self._chars = chars

    def measured(self, prompt_tokens: int, answer_tokens: int) -> None:
        self.used = prompt_tokens + answer_tokens
        if self._chars > 2000 and prompt_tokens > 200:
            self.rate = min(6.0, max(1.5, self._chars / prompt_tokens))

    def tokens(self, chars: int) -> int:
        return int(chars / self.rate)


def shed(messages: list[dict], keep: int) -> int:
    """Shorten the tool results before the last `keep` messages; how many characters that freed."""
    freed = 0
    for m in messages[: max(0, len(messages) - keep)]:
        if m["role"] == "tool" and isinstance(m.get("content"), str) and len(m["content"]) > 400:
            short = m["content"][:160].rstrip() + "\n" + STUB
            freed += len(m["content"]) - len(short)
            m["content"] = short
    return freed


def cut(messages: list[dict], room: int) -> int:
    """The index the kept end starts at: as much as fits in `room` characters, never beginning
    with a tool's result, and at least the last exchange."""
    total, at = 0, len(messages)
    for i in range(len(messages) - 1, -1, -1):
        total += size(messages[i])
        if total > room and at < len(messages):
            break
        if messages[i]["role"] != "tool":
            at = i
    return at


def transcript(messages: list[dict], limit: int = 60_000) -> str:
    rows = []
    for m in messages:
        c = m.get("content")
        if m.get("tool_calls"):
            c = (c + "\n" if isinstance(c, str) and c else "") + "\n".join(
                f"→ {t['function']['name']} {t['function']['arguments'][:600]}" for t in m["tool_calls"])
        elif not isinstance(c, str):
            c = "[a picture]" if c else ""
        rows.append(f"[{m['role']}] {c[:2500 if m['role'] != 'tool' else 900]}")
    text = "\n".join(rows)
    return text if len(text) <= limit else text[: limit // 4] + "\n…\n" + text[-limit * 3 // 4:]


def digest(messages: list[dict]) -> str:
    """A summary without a model, for when the one asked can't write it."""
    asked = [m["content"][:500] for m in messages if m["role"] == "user" and isinstance(m.get("content"), str)]
    files: list[str] = []
    for m in messages:
        for t in m.get("tool_calls") or []:
            if t["function"]["name"] == "edit":
                try:
                    p = str(json.loads(t["function"]["arguments"]).get("path"))
                except (ValueError, AttributeError):
                    continue
                if p not in files:
                    files.append(p)
    said = [m["content"][:600] for m in messages if m["role"] == "assistant" and m.get("content")]
    return "\n".join(["The user asked:"] + [f"- {a}" for a in asked[-6:]] + (["Files changed: " + ", ".join(files)] if files else [])
                     + (["Last thing said: " + said[-1]] if said else []))
