"""Agent loop: OpenAI-compatible streaming chat (llama-server or any provider), with tools,
permissions, MCP, project memory files and automatic context compaction."""
from __future__ import annotations

import datetime as dt
import json
import platform
from dataclasses import dataclass, field
from pathlib import Path
from typing import AsyncIterator, Awaitable, Callable

import httpx

from . import computer as computer_use
from . import imgtools
from .mcp import MCPManager
from .tools import KIND, SCHEMAS, Workspace

MEMORY_FILES = ("CORAL.md", "AGENTS.md", "CLAUDE.md")

SYSTEM = """You are Coral, a local AI coding and research agent running on the user's own machine.
You work inside the user's working directory using tools. Be direct and concise.

# How to work
- Use tools instead of guessing: read files before editing, search with grep/glob, run builds and tests with bash.
- Prefer edit_file for small changes; write_file only for new files or full rewrites.
- For multi-step tasks keep a todo list with todo_write and update it as you go.
- After changing code, verify it (run it, run tests, or re-read the result).
- Never invent file contents, command output or URLs. If a command fails, read the error and fix the cause.
- Do not run destructive commands (rm -rf, git reset --hard, force push) unless the user asked for exactly that.
- When done, reply with a short summary of what changed and anything left to do. Use Markdown; reference files as path:line.

# Environment
- Working directory: {cwd}
- OS: {os}   Shell: bash   Date: {date}
- Model: {model} ({where})
{memory}"""


@dataclass
class Event:
    kind: str            # text | think | tool_call | tool_result | stats | error | done | info
    text: str = ""
    data: dict = field(default_factory=dict)


Permission = Callable[[str, dict, str], Awaitable[str]]   # -> "yes" | "always" | "no"


