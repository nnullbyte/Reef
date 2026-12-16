"""`coral serve`: the long-running Coral daemon Reef, the TUI's peers and any OpenAI client use.

One address, http://127.0.0.1:8098 (Settings.daemon_port), localhost only:

  OpenAI-compatible
    GET  /v1/models                 local models that are downloaded, and "provider/model" for
                                    every other provider
    POST /v1/chat/completions       routed by "model": a local catalog key loads it on demand
                                    (the quant last used or the first downloaded) and goes to
                                    llama-server; "provider/model" goes to that provider; ""
                                    or "default" is whatever is loaded (or the last model used)
  Coral's own
    GET  /coral/status              engine (state, model, quant, ctx, backend) and hardware
    GET  /coral/catalog             every catalog model with its downloaded quants and the
                                    recommended quant's fit and speed on this machine
    POST /coral/load                {model, quant?, ctx?}
    POST /coral/unload
    GET  /coral/downloads           download jobs
    POST /coral/downloads           {model, quant?} queue a download
    POST /coral/downloads/<id>      {action: pause | resume | cancel}
    POST /coral/delete              {model, quant} delete a downloaded quant
    GET  /coral/providers           providers (never their keys)

It's a small HTTP/1.1 server on asyncio (no extra dependency): JSON in and out, and
streamed answers passed through as chunked server-sent events. Requests carrying a browser
Origin, or a Host that isn't this machine, are refused, so a web page can't drive it.
"""
from __future__ import annotations

import asyncio
import json
import time
from dataclasses import asdict

import httpx

from . import download as dl
from . import hardware, planner, providers
from .catalog import BY_KEY, CATALOG
from .config import Settings, ensure_dirs
from .server import Server, find_binary

REASONS = {200: "OK", 400: "Bad Request", 403: "Forbidden", 404: "Not Found", 405: "Method Not Allowed",
           409: "Conflict", 413: "Payload Too Large", 500: "Internal Server Error", 502: "Bad Gateway",
           503: "Service Unavailable"}
MAX_BODY = 64 * 2**20


class HTTPError(Exception):
    def __init__(self, status: int, message: str):
        super().__init__(message)
        self.status = status


