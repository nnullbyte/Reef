"""The TUI's engine when Coral's daemon is running: the same face as server.Server, but the
daemon (127.0.0.1:8098) owns llama-server, so the TUI and Reef share one loaded model instead
of each starting their own on the same port."""
from __future__ import annotations

import collections

import httpx

from .catalog import BY_KEY, Model
from .config import Settings


def daemon_url(s: Settings) -> str:
    return f"http://127.0.0.1:{s.daemon_port}"


def daemon_running(s: Settings) -> bool:
    try:
        return httpx.get(daemon_url(s) + "/", timeout=0.5).json().get("coral") == "ok"
    except (httpx.HTTPError, ValueError):
        return False


class DaemonServer:
    """server.Server's attributes, kept in step with GET /coral/status by sync()."""

    remote = True

    def __init__(self, s: Settings):
        self.base = daemon_url(s)
        self.model: Model | None = None
        self.quant = ""
        self.ctx = 0
        self.state = "stopped"
        self.uptime = "—"
        self.offload = ""
        self.template = {"checked": False, "tools": True, "lost": []}
        self.log: collections.deque[str] = collections.deque(maxlen=400)
        self.args: list[str] = []

    @property
    def url(self) -> str:          # the OpenAI API is the daemon's /v1
        return self.base

    def _take(self, e: dict) -> None:
        self.model = BY_KEY.get(e.get("model", ""))
        self.quant, self.ctx = e.get("quant", ""), e.get("ctx", 0)
        self.state, self.uptime, self.offload = e.get("state", "stopped"), e.get("uptime", "—"), e.get("offload", "")
        self.template = e.get("template") or self.template
        lines = e.get("log") or []
        if lines and list(self.log)[-len(lines):] != lines:
            self.log.clear()
            self.log.extend(lines)

    async def sync(self) -> None:
        try:
            async with httpx.AsyncClient(timeout=2) as c:
                self._take((await c.get(self.base + "/coral/status")).json()["engine"])
        except (httpx.HTTPError, ValueError, KeyError):
            self.state = "error"

    async def start(self, m: Model, quant: str, s: Settings, ctx: int) -> None:
        self.model, self.quant, self.state = m, quant, "loading"
        try:
            async with httpx.AsyncClient(timeout=httpx.Timeout(10, read=900)) as c:
                r = await c.post(self.base + "/coral/load", json={"model": m.key, "quant": quant, "ctx": ctx})
                if r.status_code != 200:
                    self.state = "error"
                    self.log.append(r.json().get("error", {}).get("message", r.text))
                    return
                self._take(r.json())
        except httpx.HTTPError as e:
            self.state = "error"
            self.log.append(f"Coral's daemon didn't answer ({type(e).__name__})")

    async def stop(self) -> None:
        try:
            async with httpx.AsyncClient(timeout=15) as c:
                self._take((await c.post(self.base + "/coral/unload")).json())
        except (httpx.HTTPError, ValueError):
            pass
        self.model, self.state = None, "stopped"

    def stop_sync(self) -> None:
        """Leaving the TUI leaves the daemon's model loaded: Reef may be using it."""
