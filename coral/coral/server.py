"""llama-server process manager with hardware-tuned launch flags."""
from __future__ import annotations

import asyncio
import collections
import re
import shlex
import shutil
import subprocess
import time
from functools import lru_cache
from pathlib import Path

import httpx

from . import template
from .catalog import Model
from .config import LLAMA_DIR, Settings
from .download import mmproj_file, weight_file


def _die_with_parent() -> None:
    """Linux: SIGTERM llama-server if Coral dies, so VRAM is never left orphaned."""
    try:
        import ctypes
        import signal
        ctypes.CDLL("libc.so.6").prctl(1, signal.SIGTERM)   # PR_SET_PDEATHSIG
    except Exception:
        pass


def _lib_env(binary: str) -> dict:
    """llama.cpp ships shared libs next to the binary; make sure they resolve wherever it lives."""
    import os
    d = str(Path(binary).parent)
    return os.environ | {"LD_LIBRARY_PATH": d + (":" + os.environ["LD_LIBRARY_PATH"] if os.environ.get("LD_LIBRARY_PATH") else "")}


def find_binary(s: Settings) -> str | None:
    for c in (s.llama_server, str(LLAMA_DIR / "build/bin/llama-server"), shutil.which("llama-server") or ""):
        if c and Path(c).is_file():
            return c
    return None


@lru_cache(maxsize=4)
def help_text(binary: str) -> str:
    try:
        return subprocess.run([binary, "--help"], capture_output=True, text=True, timeout=20, env=_lib_env(binary)).stdout
    except Exception:
        return ""


def build_args(binary: str, m: Model, quant: str, s: Settings, ctx: int, n_cpu_moe: int | None = None) -> list[str]:
    w = weight_file(m, quant)
    if not w:
        raise FileNotFoundError(f"{m.name} {quant} is not downloaded")
    h = help_text(binary)
    a = [binary, "-m", str(w), "--host", "127.0.0.1", "--port", str(s.port), "-c", str(ctx),
         "-t", str(s.gen_threads()), "-tb", str(s.all_threads()), "--jinja", "--metrics",
         "-b", "2048", "-ub", "1024"]
    a += ["-fa", "on"] if "--flash-attn" in h else []
    if s.kv_quant != "f16":
        a += ["-ctk", s.kv_quant, "-ctv", s.kv_quant]
    if "--fit" in h and n_cpu_moe is None:
        # llama.cpp measures real free VRAM and offloads layers/experts to fill it
        a += ["--fit", "on", "--fit-target", str(s.vram_reserve_mb)]
    else:
        a += ["-ngl", "999"]
        if m.moe and n_cpu_moe:
            a += ["--n-cpu-moe", str(n_cpu_moe)]
    if "--no-webui" in h:
        a.append("--no-webui")
    elif re.search(r"--no-ui\b", h):
        a.append("--no-ui")
    # What was read of a prompt is kept: moved along when its middle changes, and set aside in RAM
    # when another conversation (a title, a subagent) takes the slot.
    if "--cache-reuse" in h:
        a += ["--cache-reuse", "256"]
    if "--cache-ram" in h:
        a += ["--cache-ram", str(s.prompt_cache_mb)]
    if s.chat_template:                # another template than the model's own: a file, or one of llama.cpp's
        t = Path(s.chat_template).expanduser()
        a += ["--chat-template-file", str(t)] if t.is_file() else ["--chat-template", s.chat_template]
    if s.extra_args:
        a += shlex.split(s.extra_args)
    if s.sees() and (mm := mmproj_file(m, quant)):
        a += ["--mmproj", str(mm)]
    if "--parallel" in h:
        a += ["--parallel", "1"]   # single user: whole context to one slot
    return a


