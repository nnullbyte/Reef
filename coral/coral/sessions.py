"""Agent sessions over the daemon: Reef's Coral app and any local client.

A session is one Agent (agent.py) working in a folder. It talks to the daemon's own /v1, so a
local model loads on demand and its speed shows on the Dashboard like any chat.

    POST /coral/agent                {cwd, chat?, model?, mode?, history?, instructions?, computer?, display?,
                                     images?, ask_edits?, plain?} → session. `chat` names the conversation, so its undo
                                     survives a daemon that restarted; cwd "~" is a chat without a folder
    GET  /coral/agent                sessions
    GET  /coral/agent/<id>           session (MCP servers and their tools, todos, context)
    POST /coral/agent/<id>/send      {text} → server-sent events until the turn ends: text, think,
                                     tool_call, tool_result, output (a command's, as it comes), sub (what a
                                     subagent does), ask, verify, stats, context, changes, loading, info,
                                     error, done (one JSON object per `data:` line)
    POST /coral/agent/<id>/steer     {text}: said while it works; it reads it at its next step
    POST /coral/agent/<id>/answer    {ask, answer: yes | always | save | no | "no: what instead"}
    POST /coral/agent/<id>/set       {mode?, model?, computer?, display?}
    POST /coral/agent/<id>/hidden    the client's sign is hidden: a waiting screenshot goes ahead
    POST /coral/agent/<id>/stop      stops the turn at once (what's running is killed)
    POST /coral/agent/<id>/compact   sums up the older turns
    GET  /coral/agent/<id>/changes   {files: [{path, status, added, removed}], checkpoints, partial, redo}
    POST /coral/agent/<id>/diff      {path?} → {diff} since the conversation began
    POST /coral/agent/<id>/undo      {to?} the last turn's changes, or back to a checkpoint; /redo; /revert {path}
    POST /coral/agent/<id>/close

A tool that needs permission sends an `ask` event (the tool, its arguments, a preview, why it's
asked and the rule "always" stands for) and waits for /answer: always is for this conversation,
save keeps the rule. `computer: true` lets the agent see the screen and use the pointer and keyboard
(computer.py); `display` is {WAYLAND_DISPLAY, HYPRLAND_INSTANCE_SIGNATURE, sign?}. With `sign` the
client shows that Coral is in control: before each screenshot it gets a `sign` event ("hide"),
hides it and answers /hidden; after, a `sign` event "show". A client that goes away
mid-turn stops the turn and denies what it was asked.
"""
from __future__ import annotations

import asyncio
import itertools
import json
import os
import time
import uuid
from pathlib import Path

from . import computer, permissions, providers, web
from .agent import Agent, Event
from .config import HOME
from .mcp import MCPManager, load_config

MODES = permissions.MODES
RESULT_MAX = 6000          # what a client is sent of a tool's output (the model gets it as it is)
OUTPUT_MAX = 100_000       # … and of a command's, as it comes
MCP_WAIT = 20              # seconds the first message waits for the MCP servers: their tools are part of the prompt


