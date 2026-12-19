"""Agent sessions over the daemon: Reef's Coral app (agent mode) and any local client.

A session is one Agent (agent.py: tools, MCP, permissions, compaction) working in a folder.
It talks to the daemon's own /v1, so a local model loads on demand and its speed shows on the
Dashboard like any chat.

    POST /coral/agent                {cwd, model?, mode?, history?, computer?, display?, images?} → session
    GET  /coral/agent                sessions
    GET  /coral/agent/<id>           session (MCP servers and their tools, todos, context)
    POST /coral/agent/<id>/send      {text} → server-sent events until the turn ends:
                                     text, think, tool_call, tool_result, ask, stats, info,
                                     error, done (one JSON object per `data:` line)
    POST /coral/agent/<id>/answer    {ask, answer: yes | always | no}
    POST /coral/agent/<id>/set       {mode?, model?, computer?, display?}
    POST /coral/agent/<id>/hidden    the client's sign is hidden: a waiting screenshot goes ahead
    POST /coral/agent/<id>/stop      stops the turn at once (what's running is killed)
    POST /coral/agent/<id>/close

A tool that needs permission sends an `ask` event (the tool, its arguments and a preview: a
diff for edits, the command for bash, what the pointer or keyboard will do) and waits for
/answer. `computer: true` lets the agent see the screen and use the pointer and keyboard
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

from . import computer, providers
from .agent import Agent, Event
from .mcp import MCPManager, load_config

MODES = ("ask", "edits", "yolo", "all")
RESULT_MAX = 4000          # what a client is sent of a tool's output (the model gets it all)


class Session:
    def __init__(self, cwd: Path, daemon_base: str):
        self.id = uuid.uuid4().hex[:12]
        self.cwd = cwd
        self.mcp = MCPManager()
        self.agent = Agent(cwd, self.mcp)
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

    def use(self, s, model: str) -> None:
        """Every request goes through the daemon; only whether llama.cpp's own fields may be sent
        depends on who answers."""
        p, _ = providers.resolve(s, model or "default")
        self.model = model or "default"
        self.agent.api_base, self.agent.api_headers = self.daemon_base, {}
        self.agent.local = p.local
        self.agent.model_name = self.model

    def allow_computer(self, on: bool, display: dict | None = None) -> None:
        """Computer use (computer.py) on or off; `display` is the client's Wayland session."""
        if on:
            self.agent.computer = self.agent.computer or computer.Computer()
            self.agent.computer.set_display(display)
            if isinstance(display, dict) and "sign" in display:
                self.sign = bool(display["sign"])
            self.agent.computer.hide, self.agent.computer.show = self._hide_sign, self._show_sign
        else:
            self.agent.computer = None
            self.agent.always -= computer.NAMES

    def allow_images(self, on: bool, side=None) -> None:
        """Making pictures (imgtools.py) on or off; `side` is the daemon's imgserve.ImageSide."""
        from . import imgtools
        if on and side is not None:
            self.agent.images = self.agent.images or imgtools.ImageTools(side)
        else:
            self.agent.images = None
            self.agent.always -= imgtools.NAMES

    def start_mcp(self) -> None:
        self._mcp_task = asyncio.create_task(self.mcp.start_all(self.cwd))

    def info(self) -> dict:
        servers = [{"name": n, "status": sv.status, "error": sv.error, "tools": [t.get("name", "") for t in sv.tools]}
                   for n, sv in self.mcp.servers.items()]
        return {"id": self.id, "cwd": str(self.cwd), "model": self.model, "mode": self.agent.mode, "busy": self.busy,
                "computer": self.agent.computer is not None,
                "ctx": self.agent.ctx, "ctx_used": self.agent.last_prompt_tokens, "todos": self.agent.ws.todos,
                "mcp": servers, "mcp_ready": self._mcp_task is None or self._mcp_task.done(),
                "messages": len(self.agent.messages)}

    async def ask(self, name: str, args: dict, preview: str, emit) -> str:
        n = next(self._ids)
        fut: asyncio.Future = asyncio.get_running_loop().create_future()
        self.asks[n] = fut
        await emit({"kind": "ask", "text": name, "data": {"ask": n, "args": args, "preview": preview}})
        try:
            return await fut
        finally:
            self.asks.pop(n, None)

    def answer(self, n: int, answer: str) -> bool:
        fut = self.asks.get(n)
        if not fut or fut.done() or answer not in ("yes", "always", "no"):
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

    async def turn(self, text: str, emit) -> None:
        """Run one turn, handing every event to `emit` (which raises when the client is gone)."""
        self.busy = True
        self._emit = emit
        if self.agent.images:
            self.agent.images.emit = emit
        try:
            async for ev in self.agent.run(text, lambda n, a, p: self.ask(n, a, p, emit)):
                await emit(_plain(ev))
        except (ConnectionError, asyncio.CancelledError):
            self.agent.stop()
            self.deny_all()
            raise
        finally:
            self.busy = False
            self._emit = None

    def stop(self) -> None:
        """Stop now: the turn is cancelled where it is (a running tool's process is killed)."""
        self.agent.stop()
        self.deny_all()
        if self.task and not self.task.done():
            self.task.cancel()

    async def close(self) -> None:
        self.stop()
        self.agent.stop()
        self.deny_all()
        if self._mcp_task and not self._mcp_task.done():
            self._mcp_task.cancel()
        await self.mcp.stop_all()


def _plain(ev: Event) -> dict:
    data = dict(ev.data)
    if ev.kind == "tool_result" and isinstance(data.get("result"), str) and len(data["result"]) > RESULT_MAX:
        data["result"] = data["result"][:RESULT_MAX] + "\n…"
    return {"kind": ev.kind, "text": ev.text, "data": data}


def seed(agent: Agent, history: list) -> None:
    """Earlier turns of a conversation (after a daemon restart): plain user and assistant text."""
    for m in history[-40:]:
        if isinstance(m, dict) and m.get("role") in ("user", "assistant") and isinstance(m.get("content"), str):
            agent.messages.append({"role": m["role"], "content": m["content"]})


def mcp_servers(cwd: Path | None = None) -> list[dict]:
    """The configured MCP servers (from ~/.config/coral/mcp.json and the folder's .mcp.json),
    without their env or headers, which may hold keys."""
    out = []
    for name, cfg in load_config(cwd or Path.home()).items():
        if not isinstance(cfg, dict):
            continue
        out.append({"name": name, "kind": "http" if cfg.get("url") else "stdio",
                    "target": cfg.get("url") or " ".join([str(cfg.get("command", ""))] + [str(a) for a in cfg.get("args", [])])})
    return out


def folder(raw: str) -> Path:
    p = Path(os.path.expanduser(raw or "~")).resolve()
    if not p.is_dir():
        raise ValueError(f"{raw} isn't a folder")
    return p


def sse(obj: dict) -> bytes:
    return ("data: " + json.dumps(obj) + "\n\n").encode()