class Server:
    def __init__(self):
        self.proc: asyncio.subprocess.Process | None = None
        self.model: Model | None = None
        self.quant = ""
        self.ctx = 0
        self.state = "stopped"     # stopped | loading | ready | error
        self.log: collections.deque[str] = collections.deque(maxlen=400)
        self.started = 0.0
        self.offload = ""          # human summary parsed from the log
        self.layers = (0, 0)       # (on the GPU, in all) from "offloaded n/m layers to GPU"
        self.buffers = {"gpu": 0.0, "cpu": 0.0}   # MiB of weights on each side, from the log
        self.args: list[str] = []
        self.template = {"checked": False, "tools": True, "lost": []}    # whether its chat template carries tools (template.py)
        self._reader: asyncio.Task | None = None

    @property
    def url(self) -> str:
        return f"http://127.0.0.1:{self._port}"

    _port = 8099

    @property
    def uptime(self) -> str:
        if self.state != "ready":
            return "—"
        s = int(time.time() - self.started)
        return f"{s // 3600}h{s % 3600 // 60:02d}m" if s >= 3600 else f"{s // 60}m{s % 60:02d}s"

    async def start(self, m: Model, quant: str, s: Settings, ctx: int) -> None:
        await self.stop()
        binary = find_binary(s)
        if not binary:
            self.state = "error"
            self.log.append("llama-server not found — run `coral setup`.")
            return
        self._port = s.port
        self.args = build_args(binary, m, quant, s, ctx)
        self.model, self.quant, self.ctx = m, quant, ctx
        self.state, self.offload = "loading", ""
        self.layers, self.buffers = (0, 0), {"gpu": 0.0, "cpu": 0.0}
        self.log.append("$ " + " ".join(Path(x).name if i == 0 else x for i, x in enumerate(self.args)))
        self.proc = await asyncio.create_subprocess_exec(
            *self.args, stdout=asyncio.subprocess.PIPE, stderr=asyncio.subprocess.STDOUT, preexec_fn=_die_with_parent,
            env=_lib_env(binary))
        self._reader = asyncio.create_task(self._read())
        ok = await self._wait_ready()
        self.state = "ready" if ok else "error"
        if ok:
            self.started = time.time()
            self.template = await template.check(self.url)
            if not self.template["tools"]:
                self.log.append(f"Coral: this chat template leaves out {', '.join(self.template['lost'])}, so tools go through the prompt")

    async def _read(self) -> None:
        assert self.proc and self.proc.stdout
        async for raw in self.proc.stdout:
            line = raw.decode(errors="replace").rstrip()
            if not line:
                continue
            self.log.append(line)
            low = line.lower()
            if "offloaded" in low and "layers to gpu" in low:
                self.offload = line.split(":", 1)[-1].strip()
                if m := re.search(r"offloaded (\d+)/(\d+) layers", low):
                    self.layers = (int(m[1]), int(m[2]))
            if m := re.search(r"(\w+?)\d* model buffer size\s*=\s*([\d.]+) mib", low):
                side = "cpu" if m[1].startswith("cpu") else "gpu"
                self.buffers[side] += float(m[2])
            if "cuda0 model buffer size" in low or "cpu_mapped model buffer size" in low:
                self.offload += ("  " if self.offload else "") + line.split("load_tensors:")[-1].strip()

    async def _wait_ready(self, timeout: float = 900) -> bool:
        t0 = time.time()
        async with httpx.AsyncClient(timeout=3) as c:
            while time.time() - t0 < timeout:
                if self.proc is None or self.proc.returncode is not None:
                    return False
                try:
                    if (await c.get(f"{self.url}/health")).status_code == 200:
                        return True
                except httpx.HTTPError:
                    pass
                await asyncio.sleep(0.5)
        return False

    async def stop(self) -> None:
        if self.proc and self.proc.returncode is None:
            self.proc.terminate()
            try:
                await asyncio.wait_for(self.proc.wait(), 10)
            except asyncio.TimeoutError:
                self.proc.kill()
        self.proc, self.state = None, "stopped"
        if self._reader:
            self._reader.cancel()

    def stop_sync(self) -> None:
        if self.proc and self.proc.returncode is None:
            self.proc.terminate()