class Session:
    def __init__(self, cwd: Path, daemon_base: str, s, key: str = "", work: bool | None = None):
        self.id = uuid.uuid4().hex[:12]
        self.cwd = cwd
        self.s = s
        self.mcp = MCPManager()
        self.agent = Agent(cwd, self.mcp, s, key=key or self.id, work=cwd != HOME if work is None else work)
        self.agent.emit = self._live
        self.agent.route = self.route
        self.daemon_base = daemon_base
        self.model = "default"
        self.created = time.time()
        self.busy = False
        self.asks: dict[int, asyncio.Future] = {}
        self._ids = itertools.count(1)
        self._mcp_task: asyncio.Task | None = None
        self.task: asyncio.Task | None = None     # the turn under way
        self.sign = False                          # the client shows a sign while in control
        self._emit = None                          # the turn's emit, while there is one
        self._hidden: asyncio.Event | None = None
        self._out, self._out_n, self._out_at = "", 0, 0.0

    def route(self, model: str) -> tuple[str, dict, bool, str]:
        """Every request goes through the daemon; only whether llama.cpp's own fields may be sent
        depends on who answers."""
        return self.daemon_base, {}, providers.resolve(self.s, model or "default")[0].local, model or "default"

    def use(self, s, model: str) -> None:
        self.model = model or "default"
        # With no model chosen, a folder's work goes to the one Settings names for code.
        name = self.model
        if name == "default" and self.agent.work:
            name = s.task_models.get("code") or name
        a = self.agent
        if a.model_name != name:
            a.thaw()
        a.api_base, a.api_headers, a.local, a.model_name = self.route(name)

    def allow_computer(self, on: bool, display: dict | None = None) -> None:
        """Computer use (computer.py) on or off; `display` is the client's Wayland session."""
        if on:
            c = self.agent.computer or computer.Computer()
            c.set_display(display)
            if isinstance(display, dict) and "sign" in display:
                self.sign = bool(display["sign"])
            c.hide, c.show = self._hide_sign, self._show_sign
            self.agent.set_computer(c)
        else:
            self.agent.set_computer(None)

    def allow_images(self, on: bool, side=None) -> None:
        """Making pictures (imgtools.py) on or off; `side` is the daemon's imgserve.ImageSide."""
        from . import imgtools
        self.agent.set_images((self.agent.images or imgtools.ImageTools(side)) if on and side is not None else None)

    def start_mcp(self) -> None:
        self._mcp_task = asyncio.create_task(self.mcp.start_all(self.cwd))

    def info(self) -> dict:
        servers = [{"name": n, "status": sv.status, "error": sv.error, "tools": [t.get("name", "") for t in sv.tools]}
                   for n, sv in self.mcp.servers.items()]
        a = self.agent
        return {"id": self.id, "cwd": str(self.cwd), "model": self.model, "mode": a.mode, "busy": self.busy, "work": a.work,
                "computer": a.computer is not None, "sandboxed": a.ws.sandboxed,
                "ctx": a.ctx, "ctx_used": a.last_prompt_tokens, "todos": a.ws.todos,
                "mcp": servers, "mcp_ready": self._mcp_task is None or self._mcp_task.done(),
                "messages": len(a.messages)}

    # ── asking ─────────────────────────────────────────────────────────
    async def ask(self, name: str, args: dict, preview: str, emit, why: str = "", rule: str = "") -> str:
        n = next(self._ids)
        fut: asyncio.Future = asyncio.get_running_loop().create_future()
        self.asks[n] = fut
        await emit({"kind": "ask", "text": name, "data": {"ask": n, "args": args, "preview": preview, "why": why, "rule": rule}})
        try:
            return await fut
        finally:
            self.asks.pop(n, None)

    def answer(self, n: int, answer: str) -> bool:
        fut = self.asks.get(n)
        if not fut or fut.done() or answer not in ("yes", "always", "save", "no") and not answer.startswith("no:"):
            return False
        fut.set_result(answer)
        return True

    async def _hide_sign(self) -> None:
        if not (self.sign and self._emit):
            return
        self._hidden = asyncio.Event()
        await self._emit({"kind": "sign", "text": "hide", "data": {}})
        try:
            await asyncio.wait_for(self._hidden.wait(), computer.SIGN_WAIT)
        except asyncio.TimeoutError:
            pass
        finally:
            self._hidden = None

    async def _show_sign(self) -> None:
        if self.sign and self._emit:
            await self._emit({"kind": "sign", "text": "show", "data": {}})

    def hidden(self) -> None:
        if self._hidden:
            self._hidden.set()

    def deny_all(self) -> None:
        for fut in list(self.asks.values()):
            if not fut.done():
                fut.set_result("no")

    # ── a turn ─────────────────────────────────────────────────────────
    async def _live(self, ev: Event) -> None:
        """What happens inside a tool. A command's output goes in pieces, a few a second."""
        if not self._emit:
            return
        if ev.kind != "output":
            await self._emit(_plain(ev))
            return
        self._out += ev.text
        if time.time() - self._out_at > 0.1:
            await self._flush()

    async def _flush(self) -> None:
        text, self._out = self._out, ""
        left = OUTPUT_MAX - self._out_n
        if text and left > 0 and self._emit:
            self._out_n += len(text)
            self._out_at = time.time()
            await self._emit({"kind": "output", "text": text[:left] + ("\n…" if len(text) > left else ""), "data": {}})

    async def turn(self, text: str, emit, prepare=None) -> None:
        """Run one turn, handing every event to `emit` (which raises when the client is gone).
        `prepare` gets the model ready first (the daemon's)."""
        self.busy = True
        self._emit = emit
        a = self.agent
        if a.images:
            a.images.emit = emit
        try:
            if prepare and (wrong := await prepare(self, emit)):
                await emit({"kind": "error", "text": wrong, "data": {}})
                await emit({"kind": "done", "text": "", "data": {"why": "error"}})
                return
            if self._mcp_task and not self._mcp_task.done():
                await asyncio.wait([self._mcp_task], timeout=MCP_WAIT)
            async for ev in a.run(text, lambda n, args, p, why="", rule="": self.ask(n, args, p, emit, why, rule)):
                if ev.kind in ("tool_result", "verify"):
                    await self._flush()
                    self._out_n = 0
                if ev.kind == "done" and a._recorded:
                    await emit({"kind": "changes", "text": "", "data": await asyncio.to_thread(self.totals)})
                await emit(_plain(ev))
        except (ConnectionError, asyncio.CancelledError):
            a.stop()
            self.deny_all()
            raise
        finally:
            a.settle()
            self.busy = False
            self._emit = None
            self._out, self._out_n = "", 0

    def stop(self) -> None:
        """Stop now: the turn is cancelled where it is (a running tool's process is killed)."""
        self.agent.stop()
        self.deny_all()
        if self.task and not self.task.done():
            self.task.cancel()

    async def close(self) -> None:
        self.stop()
        if self._mcp_task and not self._mcp_task.done():
            self._mcp_task.cancel()
        await self.agent.end()
        await self.mcp.stop_all()

    # ── what changed ───────────────────────────────────────────────────
    def changes(self) -> dict:
        c = self.agent.checkpoints
        if not self.agent.work or not c.available:
            return {"files": [], "checkpoints": [], "partial": False, "redo": False}
        try:
            return {"files": c.changes(), "checkpoints": [{k: x[k] for k in ("n", "label", "time")} for x in c.list()], "partial": c.partial, "redo": c.can_redo}
        except OSError as e:
            return {"files": [], "checkpoints": [], "partial": False, "redo": False, "error": str(e)}

    def totals(self) -> dict:
        f = self.changes()["files"]
        return {"files": len(f), "added": sum(x["added"] for x in f), "removed": sum(x["removed"] for x in f)}

    def went_back(self, files: list[str]) -> None:
        """Files changed under the agent: it has to look again."""
        if files:
            self.agent.messages.append({"role": "user", "content": f"[The user put back files as they were before: {', '.join(files[:20])}"
                                        + (" and more" if len(files) > 20 else "") + ". Read them again before changing them.]"})
            self.agent.messages.append({"role": "assistant", "content": "I'll read them again first."})


