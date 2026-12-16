"""Minimal MCP client (stdio + streamable HTTP) — enough for tools/list and tools/call.

Config format is the same as Claude Code / Claude Desktop:
  ~/.config/coral/mcp.json  and  <project>/.mcp.json
  {"mcpServers": {"name": {"command": "npx", "args": [...], "env": {...}}}}
  {"mcpServers": {"name": {"url": "http://localhost:3000/mcp", "headers": {...}}}}
"""
from __future__ import annotations

import asyncio
import itertools
import json
import os
from pathlib import Path

import httpx

from .config import MCP_FILE

PROTO = "2025-06-18"


def load_config(cwd: Path) -> dict:
    servers: dict = {}
    for f in (MCP_FILE, cwd / ".mcp.json"):
        try:
            servers.update(json.loads(f.read_text()).get("mcpServers", {}))
        except Exception:
            pass
    return servers


class MCPServer:
    def __init__(self, name: str, cfg: dict):
        self.name, self.cfg = name, cfg
        self.tools: list[dict] = []
        self.status = "off"
        self.error = ""
        self._ids = itertools.count(1)
        self._proc: asyncio.subprocess.Process | None = None
        self._pending: dict[int, asyncio.Future] = {}
        self._reader: asyncio.Task | None = None
        self._http: httpx.AsyncClient | None = None
        self._session: str | None = None

    # ── transport ──────────────────────────────────────────────────────
    async def _send_stdio(self, msg: dict) -> None:
        assert self._proc and self._proc.stdin
        self._proc.stdin.write((json.dumps(msg) + "\n").encode())
        await self._proc.stdin.drain()

    async def _read_stdio(self) -> None:
        assert self._proc and self._proc.stdout
        async for line in self._proc.stdout:
            try:
                msg = json.loads(line)
            except Exception:
                continue
            fut = self._pending.pop(msg.get("id"), None) if "id" in msg else None
            if fut and not fut.done():
                fut.set_result(msg)

    async def _request(self, method: str, params: dict | None = None, timeout: float = 60) -> dict:
        rid = next(self._ids)
        msg = {"jsonrpc": "2.0", "id": rid, "method": method, "params": params or {}}
        if self._http:
            hdr = {"Accept": "application/json, text/event-stream", "MCP-Protocol-Version": PROTO}
            if self._session:
                hdr["Mcp-Session-Id"] = self._session
            r = await self._http.post(self.cfg["url"], json=msg, headers=hdr, timeout=timeout)
            r.raise_for_status()
            self._session = r.headers.get("mcp-session-id", self._session)
            if "text/event-stream" in r.headers.get("content-type", ""):
                for ln in r.text.splitlines():
                    if ln.startswith("data:"):
                        d = json.loads(ln[5:])
                        if d.get("id") == rid:
                            return self._unwrap(d)
                raise RuntimeError("no response in event stream")
            return self._unwrap(r.json())
        fut = asyncio.get_running_loop().create_future()
        self._pending[rid] = fut
        await self._send_stdio(msg)
        return self._unwrap(await asyncio.wait_for(fut, timeout))

    @staticmethod
    def _unwrap(msg: dict) -> dict:
        if "error" in msg:
            raise RuntimeError(msg["error"].get("message", str(msg["error"])))
        return msg.get("result", {})

    async def _notify(self, method: str) -> None:
        msg = {"jsonrpc": "2.0", "method": method}
        if self._http:
            hdr = {"Mcp-Session-Id": self._session} if self._session else {}
            await self._http.post(self.cfg["url"], json=msg, headers=hdr)
        else:
            await self._send_stdio(msg)

    # ── lifecycle ──────────────────────────────────────────────────────
    async def start(self) -> None:
        self.status = "starting"
        try:
            if "url" in self.cfg:
                self._http = httpx.AsyncClient(headers=self.cfg.get("headers", {}))
            else:
                env = os.environ | {k: str(v) for k, v in self.cfg.get("env", {}).items()}
                self._proc = await asyncio.create_subprocess_exec(
                    self.cfg["command"], *self.cfg.get("args", []), env=env,
                    stdin=asyncio.subprocess.PIPE, stdout=asyncio.subprocess.PIPE,
                    stderr=asyncio.subprocess.DEVNULL)
                self._reader = asyncio.create_task(self._read_stdio())
            await self._request("initialize", {
                "protocolVersion": PROTO, "capabilities": {},
                "clientInfo": {"name": "coral", "version": "0.1"}}, timeout=45)
            await self._notify("notifications/initialized")
            self.tools = (await self._request("tools/list")).get("tools", [])
            self.status = "ready"
        except Exception as e:
            self.status, self.error = "error", str(e)[:200]

    async def call(self, tool: str, args: dict) -> str:
        res = await self._request("tools/call", {"name": tool, "arguments": args}, timeout=300)
        out = []
        for c in res.get("content", []):
            if c.get("type") == "text":
                out.append(c["text"])
            else:
                out.append(f"[{c.get('type')} content]")
        text = "\n".join(out) or json.dumps(res.get("structuredContent", res))[:20000]
        return ("ERROR: " if res.get("isError") else "") + text

    async def stop(self) -> None:
        if self._proc and self._proc.returncode is None:
            self._proc.terminate()
        if self._http:
            await self._http.aclose()
        self.status = "off"


class MCPManager:
    def __init__(self):
        self.servers: dict[str, MCPServer] = {}

    async def start_all(self, cwd: Path) -> None:
        for name, cfg in load_config(cwd).items():
            if name in self.servers or cfg.get("disabled"):
                continue
            s = MCPServer(name, cfg)
            self.servers[name] = s
            await s.start()

    def tool_schemas(self) -> list[dict]:
        out = []
        for s in self.servers.values():
            if s.status != "ready":
                continue
            for t in s.tools:
                out.append({"type": "function", "function": {
                    "name": f"mcp__{s.name}__{t['name']}"[:64],
                    "description": (t.get("description") or "")[:1024],
                    "parameters": t.get("inputSchema") or {"type": "object", "properties": {}}}})
        return out

    async def call(self, full: str, args: dict) -> str:
        _, server, tool = full.split("__", 2)
        s = self.servers.get(server)
        if not s or s.status != "ready":
            return f"ERROR: MCP server {server} is not running"
        return await s.call(tool, args)

    async def stop_all(self) -> None:
        for s in self.servers.values():
            await s.stop()
