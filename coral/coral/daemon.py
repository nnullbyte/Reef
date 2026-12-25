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
    POST /coral/setup               set up what's missing (essentials.py); its progress is status's setup
    GET  /coral/status              engine (state, model, quant, ctx, backend) and hardware
    GET  /coral/catalog             every catalog model with its downloaded quants and the
                                    recommended quant's fit and speed on this machine
    POST /coral/load                {model, quant?, ctx?, reload?} (reload: start again even when
                                    it's loaded, for changed settings)
    GET  /coral/model-settings      {settings: {model: {ctx, kv_quant, think, effort, temperature,
                                    max_tokens, extra_args, chat_template, tool_format}}}: each model's own (config.py)
    POST /coral/model-settings      {model, settings} (null or {} resets it to the defaults)
    POST /coral/plan                {model, quant?, ctx?, kv_quant?} → fit, speed and memory there
    POST /coral/unload
    GET  /coral/downloads           download jobs
    POST /coral/downloads           {model, quant?} queue a download
    POST /coral/downloads/<id>      {action: pause | resume | cancel}
    POST /coral/delete              {model, quant} delete a downloaded quant
    GET  /coral/providers           providers (never their keys)
    GET  /coral/voice               what can listen and speak here (voice.py)
    POST /coral/listen              {path, language?} → {text, language}
    POST /coral/speak               {text, language?, out?} → {path} (a WAV in the runtime folder)
    POST /v1/audio/transcriptions   OpenAI's (multipart, `file`), on the same voice
    POST /v1/audio/speech           OpenAI's ({input}), a WAV back
    GET  /coral/mcp                 configured MCP servers (never their env or headers)
    …    /coral/agent…              agent sessions (sessions.py)
    …    /coral/extras, trust, memory, permissions, plugins, jobs, runs, files, run…
                                    the workspace around them (api.py), with X-Coral-Token
    …    /coral/images…             image generation on ComfyUI (imgserve.py), and Ollama's
         /api/tags, /api/generate…  API answered by Coral (for ComfyUI's Ollama prompt nodes)

It's a small HTTP/1.1 server on asyncio (no extra dependency): JSON in and out, and
streamed answers passed through as chunked server-sent events. Requests carrying a browser
Origin, or a Host that isn't this machine, are refused, so a web page can't drive it.
"""
from __future__ import annotations

import asyncio
import collections
import json
import sys
import tempfile
import time
from dataclasses import asdict, replace
from pathlib import Path

import httpx

from . import download as dl
from . import api, essentials, hardware, images, imgserve, permissions, planner, providers, sessions, voice
from .catalog import BY_KEY, CATALOG
from .config import DATA_DIR, Settings, clean_model_settings, ensure_dirs, model_settings
from .server import Server, find_binary

REASONS = {200: "OK", 400: "Bad Request", 403: "Forbidden", 404: "Not Found", 405: "Method Not Allowed",
           409: "Conflict", 413: "Payload Too Large", 500: "Internal Server Error", 502: "Bad Gateway",
           422: "Unprocessable Content", 503: "Service Unavailable"}
MAX_BODY = 64 * 2**20
MEASURED = DATA_DIR / "measured.json"     # "key:quant" → decode tok/s, shared with the TUI


def load_measured() -> dict:
    try:
        return json.loads(MEASURED.read_text())
    except Exception:
        return {}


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
        self.sessions: dict[str, sessions.Session] = {}
        # The last answers' speeds (llama.cpp's timings), for the Dashboard.
        self.stats = {"decode": 0.0, "prefill": 0.0, "ctx_used": 0, "history": collections.deque(maxlen=12), "at": 0.0}
        self.measured = load_measured()
        self.img = imgserve.ImageSide(self)
        self.runs: dict[str, asyncio.Task] = {}        # commands of the person's own (api.py: /coral/run)
        self.setup = {"state": "idle", "log": []}      # essentials.py, run by setup_essentials()

    # ── the engine ─────────────────────────────────────────────────────
    def _budgets(self) -> tuple[float, float]:
        snap = hardware.snapshot()
        return planner.budgets(self.s, snap.gpu.mem_total, snap.ram_total)

    def engine_settings(self, key: str) -> Settings:
        """The settings a model starts with: its own KV cache and options over the defaults."""
        o = model_settings(self.s, key)
        return replace(self.s, kv_quant=o.get("kv_quant", self.s.kv_quant), extra_args=o.get("extra_args", self.s.extra_args),
                       chat_template=o.get("chat_template", self.s.chat_template))

    def default_ctx(self, m) -> int:
        return min(model_settings(self.s, m.key).get("ctx") or self.s.ctx, m.ctx)

    async def load(self, key: str, quant: str | None = None, ctx: int | None = None, reload: bool = False) -> None:
        m = BY_KEY.get(key)
        if not m:
            raise HTTPError(404, f"no model called {key!r} in the catalog")
        inst = dl.installed_quants(m)
        quant = quant or (self.s.last_quant.get(key) if self.s.last_quant.get(key) in inst else (inst or [None])[0])
        if not quant or quant not in inst:
            raise HTTPError(409, f"{m.name} {quant or ''} isn't downloaded".replace("  ", " "))
        if not find_binary(self.s):
            raise HTTPError(503, "llama-server isn't built: run `coral setup`")
        if self.s.sees() and m.mmproj_gb and not dl.mmproj_file(m, quant):
            dl.enqueue_mmproj(m, quant)       # for next time; it loads without images now
        async with self.lock:
            sv = self.server
            if not reload and sv.model is m and sv.quant == quant and sv.state == "ready" and (not ctx or ctx == sv.ctx):
                return
            await self.img.comfy.free()          # ComfyUI lets the GPU go first
            await sv.start(m, quant, self.engine_settings(key), ctx or self.default_ctx(m))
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

    def _plan(self) -> dict | None:
        sv = self.server
        if not sv.model or sv.quant not in sv.model.sizes:
            return None
        v, r = self._budgets()
        p = planner.plan(sv.model, sv.quant, self.engine_settings(sv.model.key), v, r, sv.ctx or None)
        return {"fit": p.fit, "tps": p.tps, "pp_tps": p.pp_tps, "gpu_gb": round(p.gpu_gb, 1), "cpu_gb": round(p.cpu_gb, 1),
                "kv_gb": round(p.kv_gb, 2), "size_gb": p.size_gb}

    def status(self) -> dict:
        sv, snap = self.server, hardware.snapshot()
        st = self.stats
        return {
            "engine": {"state": sv.state, "model": sv.model.key if sv.model else "", "name": sv.model.name if sv.model else "",
                       "maker": sv.model.maker if sv.model else "",
                       "quant": sv.quant, "ctx": sv.ctx, "uptime": sv.uptime,
                       "since": sv.started if sv.state == "ready" else 0, "offload": sv.offload,
                       "layers": list(sv.layers), "gpu_gb": round(sv.buffers["gpu"] / 1024, 1),
                       "cpu_gb": round(sv.buffers["cpu"] / 1024, 1), "kv_quant": self.s.kv_quant,
                       "threads": self.s.gen_threads(), "batch_threads": self.s.all_threads(),
                       "plan": self._plan(), "backend": self.s.engine(), "built": bool(find_binary(self.s)),
                       "template": sv.template,
                       "log": list(sv.log)[-30:]},
            "stats": {"decode": st["decode"], "prefill": st["prefill"], "ctx_used": st["ctx_used"],
                      "history": list(st["history"]), "at": st["at"]},
            "setup": {"state": self.setup["state"], "log": self.setup["log"][-6:], "have": essentials.status(self.s)},
            "hardware": {"gpu": asdict(snap.gpu), "cpu": snap.cpu, "cpu_name": hardware.cpu_name(),
                         "cores": hardware.physical_cores(), "ram_used": snap.ram_used, "ram_total": snap.ram_total,
                         "swap_used": snap.swap_used, "disk_free": snap.disk_free},
        }

    async def setup_essentials(self) -> None:
        """Set up what Coral needs beyond itself (essentials.py), in a child process; its lines
        go to the log and /coral/status's setup."""
        if self.setup["state"] == "running":
            return
        self.setup = {"state": "running", "log": []}
        p = await asyncio.create_subprocess_exec(
            sys.executable, "-m", "coral.cli", "setup", "voice", cwd=str(Path(__file__).parent.parent),
            stdout=asyncio.subprocess.PIPE, stderr=asyncio.subprocess.STDOUT)
        async for raw in p.stdout:
            line = raw.decode(errors="replace").rstrip()
            if line:
                self.setup["log"] = (self.setup["log"] + [line])[-200:]
                if line.startswith("●"):
                    print(line, flush=True)
        await p.wait()
        self.setup["state"] = "done" if p.returncode == 0 else "error"

    def catalog(self) -> list[dict]:
        v, r = self._budgets()
        out = []
        for m in CATALOG:
            p = planner.best(m, self.s, v, r)
            out.append({"key": m.key, "name": m.name, "maker": m.maker, "tier": m.tier, "params": m.params_label,
                        "moe": m.moe, "total_b": m.total_b, "active_b": m.active_b,
                        "ctx": m.ctx, "released": m.released, "iq": m.iq, "code": m.code, "tags": list(m.tags),
                        "blurb": m.blurb, "installed": dl.installed_quants(m),
                        "quants": [self._quant(m, q, gb, v, r) for q, gb in self._quants(m)],
                        "best": None if not p else {"quant": p.quant, "fit": p.fit, "tps": p.tps,
                                                    "size_gb": p.size_gb, "gpu_pct": p.gpu_pct}})
        return out

    @staticmethod
    def _quants(m) -> list[tuple[str, float]]:
        """The catalog's quants, and any downloaded one it doesn't list (BF16, say)."""
        qs = m.quants()
        have = {q for q, _ in qs}
        return qs + [(q, gb) for q, gb in m.sizes.items() if q not in have and q in dl.installed_quants(m)]

    def _quant(self, m, q: str, gb: float, v: float, r: float) -> dict:
        p = planner.plan(m, q, self.s, v, r)
        return {"quant": q, "size_gb": gb, "fit": p.fit, "tps": self.measured.get(f"{m.key}:{q}", p.tps),
                "measured": f"{m.key}:{q}" in self.measured, "iq": planner.effective_iq(m, p)}

    def _timings(self, t: dict) -> None:
        """llama.cpp's timings for an answer: the Dashboard's speeds, and the measured speed of
        the loaded model (kept with the TUI's, so estimates give way to real numbers)."""
        dec, pre = float(t.get("predicted_per_second") or 0), float(t.get("prompt_per_second") or 0)
        st = self.stats
        if dec > 0 and t.get("predicted_n", 0) >= 8:
            st["decode"] = round(dec, 1)
            st["history"].append(round(dec, 1))
            sv = self.server
            if sv.model:
                k = f"{sv.model.key}:{sv.quant}"
                self.measured = load_measured()
                self.measured[k] = round(dec if k not in self.measured else self.measured[k] * 0.7 + dec * 0.3, 1)
                try:
                    MEASURED.write_text(json.dumps(self.measured, indent=1))
                except OSError:
                    pass
        if pre > 0 and t.get("prompt_n", 0) >= 32:
            st["prefill"] = round(pre)
        st["ctx_used"] = int(t.get("prompt_n", 0)) + int(t.get("cache_n", 0)) + int(t.get("predicted_n", 0))
        st["at"] = time.time()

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
            return p, self._apply(f"{p.name}/{name}", {**body, "model": name}, local=False)
        name = self.local_name(name)
        await self.load(name)
        return p, self._apply(name, {**body, "model": name}, local=True)

    def local_name(self, name: str) -> str:
        """The catalog's name for a local model; "" and "default" are the one loaded, or used last."""
        if name not in ("", "default", "local"):
            return name
        if self.server.state == "ready" and self.server.model:
            return self.server.model.key
        if self.s.last_model:
            return self.s.last_model
        raise HTTPError(409, "no model is loaded: name one, or POST /coral/load")

    async def prepare(self, x, emit) -> str:
        """Before an agent's turn: its model loaded, so its real context and how its tools travel
        are known from the first message. What went wrong, or ""."""
        a = x.agent
        p, name = providers.resolve(self.s, a.model_name)
        if not p.local:
            o = model_settings(self.s, f"{p.name}/{name}")
            a.ctx, a.tool_style, a.quant = o.get("ctx") or p.ctx or self.s.cloud_ctx, o.get("tool_format", "native"), ""
            return ""
        try:
            name = self.local_name(name)
            if not (self.server.state == "ready" and self.server.model and self.server.model.key == name):
                await emit({"kind": "loading", "text": BY_KEY[name].name if name in BY_KEY else name, "data": {}})
            await self.load(name)
        except HTTPError as e:
            return str(e)
        style = model_settings(self.s, name).get("tool_format") or ("native" if self.server.template["tools"] else "prompt")
        if a.quant and (a.quant, a.tool_style) != (self.server.quant, style):
            a.thaw()
        a.ctx, a.quant, a.tool_style = self.server.ctx, self.server.quant, style
        return ""

    def _apply(self, model: str, body: dict, local: bool) -> dict:
        """A model's own settings (the Coral app's) over what the client sent: they're the
        person's explicit choice for that model."""
        o = model_settings(self.s, model)
        if "temperature" in o:
            body["temperature"] = o["temperature"]
        if "max_tokens" in o:
            body["max_tokens"] = o["max_tokens"]
            body.pop("max_completion_tokens", None)
        if local and "think" in o:
            body["chat_template_kwargs"] = {**(body.get("chat_template_kwargs") or {}), "enable_thinking": o["think"]}
        if not local and "effort" in o:
            body["reasoning_effort"] = o["effort"]
        return body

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
                    if not api.allowed(method, path.rstrip("/"), headers):
                        raise HTTPError(403, "this needs the X-Coral-Token header (~/.config/coral/token)")
                    await self._dispatch(method, path, body, writer, headers)
                except (HTTPError, api.ApiError) as e:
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

    async def _dispatch(self, method: str, path: str, raw: bytes, w, headers: dict | None = None) -> None:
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
        if route == ("POST", "/coral/setup"):
            asyncio.create_task(self.setup_essentials())
            return await self._json(w, 200, {"ok": True})
        if route == ("GET", "/coral/status"):
            return await self._json(w, 200, self.status())
        if route == ("GET", "/coral/catalog"):
            return await self._json(w, 200, {"models": self.catalog()})
        if route == ("POST", "/coral/load"):
            b = body()
            await self.load(str(b.get("model") or ""), b.get("quant"), b.get("ctx"), bool(b.get("reload")))
            return await self._json(w, 200, self.status()["engine"])
        if route == ("GET", "/coral/model-settings"):
            return await self._json(w, 200, {"settings": {k: clean_model_settings(v) for k, v in self.s.model_settings.items()},
                                             "defaults": {"ctx": self.s.ctx, "kv_quant": self.s.kv_quant, "temperature": self.s.temperature,
                                                          "extra_args": self.s.extra_args}})
        if route == ("POST", "/coral/model-settings"):
            b = body()
            key = str(b.get("model") or "").strip()
            if not key:
                raise HTTPError(400, "name the model")
            clean = clean_model_settings(b.get("settings") or {})
            ms = dict(self.s.model_settings)
            if clean:
                ms[key] = clean
            else:
                ms.pop(key, None)
            self.s.model_settings = ms
            self.s.save()
            return await self._json(w, 200, {"model": key, "settings": clean})
        if route == ("POST", "/coral/plan"):
            b = body()
            m = BY_KEY.get(str(b.get("model") or ""))
            if not m:
                raise HTTPError(404, "no such model in the catalog")
            inst = dl.installed_quants(m)
            quant = b.get("quant") or self.s.last_quant.get(m.key) or (inst or [None])[0]
            if quant not in m.sizes:
                v, r = self._budgets()
                best = planner.best(m, self.s, v, r)
                quant = best.quant if best else ""
            if quant not in m.sizes:
                raise HTTPError(409, f"{m.name} has no quant to plan for")
            ctx = b.get("ctx") if isinstance(b.get("ctx"), int) and b["ctx"] > 0 else self.default_ctx(m)
            es = self.engine_settings(m.key)
            if b.get("kv_quant") in ("f16", "q8_0", "q4_0"):
                es = replace(es, kv_quant=b["kv_quant"])
            v, r = self._budgets()
            p = planner.plan(m, quant, es, v, r, min(ctx, m.ctx))
            return await self._json(w, 200, {"model": m.key, "quant": quant, "ctx": min(ctx, m.ctx), "max_ctx": m.ctx,
                                             "fit": p.fit, "tps": p.tps, "kv_gb": round(p.kv_gb, 2),
                                             "gpu_gb": round(p.gpu_gb, 1), "cpu_gb": round(p.cpu_gb, 1)})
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
            j = dl.enqueue(m, quant, vision=self.s.sees())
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
        if route == ("GET", "/coral/voice"):
            return await self._json(w, 200, voice.info(self.s))
        if route == ("POST", "/coral/listen"):
            b = body()
            try:
                return await self._json(w, 200, await voice.transcribe(self.s, str(b.get("path") or ""), str(b.get("language") or "auto")))
            except voice.VoiceError as e:
                raise HTTPError(422, str(e))
        if route == ("POST", "/coral/speak"):
            b = body()
            try:
                return await self._json(w, 200, {"path": await voice.speak(self.s, str(b.get("text") or ""), str(b.get("language") or ""), str(b.get("out") or ""))})
            except voice.VoiceError as e:
                raise HTTPError(422, str(e))
        if route == ("POST", "/v1/audio/transcriptions"):
            return await self._transcription(raw, (headers or {}).get("content-type", ""), w)
        if route == ("POST", "/v1/audio/speech"):
            b = body()
            try:
                out = await voice.speak(self.s, str(b.get("input") or ""), str(b.get("language") or ""))
            except voice.VoiceError as e:
                raise HTTPError(422, str(e))
            data = Path(out).read_bytes()
            Path(out).unlink(missing_ok=True)
            return await self._raw(w, 200, data, "audio/wav")
        if path.startswith("/coral/images") or path.startswith("/api/"):
            try:
                return await self._images(method, path.rstrip("/"), body, w)
            except images.ImageError as e:
                raise HTTPError(409, str(e))
        if route == ("GET", "/coral/mcp"):
            return await self._json(w, 200, {"servers": sessions.mcp_servers()})
        r = await api.handle(self, method, route[1], body, lambda: self._stream_to(w))
        if r is not NotImplemented:
            return await self._json(w, 200, r) if r is not None else None
        if path.startswith("/coral/agent"):
            return await self._agent(method, path.rstrip("/"), body, w)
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
                    if p.local:
                        try:
                            if t := r.json().get("timings"):
                                self._timings(t)
                        except ValueError:
                            pass
                    return await self._raw(w, r.status_code, r.content, r.headers.get("content-type", "application/json"))
                async with c.stream("POST", url, json=out, headers=p.headers()) as r:
                    if r.status_code != 200:
                        return await self._raw(w, r.status_code, await r.aread(),
                                               r.headers.get("content-type", "application/json"))
                    await self._head(w, 200, "text/event-stream", chunked=True)
                    tail = b""
                    async for chunk in r.aiter_raw():
                        if chunk:
                            w.write(f"{len(chunk):x}\r\n".encode() + chunk + b"\r\n")
                            await w.drain()
                            if p.local:
                                tail = self._scan(tail + chunk)
                    w.write(b"0\r\n\r\n")
                    await w.drain()
            except httpx.HTTPError as e:
                raise HTTPError(502, f"{p.name} didn't answer ({type(e).__name__})")

    async def _transcription(self, raw: bytes, ctype: str, w) -> None:
        """OpenAI's multipart form: the `file` part (and `language`) on Coral's voice."""
        from email import policy
        from email.parser import BytesParser
        if "multipart/form-data" not in ctype:
            raise HTTPError(400, "send multipart/form-data with a file")
        msg = BytesParser(policy=policy.default).parsebytes(f"Content-Type: {ctype}\r\n\r\n".encode() + raw)
        fields, audio, name = {}, None, "audio.wav"
        for part in msg.iter_parts() if msg.is_multipart() else []:
            n = part.get_param("name", header="content-disposition")
            if n == "file":
                audio, name = part.get_payload(decode=True), part.get_filename() or name
            elif n:
                fields[n] = (part.get_payload(decode=True) or b"").decode(errors="replace")
        if not audio:
            raise HTTPError(400, "no file in the form")
        with tempfile.NamedTemporaryFile(dir=voice.run_dir(), suffix=Path(name).suffix or ".wav") as f:
            f.write(audio)
            f.flush()
            try:
                r = await voice.transcribe(self.s, f.name, fields.get("language") or "auto")
            except voice.VoiceError as e:
                raise HTTPError(422, str(e))
        await self._json(w, 200, r)

    # ── images ───────────────────────────────────────────────────────
    async def complete(self, req: dict) -> tuple[str, str]:
        """One answer, not streamed: (text, reasoning)."""
        p, out = await self.route({**req, "stream": False})
        async with httpx.AsyncClient(timeout=httpx.Timeout(10, read=600)) as c:
            r = await c.post(f"{p.base_url}/chat/completions", json=out, headers=p.headers())
        if r.status_code != 200:
            raise HTTPError(r.status_code, r.text[:300])
        msg = (r.json().get("choices") or [{}])[0].get("message") or {}
        return msg.get("content") or "", msg.get("reasoning_content") or msg.get("reasoning") or ""

    async def _images(self, method: str, path: str, body, w) -> None:
        im = self.img
        if path.startswith("/api/"):
            return await self._json(w, 200, await im.ollama(method, path, body() if method == "POST" else {}))
        if method == "GET" and path == "/coral/images":
            return await self._json(w, 200, im.state())
        if method != "POST":
            raise HTTPError(405, "POST")
        b = body()
        action = path.removeprefix("/coral/images/")
        if action == "setup":
            await im.setup()
            return await self._json(w, 200, im.state())
        if action == "make":
            await self._head(w, 200, "text/event-stream", chunked=True)

            async def emit(obj: dict) -> None:
                data = sessions.sse(obj)
                w.write(f"{len(data):x}\r\n".encode() + data + b"\r\n")
                await w.drain()
            try:
                try:
                    paths = await im.make(b, emit)
                    await emit({"kind": "done", "images": paths})
                except images.ImageError as e:
                    await emit({"kind": "error", "text": str(e)})
                w.write(b"0\r\n\r\n")
                await w.drain()
            except (ConnectionError, OSError):
                await im.comfy.interrupt()          # the client went away: stop it
            return
        if action == "stop":
            await im.comfy.interrupt()
            return await self._json(w, 200, {"ok": True})
        if action == "workflow":
            wf = images.workflow(str(b.get("id") or ""))
            if isinstance(b.get("changes"), dict) and b["changes"]:
                wf, _ = images.change(wf, b["changes"])
            if b.get("name"):
                wf = {**wf, "name": str(b["name"])[:80]}
            if b.get("changes") or b.get("name"):
                images.save_workflow(wf)
            if b.get("default"):
                self.s.image_workflow = wf["id"]
                self.s.save()
            return await self._json(w, 200, im.summary(images.workflow(wf["id"])))
        if action == "delete":
            images.delete_workflow(str(b.get("id") or ""))
            if self.s.image_workflow == b.get("id") and not any(x["id"] == b.get("id") for x in images.workflows()):
                self.s.image_workflow = Settings().image_workflow
                self.s.save()
            return await self._json(w, 200, im.state())
        if action == "import":
            return await self._json(w, 200, await im.import_file(str(b.get("path") or "")))
        if action == "download":
            if b.get("cancel"):
                im.downloads.cancel(str(b["cancel"]))
            else:
                for m in images.missing(images.workflow(str(b.get("workflow") or ""))):
                    if m.get("url"):
                        im.downloads.add(m)
            return await self._json(w, 200, im.state())
        if action == "settings":
            s = self.s
            if isinstance(b.get("image_dir"), str):
                s.image_dir = b["image_dir"]
            if isinstance(b.get("image_workflow"), str):
                s.image_workflow = b["image_workflow"]
            if isinstance(b.get("image_idle_min"), int) and 0 <= b["image_idle_min"] <= 1440:
                s.image_idle_min = b["image_idle_min"]
            if isinstance(b.get("image_free_gpu"), bool):
                s.image_free_gpu = b["image_free_gpu"]
            if isinstance(b.get("image_share"), bool):
                s.image_share = b["image_share"]
            s.save()
            return await self._json(w, 200, im.state())
        if action == "comfy":
            await im.comfy.start()
            await im.convert_pending()           # imported workflows, now that ComfyUI can name their nodes
            await im.share()
            return await self._json(w, 200, {"url": im.comfy.base})
        if action == "comfy-stop":
            if im.making:
                raise HTTPError(409, "a picture is being made")
            await im.comfy.stop()
            return await self._json(w, 200, {"ok": True})
        raise HTTPError(404, f"no {action!r} for images")

    # ── agent sessions ───────────────────────────────────────────────
    async def _stream_to(self, w):
        """Start server-sent events: (emit, end)."""
        await self._head(w, 200, "text/event-stream", chunked=True)

        async def emit(obj: dict) -> None:
            data = sessions.sse(obj)
            w.write(f"{len(data):x}\r\n".encode() + data + b"\r\n")
            await w.drain()

        async def end() -> None:
            try:
                w.write(b"0\r\n\r\n")
                await w.drain()
            except (ConnectionError, OSError):
                pass
        return emit, end

    async def _agent(self, method: str, path: str, body, w) -> None:
        parts = path.split("/")[3:]          # /coral/agent/<id>/<action>
        if not parts:
            if method == "GET":
                return await self._json(w, 200, {"sessions": [x.info() for x in self.sessions.values()]})
            if method == "POST":
                b = body()
                try:
                    cwd = sessions.folder(str(b.get("cwd") or "~"))
                except ValueError as e:
                    raise HTTPError(400, str(e))
                x = sessions.Session(cwd, f"http://127.0.0.1:{self.port}/v1", self.s, key=str(b.get("chat") or ""))
                x.use(self.s, str(b.get("model") or ""))
                if b.get("mode"):
                    x.agent.mode = permissions.mode(str(b["mode"]))
                    # The names of before say it too: "ask" asked before edits, "edits" didn't.
                    x.agent.ask_edits = {"ask": True, "edits": False}.get(str(b["mode"]))
                if isinstance(b.get("ask_edits"), bool):
                    x.agent.ask_edits = b["ask_edits"]
                x.agent.plain = bool(b.get("plain"))
                x.agent.ctx = self.server.ctx or self.s.ctx
                x.agent.instructions = str(b.get("instructions") or "")
                sessions.seed(x.agent, b.get("history") or [])
                x.allow_computer(bool(b.get("computer")), b.get("display"))
                x.allow_images(bool(b.get("images")), self.img)
                x.start_mcp()
                # A client that restarted asks for its conversation again: the one it had is of no use.
                for old in [o for o in self.sessions.values() if b.get("chat") and o.agent.key == x.agent.key]:
                    del self.sessions[old.id]
                    asyncio.create_task(old.close())
                self.sessions[x.id] = x
                return await self._json(w, 200, x.info())
            raise HTTPError(405, "GET or POST")
        x = self.sessions.get(parts[0])
        if not x:
            raise HTTPError(404, "no such session (the daemon may have restarted)")
        action = parts[1] if len(parts) > 1 else ""
        if method == "GET" and not action:
            return await self._json(w, 200, x.info())
        if method == "GET" and action == "changes":
            return await self._json(w, 200, await asyncio.to_thread(x.changes))
        if method != "POST":
            raise HTTPError(405, "POST")
        if action == "send":
            text = str(body().get("text") or "").strip()
            if not text:
                raise HTTPError(400, "nothing to send")
            if x.busy:
                raise HTTPError(409, "this session is still working: stop it first")
            emit, end = await self._stream_to(w)
            x.task = asyncio.create_task(x.turn(text, emit, self.prepare))
            try:
                await x.task
            except asyncio.CancelledError:
                # Stopped (/stop); if the connection itself is being cancelled, that goes on.
                if asyncio.current_task().cancelling():
                    raise
            except (ConnectionError, OSError):
                return
            finally:
                x.task = None
            return await end()
        if action == "steer":
            text = str(body().get("text") or "").strip()
            if not x.busy or not text:
                raise HTTPError(409, "it isn't working: send it instead")
            x.agent.steer(text)
            return await self._json(w, 200, {"ok": True})
        if action == "compact":
            if x.busy:
                raise HTTPError(409, "this session is still working")
            await self.prepare(x, _quiet)
            return await self._json(w, 200, {"summary": await x.agent.compact(force=True)} | x.info())
        if action == "diff":
            return await self._json(w, 200, {"diff": await asyncio.to_thread(x.agent.checkpoints.diff, str(body().get("path") or ""))})
        if action in ("undo", "redo", "revert"):
            if x.busy:
                raise HTTPError(409, "it's still working: stop it first")
            b, c = body(), x.agent.checkpoints
            try:
                if action == "revert":
                    r = {"files": await asyncio.to_thread(c.revert, str(b.get("path") or "")), "label": ""}
                else:
                    r = await asyncio.to_thread(c.undo, b["to"] if isinstance(b.get("to"), int) else None) if action == "undo" else await asyncio.to_thread(c.redo)
            except OSError as e:
                raise HTTPError(409, str(e))
            x.went_back(r["files"])
            return await self._json(w, 200, {"undone": r["files"], "label": r["label"], **await asyncio.to_thread(x.changes)})
        if action == "answer":
            b = body()
            ok = x.answer(int(b.get("ask") or 0), str(b.get("answer") or ""))
            if not ok:
                raise HTTPError(409, "nothing is waiting for that answer")
            return await self._json(w, 200, {"ok": True})
        if action == "set":
            b = body()
            if b.get("mode"):
                x.agent.mode = permissions.mode(str(b["mode"]))
            if "model" in b:
                x.use(self.s, str(b.get("model") or ""))
            if "computer" in b:
                x.allow_computer(bool(b["computer"]), b.get("display"))
            if "images" in b:
                x.allow_images(bool(b["images"]), self.img)
            return await self._json(w, 200, x.info())
        if action == "hidden":
            x.hidden()
            return await self._json(w, 200, {"ok": True})
        if action == "stop":
            x.stop()
            return await self._json(w, 200, x.info())
        if action == "close":
            await x.close()
            self.sessions.pop(x.id, None)
            return await self._json(w, 200, {"closed": x.id})
        raise HTTPError(404, f"no {action!r} for a session")

    def _scan(self, buf: bytes) -> bytes:
        """Look through streamed lines for llama.cpp's timings; return the unfinished line."""
        *lines, rest = buf.split(b"\n")
        for line in lines:
            if line.startswith(b"data: ") and b'"timings"' in line:
                try:
                    if t := json.loads(line[6:]).get("timings"):
                        self._timings(t)
                except ValueError:
                    pass
        return rest[-65536:]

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


async def _quiet(obj: dict) -> None:
    pass


async def serve(model: str | None = None, quant: str | None = None, ctx: int | None = None, port: int | None = None) -> int:
    ensure_dirs()
    api.token()
    d = Daemon()
    port = d.port = port or d.s.daemon_port
    srv = await asyncio.start_server(d.handle, "127.0.0.1", port)
    print(f"● Coral on http://127.0.0.1:{port}  (OpenAI API at /v1; Ctrl+C to stop)", flush=True)
    if d.s.auto_setup and not all(essentials.status(d.s).values()):
        print("● setting up what's missing (whisper.cpp, piper, their models)", flush=True)
        asyncio.create_task(d.setup_essentials())
    if d.s.sees():
        for j in dl.fetch_missing_mmproj():
            print(f"● fetching the mmproj of {j.model.name} {j.quant}", flush=True)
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
        await d.img.comfy.stop()
        await d.server.stop()
    return 0