def _plain(ev: Event) -> dict:
    data = dict(ev.data)
    if isinstance(data.get("result"), str) and len(data["result"]) > RESULT_MAX:
        data["result"] = data["result"][:RESULT_MAX] + "\n…"
    return {"kind": ev.kind, "text": ev.text, "data": data}


def seed(agent: Agent, history: list) -> None:
    """Earlier turns of a conversation (after a daemon restart): plain user and assistant text."""
    for m in history[-40:]:
        if isinstance(m, dict) and m.get("role") in ("user", "assistant") and isinstance(m.get("content"), str):
            if m["role"] == "user":
                agent.ws.seen |= web.addresses(m["content"])
            last = agent.messages[-1] if agent.messages else None
            if last and last["role"] == m["role"]:            # the steps between two answers aren't here
                last["content"] += "\n\n" + m["content"]
            else:
                agent.messages.append({"role": m["role"], "content": m["content"]})


def mcp_servers(cwd: Path | None = None) -> list[dict]:
    """The configured MCP servers (mcp.load_config), without their env or headers, which may hold keys."""
    return [{"name": name, "kind": "http" if cfg.get("url") else "stdio", "disabled": bool(cfg.get("disabled")),
             "target": cfg.get("url") or " ".join([str(cfg.get("command", ""))] + [str(a) for a in cfg.get("args", [])])}
            for name, cfg in load_config(cwd or HOME).items()]


def folder(raw: str) -> Path:
    p = Path(os.path.expanduser(raw or "~")).resolve()
    if not p.is_dir():
        raise ValueError(f"{raw} isn't a folder")
    return p


def sse(obj: dict) -> bytes:
    return ("data: " + json.dumps(obj) + "\n\n").encode()
