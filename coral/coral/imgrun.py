"""`coral image run`: Coral's ComfyUI by itself, in the terminal, with its own editor.

It's the same ComfyUI, models and workflows (imgshare.py) as Coral's, but it stays until Ctrl+C
instead of stopping when idle, and doesn't need the daemon. On the usual port Coral makes its
pictures with this one too (images.Comfy finds it there).
"""
from __future__ import annotations

import asyncio
import shutil
import signal
import subprocess
import sys

import httpx

from . import api, images, imgshare
from .config import Settings


async def _up(base: str) -> bool:
    try:
        async with httpx.AsyncClient(timeout=2) as c:
            return (await c.get(base + "/system_stats")).status_code == 200
    except httpx.HTTPError:
        return False


async def _daemon_lets_go(s: Settings) -> str:
    """Ask Coral's daemon to stop the ComfyUI it started; why it didn't, or ""."""
    k, _, v = api.token().partition(": ")
    try:
        async with httpx.AsyncClient(timeout=20) as c:
            r = await c.post(f"http://127.0.0.1:{s.daemon_port}/coral/images/comfy-stop", json={}, headers={k: v.strip()})
    except httpx.HTTPError:
        return ""
    return "Coral is making a picture with it: try again when it's done" if r.status_code == 409 else ""


async def run(s: Settings, port: int = 0, browser: bool = True, extra: list[str] | None = None) -> int:
    def say(text: str) -> None:
        print(text, flush=True)

    if not images.installed():
        print("ComfyUI isn't set up: `coral image setup`", file=sys.stderr)
        return 1
    port = port or s.comfy_port
    base = f"http://127.0.0.1:{port}"
    if await _up(base):
        why = await _daemon_lets_go(s) if port == s.comfy_port else ""
        if why or await _up(base):
            print(f"ComfyUI is already running: {base}" + (f"\n{why}" if why else ""), file=sys.stderr)
            return 1
    p, asked = None, 0

    def end() -> None:
        nonlocal asked
        asked += 1
        if p and p.returncode is None:
            p.send_signal(signal.SIGINT) if asked == 1 else p.kill()

    # Before it starts: a script's background job ignores SIGINT, and ComfyUI would inherit that.
    for sig in (signal.SIGINT, signal.SIGTERM, signal.SIGHUP):
        asyncio.get_running_loop().add_signal_handler(sig, end)
    # A session of its own, so Ctrl+C reaches it once, from here.
    p = await asyncio.create_subprocess_exec(*images.comfy_command(s, port), *(extra or []), cwd=str(images.COMFY_DIR), start_new_session=True)
    if asked:
        p.kill()
    while p.returncode is None and not asked and not await _up(base):
        await asyncio.sleep(0.5)
    if p.returncode is None and not asked:
        watching = None
        if s.image_share:
            async with httpx.AsyncClient(timeout=60) as c:
                info = (await c.get(base + "/object_info")).json()
            for line in await asyncio.to_thread(imgshare.share, info, s.daemon_port):
                say(line)
            watching = asyncio.create_task(imgshare.watch(lambda: p.returncode is None, info, s.daemon_port, say=say))
        say(f"● ComfyUI: {base}  (Ctrl+C stops it)")
        if browser and shutil.which("xdg-open"):
            subprocess.Popen(["xdg-open", base], stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL, start_new_session=True)
        await p.wait()
        if watching:
            await watching
    await p.wait()
    return 0 if asked else p.returncode
