"""A model that says what a test tells it to: an OpenAI-compatible server on a free port."""
from __future__ import annotations

import asyncio
import json
import tempfile
import unittest
from pathlib import Path

from coral import providers
from coral.agent import Agent
from coral.config import Settings
from coral.mcp import MCPManager


def call(name: str, args, cid: str = "") -> dict:
    return {"call": name, "args": args if isinstance(args, str) else json.dumps(args), "id": cid}


class Fake:
    """`script`: what each request gets, in order (the last one again when they run out): text, a
    call(), a list of both, {"status": 500, "error": "…"}, or a function of the request's body."""

    def __init__(self, *script):
        self.script, self.requests, self.seen = list(script), [], []

    async def __aenter__(self):
        self.server = await asyncio.start_server(self._serve, "127.0.0.1", 0)
        self.base = f"http://127.0.0.1:{self.server.sockets[0].getsockname()[1]}/v1"
        return self

    async def __aexit__(self, *_):
        self.server.close()

    async def _serve(self, r, w):
        try:
            while line := await r.readline():
                path, size = line.split()[1].decode(), 0
                while (h := await r.readline()) not in (b"\r\n", b""):
                    if h.lower().startswith(b"content-length:"):
                        size = int(h.split(b":")[1])
                body = json.loads(await r.readexactly(size)) if size else {}
                self.requests.append(body)
                self.seen.append(path)
                await self._answer(w, body)
        except (ConnectionError, asyncio.IncompleteReadError):
            pass
        finally:
            w.close()

    async def _answer(self, w, body):
        step = self.script.pop(0) if len(self.script) > 1 else self.script[0]
        if callable(step):
            step = step(body)
        if asyncio.iscoroutine(step):
            step = await step
        if isinstance(step, dict) and "status" in step:
            return self._raw(w, step["status"], json.dumps({"error": {"message": step["error"]}}).encode(), "application/json")
        parts = step if isinstance(step, list) else [step]
        finish = "length" if "CUT" in parts else "stop"
        parts = [p for p in parts if p != "CUT"]
        usage = {"prompt_tokens": len(json.dumps(body)) // 4, "completion_tokens": 10}
        if not body.get("stream"):
            text = "".join(p for p in parts if isinstance(p, str))
            return self._raw(w, 200, json.dumps({"choices": [{"message": {"content": text}}], "usage": usage}).encode(), "application/json")
        ev, n = [], 0
        for p in parts:
            if isinstance(p, str):
                ev += [{"choices": [{"delta": {"content": p[i:i + 7]}}]} for i in range(0, len(p), 7)]
            else:
                a = p["args"]
                ev.append({"choices": [{"delta": {"tool_calls": [{"index": n, "id": p["id"] or f"c{len(self.requests)}{n}", "function": {"name": p["call"], "arguments": a[:9]}}]}}]})
                ev.append({"choices": [{"delta": {"tool_calls": [{"index": n, "function": {"arguments": a[9:]}}]}}]})
                n += 1
        ev.append({"choices": [{"delta": {}, "finish_reason": finish}]})
        ev.append({"choices": [], "usage": usage})
        self._raw(w, 200, "".join(f"data: {json.dumps(e)}\n\n" for e in ev).encode() + b"data: [DONE]\n\n", "text/event-stream")

    @staticmethod
    def _raw(w, status, data, kind):
        w.write(f"HTTP/1.1 {status} X\r\nContent-Type: {kind}\r\nContent-Length: {len(data)}\r\n\r\n".encode() + data)


class Case(unittest.IsolatedAsyncioTestCase):
    def setUp(self):
        t = tempfile.TemporaryDirectory(prefix="coral-work-")
        self.addCleanup(t.cleanup)
        self.dir = Path(t.name).resolve()
        self.s = Settings()

    def put(self, name: str, text: str) -> Path:
        p = self.dir / name
        p.parent.mkdir(parents=True, exist_ok=True)
        p.write_text(text)
        return p

    def agent(self, fake: Fake, mode: str = "auto", **settings) -> Agent:
        for k, v in settings.items():
            setattr(self.s, k, v)
        a = Agent(self.dir, MCPManager(), self.s)
        a.use(providers.Provider("fake", fake.base), "fake", 32768)
        a.mode = mode
        self.asked = []
        return a

    async def turn(self, a: Agent, text: str, answer="no"):
        """(its events, what it said, why it ended)."""
        async def ask(name, args, preview, why="", rule=""):
            self.asked.append({"name": name, "args": args, "preview": preview, "why": why, "rule": rule})
            return answer(name, args) if callable(answer) else answer
        ev = [e async for e in a.run(text, ask)]
        return ev, "".join(e.text for e in ev if e.kind == "text"), ev[-1].data["why"]

    @staticmethod
    def results(a: Agent) -> list[str]:
        return [m["content"] for m in a.messages if m["role"] == "tool"]