class Daemon:
    def __init__(self, s: Settings | None = None):
        self.s = s or Settings.load()
        self.server = Server()
        self.lock = asyncio.Lock()          # one load at a time
        self._models_cache: tuple[float, list] = (0.0, [])
        self.port = self.s.daemon_port

    # ── the engine ─────────────────────────────────────────────────────
    def _budgets(self) -> tuple[float, float]:
        snap = hardware.snapshot()
        return planner.budgets(self.s, snap.gpu.mem_total, snap.ram_total)

    async def load(self, key: str, quant: str | None = None, ctx: int | None = None) -> None:
        m = BY_KEY.get(key)
        if not m:
            raise HTTPError(404, f"no model called {key!r} in the catalog")
        inst = dl.installed_quants(m)
        quant = quant or (self.s.last_quant.get(key) if self.s.last_quant.get(key) in inst else (inst or [None])[0])
        if not quant or quant not in inst:
            raise HTTPError(409, f"{m.name} {quant or ''} isn't downloaded".replace("  ", " "))
        if not find_binary(self.s):
            raise HTTPError(503, "llama-server isn't built: run `coral setup`")
        async with self.lock:
            sv = self.server
            if sv.model is m and sv.quant == quant and sv.state == "ready" and (not ctx or ctx == sv.ctx):
                return
            await sv.start(m, quant, self.s, ctx or min(self.s.ctx, m.ctx))
            if sv.state != "ready":
                tail = "\n".join(list(sv.log)[-8:])
                raise HTTPError(500, f"{m.name} didn't start:\n{tail}")
            self.s.last_model = key
            self.s.last_quant = {**self.s.last_quant, key: quant}
            self.s.save()

    async def unload(self) -> None:
        async with self.lock:
            await self.server.stop()
            self.server.model = None

    def status(self) -> dict:
        sv, snap = self.server, hardware.snapshot()
        return {
            "engine": {"state": sv.state, "model": sv.model.key if sv.model else "", "name": sv.model.name if sv.model else "",
                       "quant": sv.quant, "ctx": sv.ctx, "uptime": sv.uptime, "offload": sv.offload,
                       "backend": self.s.engine(), "built": bool(find_binary(self.s)), "log": list(sv.log)[-30:]},
            "hardware": {"gpu": asdict(snap.gpu), "cpu": snap.cpu, "cpu_name": hardware.cpu_name(),
                         "cores": hardware.physical_cores(), "ram_used": snap.ram_used, "ram_total": snap.ram_total,
                         "swap_used": snap.swap_used, "disk_free": snap.disk_free},
        }

    def catalog(self) -> list[dict]:
        v, r = self._budgets()
        out = []
        for m in CATALOG:
            p = planner.best(m, self.s, v, r)
            out.append({"key": m.key, "name": m.name, "maker": m.maker, "tier": m.tier, "params": m.params_label,
                        "ctx": m.ctx, "released": m.released, "iq": m.iq, "code": m.code, "tags": list(m.tags),
                        "blurb": m.blurb, "installed": dl.installed_quants(m),
                        "quants": [{"quant": q, "size_gb": gb} for q, gb in m.quants()],
                        "best": None if not p else {"quant": p.quant, "fit": p.fit, "tps": p.tps,
                                                    "size_gb": p.size_gb, "gpu_pct": p.gpu_pct}})
        return out

    async def models(self) -> list[dict]:
        t, cached = self._models_cache
        if time.time() - t < 300 and cached:
            local = [{"id": m.key, "object": "model", "owned_by": "local"} for m in CATALOG if dl.installed_quants(m)]
            return local + cached
        remote = []
        for p in providers.all_providers(self.s)[1:]:
            remote += [{"id": f"{p.name}/{n}", "object": "model", "owned_by": p.name} for n in await p.list_models()]
        self._models_cache = (time.time(), remote)
        local = [{"id": m.key, "object": "model", "owned_by": "local"} for m in CATALOG if dl.installed_quants(m)]
        return local + remote

    # ── chat ──────────────────────────────────────────────────────────
    async def route(self, body: dict) -> tuple[providers.Provider, dict]:
        """Which provider answers, and the body to send it (its own model name)."""
        want = str(body.get("model") or "")
        p, name = providers.resolve(self.s, want)
        if not p.local:
            return p, {**body, "model": name}
        if name in ("", "default", "local"):
            if self.server.state == "ready" and self.server.model:
                name = self.server.model.key
            elif self.s.last_model:
                name = self.s.last_model
            else:
                raise HTTPError(409, "no model is loaded: name one, or POST /coral/load")
        await self.load(name)
        return p, {**body, "model": name}

    # ── HTTP ──────────────────────────────────────────────────────────
    async def handle(self, reader: asyncio.StreamReader, writer: asyncio.StreamWriter) -> None:
        try:
            while True:
                req = await self._read_request(reader)
                if req is None:
                    break
                method, path, headers, body = req
                try:
                    self._check_origin(headers)
                    await self._dispatch(method, path, body, writer)
                except HTTPError as e:
                    await self._json(writer, e.status, {"error": {"message": str(e), "code": e.status}})
                except Exception as e:   # a bug, not the client's fault
                    await self._json(writer, 500, {"error": {"message": f"{type(e).__name__}: {e}", "code": 500}})
                if headers.get("connection", "").lower() == "close":
                    break
        except (ConnectionError, asyncio.IncompleteReadError):
            pass
        finally:
            try:
                writer.close()
                await writer.wait_closed()
            except Exception:
                pass

    async def _read_request(self, reader):
        try:
            line = await reader.readline()
        except (ConnectionError, ValueError):
            return None
        if not line:
            return None
        try:
            method, target, _ = line.decode("latin-1").split(" ", 2)
        except ValueError:
            return None
        headers = {}
        while True:
            h = await reader.readline()
            if h in (b"\r\n", b"\n", b""):
                break
            k, _, v = h.decode("latin-1").partition(":")
            headers[k.strip().lower()] = v.strip()
        n = int(headers.get("content-length") or 0)
        if n > MAX_BODY:
            raise ConnectionError("body too large")
        body = await reader.readexactly(n) if n else b""
        return method.upper(), target.split("?", 1)[0], headers, body

    def _check_origin(self, headers: dict) -> None:
        host = headers.get("host", "").rsplit(":", 1)[0]
        if host not in ("127.0.0.1", "localhost", "[::1]", ""):
            raise HTTPError(403, "Coral only answers on this machine")
        if headers.get("origin"):
            raise HTTPError(403, "Coral doesn't take requests from web pages")

    async def _dispatch(self, method: str, path: str, raw: bytes, w) -> None:
        def body() -> dict:
            if not raw:
                return {}
            try:
                d = json.loads(raw)
            except ValueError:
                raise HTTPError(400, "the body isn't JSON")
            if not isinstance(d, dict):
                raise HTTPError(400, "the body must be a JSON object")
            return d

        route = (method, path.rstrip("/") or "/")
        if route == ("GET", "/v1/models"):
            return await self._json(w, 200, {"object": "list", "data": await self.models()})
        if route == ("POST", "/v1/chat/completions"):
            return await self._chat(body(), w)
        if route == ("GET", "/coral/status"):
            return await self._json(w, 200, self.status())
        if route == ("GET", "/coral/catalog"):
            return await self._json(w, 200, {"models": self.catalog()})
        if route == ("POST", "/coral/load"):
            b = body()
            await self.load(str(b.get("model") or ""), b.get("quant"), b.get("ctx"))
            return await self._json(w, 200, self.status()["engine"])
        if route == ("POST", "/coral/unload"):
            await self.unload()
            return await self._json(w, 200, self.status()["engine"])
        if route == ("GET", "/coral/downloads"):
            return await self._json(w, 200, {"downloads": [asdict(j) | {"id": dl.job_id(BY_KEY[j.key], j.quant)}
                                                           for j in dl.jobs() if j.key in BY_KEY]})
        if route == ("POST", "/coral/downloads"):
            b = body()
            m = BY_KEY.get(str(b.get("model") or ""))
            if not m:
                raise HTTPError(404, "no such model in the catalog")
            v, r = self._budgets()
            quant = b.get("quant") or (planner.best(m, self.s, v, r) or planner.Plan("", 0, 0, 0, 0, "", 0, 0, 0)).quant
            if quant not in m.sizes:
                raise HTTPError(400, f"{m.name} has no quant {quant!r}")
            j = dl.enqueue(m, quant, vision=self.s.vision)
            return await self._json(w, 200, asdict(j) | {"id": dl.job_id(m, quant)})
        if method == "POST" and path.startswith("/coral/downloads/"):
            jid, action = path.rsplit("/", 1)[1], str(body().get("action") or "")
            if action not in ("pause", "resume", "cancel") or not dl.load(jid):
                raise HTTPError(400, "action is pause, resume or cancel, on a download that exists")
            dl.control(jid, action)
            return await self._json(w, 200, asdict(dl.load(jid) or dl.Job("", "")))
        if route == ("POST", "/coral/delete"):
            b = body()
            m = BY_KEY.get(str(b.get("model") or ""))
            q = str(b.get("quant") or "")
            if not m or q not in dl.installed_quants(m):
                raise HTTPError(404, "that model and quant aren't downloaded")
            if self.server.model is m and self.server.quant == q:
                await self.unload()
            dl.delete(m, q)
            return await self._json(w, 200, {"deleted": f"{m.key}:{q}"})
        if route == ("GET", "/coral/providers"):
            return await self._json(w, 200, {"providers": [p.public() for p in providers.all_providers(self.s)]})
        if route == ("GET", "/"):
            return await self._json(w, 200, {"coral": "ok", "port": self.port})
        raise HTTPError(404, f"no {method} {path}")

    async def _chat(self, body: dict, w) -> None:
        p, out = await self.route(body)
        url = f"{p.base_url}/chat/completions"
        timeout = httpx.Timeout(10, read=900)
        async with httpx.AsyncClient(timeout=timeout) as c:
            try:
                if not out.get("stream"):
                    r = await c.post(url, json=out, headers=p.headers())
                    return await self._raw(w, r.status_code, r.content, r.headers.get("content-type", "application/json"))
                async with c.stream("POST", url, json=out, headers=p.headers()) as r:
                    if r.status_code != 200:
                        return await self._raw(w, r.status_code, await r.aread(),
                                               r.headers.get("content-type", "application/json"))
                    await self._head(w, 200, "text/event-stream", chunked=True)
                    async for chunk in r.aiter_raw():
                        if chunk:
                            w.write(f"{len(chunk):x}\r\n".encode() + chunk + b"\r\n")
                            await w.drain()
                    w.write(b"0\r\n\r\n")
                    await w.drain()
            except httpx.HTTPError as e:
                raise HTTPError(502, f"{p.name} didn't answer ({type(e).__name__})")

    async def _head(self, w, status: int, ctype: str, length: int | None = None, chunked: bool = False) -> None:
        lines = [f"HTTP/1.1 {status} {REASONS.get(status, 'Status')}", f"Content-Type: {ctype}", "Cache-Control: no-store"]
        lines.append("Transfer-Encoding: chunked" if chunked else f"Content-Length: {length or 0}")
        w.write(("\r\n".join(lines) + "\r\n\r\n").encode())
        await w.drain()

    async def _raw(self, w, status: int, data: bytes, ctype: str) -> None:
        await self._head(w, status, ctype, len(data))
        w.write(data)
        await w.drain()

    async def _json(self, w, status: int, obj) -> None:
        await self._raw(w, status, json.dumps(obj).encode(), "application/json")


async def serve(model: str | None = None, quant: str | None = None, ctx: int | None = None, port: int | None = None) -> int:
    ensure_dirs()
    d = Daemon()
    port = d.port = port or d.s.daemon_port
    srv = await asyncio.start_server(d.handle, "127.0.0.1", port)
    print(f"● Coral on http://127.0.0.1:{port}  (OpenAI API at /v1; Ctrl+C to stop)", flush=True)
    if model:
        try:
            await d.load(model, quant, ctx)
            print(f"● {d.server.model.name} {d.server.quant} loaded", flush=True)
        except HTTPError as e:
            print(f"couldn't load {model}: {e}", flush=True)
    try:
        async with srv:
            await srv.serve_forever()
    finally:
        await d.server.stop()
    return 0