class Agent:
    def __init__(self, cwd: Path, mcp: MCPManager):
        self.ws = Workspace(cwd)
        self.mcp = mcp
        self.messages: list[dict] = []
        self.mode = "ask"                 # ask | edits | yolo | all (nothing asks, not even the computer)
        self.always: set[str] = set()     # tools approved for the session
        self.api_base = "http://127.0.0.1:8099/v1"   # the provider's …/v1
        self.api_headers: dict = {}
        self.local = True                  # llama-server: its own fields (timings, thinking switch) are sent
        self.model_name = "local"
        self.ctx = 32768
        self.temperature = 0.6
        self.max_rounds = 40
        self.last_prompt_tokens = 0
        self.total_generated = 0
        self.think = True
        self.computer: computer_use.Computer | None = None   # computer use, when the session allows it
        self.images: imgtools.ImageTools | None = None        # making pictures (ComfyUI), when allowed
        self._stop = False

    # ── prompt ─────────────────────────────────────────────────────────
    def system_prompt(self) -> str:
        mem = []
        for d in [self.ws.cwd, *self.ws.cwd.parents][:4]:
            for f in MEMORY_FILES:
                p = d / f
                if p.is_file():
                    mem.append(f"\n# Project instructions ({p})\n{p.read_text(errors='replace')[:8000]}")
                    break
            if mem:
                break
        return SYSTEM.format(cwd=self.ws.cwd, os=f"{platform.system()} {platform.release()}",
                             date=dt.date.today().isoformat(), model=self.model_name,
                             where="local, via llama.cpp" if self.local else "through an API", memory="".join(mem)) \
            + (computer_use.PROMPT if self.computer else "") + (imgtools.PROMPT if self.images else "")

    def use(self, provider, model: str, ctx: int | None = None) -> None:
        """Talk to `model` on `provider` (providers.Provider) from the next turn on."""
        self.api_base, self.api_headers, self.local = provider.base_url, provider.headers(), provider.local
        self.model_name = model
        if ctx:
            self.ctx = ctx

    def tools(self) -> list[dict]:
        return SCHEMAS + (computer_use.SCHEMAS if self.computer else []) + (imgtools.SCHEMAS if self.images else []) \
            + self.mcp.tool_schemas()

    def clear(self) -> None:
        self.messages.clear()
        self.ws.todos = []
        self.last_prompt_tokens = 0

    def stop(self) -> None:
        self._stop = True

    def expand_mentions(self, text: str) -> str:
        """@path/to/file → inline the file so the model sees it immediately."""
        extra = []
        for tok in text.split():
            if tok.startswith("@") and len(tok) > 1:
                p = self.ws.path(tok[1:].rstrip(",.;:"))
                if p.is_file() and p.stat().st_size < 200_000:
                    extra.append(f"\n\n<file path=\"{p}\">\n{p.read_text(errors='replace')}\n</file>")
                    self.ws.read_files.add(p)
        return text + "".join(extra)

    # ── permission policy ──────────────────────────────────────────────
    def needs_ok(self, name: str, args: dict) -> bool:
        if name in self.always or self.mode == "all":
            return False
        if self.computer is not None and name in computer_use.NAMES:
            return True               # the screen, pointer and keyboard ask even in yolo
        if self.images is not None and name in imgtools.NAMES:
            return name in imgtools.ASKS  # changing a workflow asks even in yolo; making a picture doesn't
        if self.mode == "yolo":
            return False
        kind = KIND.get(name, "mcp")
        if kind == "read":
            return False
        if kind == "edit" and self.mode == "edits":
            return not self.ws.inside(self.ws.path(args.get("path")))
        return True

    # ── main loop ──────────────────────────────────────────────────────
    async def run(self, user_text: str, ask: Permission) -> AsyncIterator[Event]:
        self._stop = False
        self.messages.append({"role": "user", "content": self.expand_mentions(user_text)})
        for _ in range(self.max_rounds):
            if self.last_prompt_tokens > self.ctx * 0.8:
                yield Event("info", "Context is 80% full — compacting conversation…")
                await self.compact()
            msg: dict = {"role": "assistant", "content": ""}
            calls: dict[int, dict] = {}
            async for ev in self._stream(calls, msg):
                yield ev
            if calls:
                msg["tool_calls"] = [calls[i] for i in sorted(calls)]
            if not msg["content"]:
                msg["content"] = None if calls else ""
            self.messages.append(msg)
            if not calls or self._stop:
                break
            shot = None
            for c in msg["tool_calls"]:
                name = c["function"]["name"]
                try:
                    args = json.loads(c["function"]["arguments"] or "{}")
                except json.JSONDecodeError:
                    args = {}
                yield Event("tool_call", name, {"args": args, "id": c["id"]})
                at_computer = self.computer is not None and name in computer_use.NAMES
                at_images = self.images is not None and name in imgtools.NAMES
                if self.needs_ok(name, args):
                    preview = self.computer.preview(name, args) if at_computer else \
                        self.images.preview(name, args) if at_images else self.ws.preview(name, args)
                    ans = await ask(name, args, preview)
                    if ans == "always":
                        self.always.add(name)
                    if ans == "no":
                        result = "The user denied this tool call. Ask what they want instead, or try another approach."
                        self.messages.append({"role": "tool", "tool_call_id": c["id"], "content": result})
                        yield Event("tool_result", name, {"result": result, "denied": True})
                        continue
                image = None
                pictures = None
                if at_images:
                    result = await self.images.run(name, args)
                    if isinstance(result, dict):
                        result, pictures = result["text"], result["images"]
                elif name.startswith("mcp__"):
                    result = await self.mcp.call(name, args)
                elif at_computer:
                    result = await self.computer.run(name, args)
                    if isinstance(result, dict):
                        result, image = result["text"], result.get("images") or result["image"]
                else:
                    result = await self.ws.run(name, args)
                self.messages.append({"role": "tool", "tool_call_id": c["id"], "content": result})
                if image:
                    shot = image          # attached after this round's tool results
                yield Event("tool_result", name, {"result": result, "args": args, **({"images": pictures} if pictures else {})})
                if self._stop:
                    break
            if shot:
                self._attach(shot)
            if self._stop:
                break
        yield Event("done")

    def _attach(self, image: str | list[str]) -> None:
        """A screenshot (or watch's few) goes to the model as the user's image (tool results are
        text); only the latest is kept, so the context doesn't fill with pictures."""
        for m in self.messages:
            if m.get("role") == "user" and isinstance(m.get("content"), list):
                m["content"] = "[an earlier screenshot, removed]"
        pics = image if isinstance(image, list) else [image]
        self.messages.append({"role": "user", "content": [
            {"type": "text", "text": "The screenshot:" if len(pics) == 1 else f"The {len(pics)} screenshots, oldest first:"},
            *({"type": "image_url", "image_url": {"url": p}} for p in pics)]})

    async def _stream(self, calls: dict[int, dict], msg: dict) -> AsyncIterator[Event]:
        body = {
            "model": self.model_name,
            "messages": [{"role": "system", "content": self.system_prompt()}, *self.messages],
            "tools": self.tools(), "stream": True, "temperature": self.temperature,
            "stream_options": {"include_usage": True},
        }
        if self.local:
            body["timings_per_token"] = False
        if not self.think and self.local:
            body["chat_template_kwargs"] = {"enable_thinking": False}
            body["reasoning_effort"] = "low"
        try:
            async with httpx.AsyncClient(timeout=httpx.Timeout(10, read=600)) as c:
                async with c.stream("POST", f"{self.api_base}/chat/completions", json=body, headers=self.api_headers) as r:
                    if r.status_code != 200:
                        err = (await r.aread()).decode(errors="replace")[:600]
                        yield Event("error", f"server {r.status_code}: {err}")
                        return
                    async for line in r.aiter_lines():
                        if self._stop:
                            break
                        if not line.startswith("data: ") or line == "data: [DONE]":
                            continue
                        d = json.loads(line[6:])
                        if t := d.get("timings"):
                            self.last_prompt_tokens = t.get("prompt_n", 0) + t.get("cache_n", 0) + t.get("predicted_n", 0)
                            self.total_generated += t.get("predicted_n", 0)
                            yield Event("stats", data=t)
                        if u := d.get("usage"):
                            self.last_prompt_tokens = max(self.last_prompt_tokens, u.get("total_tokens", 0))
                        for ch in d.get("choices", []):
                            delta = ch.get("delta", {})
                            if r_ := delta.get("reasoning_content"):
                                yield Event("think", r_)
                            if t_ := delta.get("content"):
                                msg["content"] += t_
                                yield Event("text", t_)
                            for tc in delta.get("tool_calls") or []:
                                slot = calls.setdefault(tc.get("index", 0), {
                                    "id": "", "type": "function", "function": {"name": "", "arguments": ""}})
                                slot["id"] = tc.get("id") or slot["id"] or f"call_{len(calls)}"
                                f = tc.get("function", {})
                                slot["function"]["name"] += f.get("name") or ""
                                slot["function"]["arguments"] += f.get("arguments") or ""
        except httpx.HTTPError as e:
            yield Event("error", f"Can't reach the model server ({type(e).__name__})."
                        + (" Load a model in the Models tab." if self.local else ""))

    async def compact(self) -> str:
        """Summarise older turns into one message, keep the last few verbatim."""
        if len(self.messages) < 6:
            return "Nothing to compact."
        keep = self.messages[-4:]
        while keep and keep[0]["role"] == "tool":
            keep.pop(0)
        old = self.messages[: len(self.messages) - len(keep)]
        transcript = "\n".join(f"[{m['role']}] {(m['content'] if isinstance(m.get('content'), str) else ('[a screenshot]' if m.get('content') else json.dumps(m.get('tool_calls', ''))))[:3000]}" for m in old)
        body = {"model": self.model_name, "stream": False, "temperature": 0.2, "max_tokens": 1200,
                **({"chat_template_kwargs": {"enable_thinking": False}} if self.local else {}),
                "messages": [{"role": "user", "content":
                              "Summarise this coding session so work can continue: goals, decisions, files touched, "
                              "current state, open todos. Be specific and terse.\n\n" + transcript[-60000:]}]}
        try:
            async with httpx.AsyncClient(timeout=300) as c:
                r = await c.post(f"{self.api_base}/chat/completions", json=body, headers=self.api_headers)
                summary = r.json()["choices"][0]["message"]["content"]
        except Exception as e:
            return f"Compaction failed: {e}"
        self.messages = [{"role": "user", "content": f"[Summary of earlier conversation]\n{summary}"},
                         {"role": "assistant", "content": "Understood — continuing from that summary."}, *keep]
        self.last_prompt_tokens = 0
        return summary
