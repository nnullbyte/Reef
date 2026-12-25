"""The daemon's image side (images.py): ComfyUI's setup, making pictures, workflows, model
downloads, and a small Ollama-compatible API so workflows with Ollama prompt nodes ask Coral.

    GET  /coral/images              installed, setup, ComfyUI's state, workflows (with what's
                                    missing and their settings), the default, downloads, settings
    POST /coral/images/setup        install ComfyUI (images.setup) in the background
    POST /coral/images/make         {workflow?, prompt, negative?, seed?, steps?, cfg?, width?, height?,
                                    count?, image? (a file: the picture to change)} → server-sent events: status, progress {step, total},
                                    preview {path}, done {images}, error
    POST /coral/images/stop         interrupt what's being made
    POST /coral/images/workflow     {id, changes?, default?, name?} (changes last; default: use it)
    POST /coral/images/delete       {id} the person's workflow, or an edited Reef one back to Reef's
    POST /coral/images/import       {path} a workflow file (the editor's format or API format)
    POST /coral/images/download     {workflow} its missing models; {cancel: "folder/file"}
    POST /coral/images/settings     {image_dir?, image_workflow?, image_idle_min?, image_free_gpu?, image_share?}
    POST /coral/images/comfy        start ComfyUI (for its own editor) → {url}
    POST /coral/images/comfy-stop   stop the one the daemon started (`coral image run` takes its place)
    GET  /api/tags, /api/version, POST /api/generate, /api/chat   (Ollama's, answered by Coral)
"""
from __future__ import annotations

import asyncio
import json
import sys
import time
from pathlib import Path

from . import hardware, images, imgshare

STARTED_AT = time.strftime("%Y-%m-%dT%H:%M:%SZ", time.gmtime())


class ImageSide:
    def __init__(self, daemon):
        self.d = daemon
        self.comfy = images.Comfy(daemon.s)
        self.comfy.on_start = self._keep_shared
        self.downloads = images.Downloads()
        self.setup_proc: asyncio.subprocess.Process | None = None
        self.setup_log: list[str] = []
        self.setup_state = "done" if images.installed() else "none"     # none | running | done | error
        self.making = False

    # ── state ─────────────────────────────────────────────────────────
    def summary(self, w: dict) -> dict:
        miss = images.missing(w)
        return {"id": w["id"], "name": w["name"], "about": w.get("about", ""), "source": w.get("source", "yours"),
                "edited": w.get("source") == "reef" and (images.WORKFLOWS_DIR / f"{w['id']}.json").exists(),
                "note": w.get("note", ""), "edit": bool(w.get("edit")), "params": list(w.get("params", {})), "values": images.values(w),
                "models": [{**m, "have": m not in miss} for m in w.get("models", [])],
                "missing_gb": round(sum(m.get("size_gb") or 0 for m in miss), 2),
                "missing_unknown": [m["file"] for m in miss if not m.get("url")]}

    def state(self) -> dict:
        s = self.d.s
        dl = [{**j, "key": k} for k, j in self.downloads.jobs.items()]
        on_disk = []
        md = images.models_dir()
        if md.exists():
            for f in sorted(md.rglob("*")):
                if f.is_file() and f.suffix in (".safetensors", ".gguf", ".ckpt", ".pt", ".pth", ".sft"):
                    on_disk.append({"folder": str(f.parent.relative_to(md)), "file": f.name, "size_gb": round(f.stat().st_size / 1e9, 2)})
        return {"installed": images.installed(), "version": images.COMFY_TAG,
                "setup": {"state": self.setup_state, "log": self.setup_log[-6:]},
                "comfy": {"state": self.comfy.state, "error": self.comfy.error[-600:], "url": self.comfy.base},
                "making": self.making, "default": self._default_id(),
                "workflows": [self.summary(w) for w in images.workflows()],
                "models": on_disk, "downloads": dl,
                "settings": {"image_dir": str(images.image_dir(s)), "image_workflow": s.image_workflow,
                             "image_idle_min": s.image_idle_min, "image_free_gpu": s.image_free_gpu,
                             "image_share": s.image_share}}

    def _default_id(self) -> str:
        try:
            return images.default_workflow(self.d.s)["id"]
        except images.ImageError:
            return self.d.s.image_workflow

    # ── setup ─────────────────────────────────────────────────────────
    async def setup(self) -> None:
        if self.setup_state == "running":
            return
        self.setup_state, self.setup_log = "running", []
        self.setup_proc = await asyncio.create_subprocess_exec(
            sys.executable, "-m", "coral.cli", "image", "setup", cwd=str(Path(__file__).parent.parent),
            stdout=asyncio.subprocess.PIPE, stderr=asyncio.subprocess.STDOUT)
        asyncio.create_task(self._watch_setup(self.setup_proc))

    async def _watch_setup(self, p) -> None:
        async for raw in p.stdout:
            line = raw.decode(errors="replace").rstrip()
            if line:
                self.setup_log = (self.setup_log + [line])[-200:]
        await p.wait()
        self.setup_state = "done" if p.returncode == 0 and images.installed() else "error"

    # ── workflows ─────────────────────────────────────────────────────
    def _rewrite(self, ct: str, inputs: dict) -> dict:
        return imgshare.ollama_to_coral(self.d.port)(ct, inputs)

    async def convert_pending(self) -> None:
        images.convert_pending(await self.comfy.object_info(), self._rewrite)

    async def share(self) -> None:
        """Coral's workflows and the editor's, brought together now (imgshare.py)."""
        if self.d.s.image_share:
            await asyncio.to_thread(imgshare.share, await self.comfy.object_info(), self.d.port)

    async def _keep_shared(self) -> None:
        proc = self.comfy.proc
        info = await self.comfy.object_info()
        await imgshare.watch(lambda: proc.returncode is None, info, self.d.port, lambda: self.d.s.image_share,
                             lambda line: print(line, flush=True))

    async def import_file(self, path: str) -> dict:
        p = Path(path).expanduser()
        try:
            data = json.loads(p.read_text())
        except (OSError, ValueError) as e:
            raise images.ImageError(f"couldn't read {p.name}: {e}")
        name = p.stem
        if "nodes" in data:
            info = await self.comfy.object_info()
            w = images.wrap(name, images.convert(data, info, self._rewrite), "yours", data)
        else:
            w = images.wrap(name, data, "yours")
        base, n = w["id"], 2
        while any(x["id"] == w["id"] for x in images.workflows()):
            w["id"], n = f"{base}-{n}", n + 1
        return self.summary(images.save_workflow(w))

    # ── making a picture ──────────────────────────────────────────────
    async def make(self, req: dict, emit) -> list[str]:
        """Make pictures with a workflow; progress goes to `emit`. Returns their paths."""
        if self.making:
            raise images.ImageError("a picture is being made: wait, or stop it")
        w = images.workflow(str(req["workflow"])) if req.get("workflow") else images.edit_workflow() if req.get("image") else images.default_workflow(self.d.s)
        if w.get("edit") and not req.get("image"):
            raise images.ImageError(f"{w['name']} changes a picture: add the one to change")
        if req.get("image") and "image" not in w.get("params", {}) and w.get("note") != "converting":
            raise images.ImageError(f"{w['name']} doesn't start from a picture")
        self.making = True
        try:
            if w.get("note") == "converting":
                await emit({"kind": "status", "text": "converting"})
                await self.convert_pending()
                w = images.workflow(w["id"])
            if w.get("note"):
                raise images.ImageError(f"{w['name']} can't run: {w['note']}")
            miss = images.missing(w)
            if miss:
                raise images.ImageError(f"{w['name']} needs {', '.join(m['file'] for m in miss)}: download them in Coral → Images")
            req = await self._magic(w, req, emit)
            await self._make_room(w)
            await emit({"kind": "status", "text": "starting" if self.comfy.state != "ready" else "queued"})
            if req.get("image"):
                req = {**req, "image": await self.comfy.give(str(req["image"]))}
            api = images.apply(w, images.settings_for(w, req))
            return await self.comfy.run(api, emit)
        finally:
            self.making = False

    async def _magic(self, w: dict, req: dict, emit) -> dict:
        """A workflow that wants a written caption ("magic": "ideogram4") gets one from the chat
        model, unless the prompt already is one; without a model, the idea goes in a plain caption."""
        prompt = str(req.get("prompt") or "")
        if w.get("magic") != "ideogram4" or not prompt or images.is_caption(prompt):
            return req
        await emit({"kind": "status", "text": "writing"})
        width = int(req.get("width") or images.values(w).get("width") or 1024)
        height = int(req.get("height") or images.values(w).get("height") or 1024)
        system = images.IDEOGRAM_CAPTION.replace("{ratio}", images.caption_ratio(width, height))
        try:
            text, _ = await self.d.complete({"model": "default", "temperature": 0.7,
                                             "chat_template_kwargs": {"enable_thinking": False},
                                             "messages": [{"role": "system", "content": system}, {"role": "user", "content": prompt}]})
        except Exception:
            text = ""
        cap = images.caption_from(text, prompt)
        await emit({"kind": "caption", "text": cap})
        return {**req, "prompt": cap}

    async def _make_room(self, w: dict) -> None:
        """Unload the language model when it and the workflow's models don't both fit the GPU."""
        if not self.d.s.image_free_gpu or self.d.server.state != "ready":
            return
        try:
            total = hardware.snapshot().gpu.mem_total / 1024         # GB
            llm = (self.d._plan() or {}).get("gpu_gb", 0) + (self.d._plan() or {}).get("kv_gb", 0)
        except Exception:
            return
        md = images.models_dir()
        need = sum((md / m["folder"] / m["file"]).stat().st_size for m in w.get("models", [])
                   if m["folder"] in ("diffusion_models", "checkpoints") and (md / m["folder"] / m["file"]).exists()) / 1e9
        if total and llm + need * 0.9 > total - 0.8:
            await self.d.unload()

    # ── Ollama's API, answered by Coral ───────────────────────────────
    async def ollama(self, method: str, path: str, body: dict) -> dict:
        if path == "/api/version":
            return {"version": "0.12.0"}
        if path == "/api/tags":
            models = await self.d.models()
            return {"models": [{"name": "default", "model": "default", "modified_at": STARTED_AT, "size": 0}]
                    + [{"name": m["id"], "model": m["id"], "modified_at": STARTED_AT, "size": 0} for m in models]}
        if path in ("/api/generate", "/api/chat"):
            if path == "/api/generate":
                msgs = ([{"role": "system", "content": body["system"]}] if body.get("system") else []) \
                    + [{"role": "user", "content": str(body.get("prompt", ""))}]
            else:
                msgs = [{"role": m.get("role", "user"), "content": m.get("content", "")} for m in body.get("messages", [])]
            req = {"model": body.get("model") or "default", "messages": msgs, "stream": False}
            if body.get("think") is False:
                req["chat_template_kwargs"] = {"enable_thinking": False}
            opts = body.get("options") or {}
            if "temperature" in opts:
                req["temperature"] = opts["temperature"]
            if "num_predict" in opts and opts["num_predict"] and opts["num_predict"] > 0:
                req["max_tokens"] = opts["num_predict"]
            text, thinking = await self.d.complete(req)
            base = {"model": body.get("model") or "default", "created_at": time.strftime("%Y-%m-%dT%H:%M:%SZ", time.gmtime()),
                    "done": True, "done_reason": "stop"}
            if path == "/api/generate":
                return {**base, "response": text, "thinking": thinking or None, "context": []}
            return {**base, "message": {"role": "assistant", "content": text, "thinking": thinking or None}}
        raise images.ImageError(f"no {path}")
