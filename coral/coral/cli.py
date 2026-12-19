"""`coral` command line: TUI by default, plus setup / ls / pull / serve (the daemon) / listen / say."""
from __future__ import annotations

import argparse
import asyncio
import os
import shutil
import subprocess
import sys
from pathlib import Path

from . import hardware, planner
from .catalog import BY_KEY, CATALOG
from .config import LLAMA_DIR, Settings, ensure_dirs


def setup(update: bool, kind: str | None = None) -> int:
    """Clone + build llama.cpp for this machine: CUDA (NVIDIA), Vulkan (AMD, Intel) or CPU."""
    ensure_dirs()
    s = Settings.load()
    kind = kind or s.engine()
    if not LLAMA_DIR.exists():
        subprocess.check_call(["git", "clone", "--depth", "1", "https://github.com/ggml-org/llama.cpp", str(LLAMA_DIR)])
    elif update:
        subprocess.check_call(["git", "-C", str(LLAMA_DIR), "pull", "--ff-only"])
    from .essentials import build_env
    env = build_env(print)            # cmake from a venv when the system has none, and CUDA's nvcc
    print(f"building llama.cpp for {kind} ({hardware.gpu().name})")
    subprocess.check_call(["cmake", "-B", "build", *hardware.cmake_flags(kind),
                           "-DGGML_NATIVE=ON", "-DLLAMA_CURL=OFF", "-DCMAKE_BUILD_TYPE=Release",
                           "-DCMAKE_BUILD_RPATH_USE_ORIGIN=ON"], cwd=LLAMA_DIR, env=env)
    subprocess.check_call(["cmake", "--build", "build", f"-j{os.cpu_count()}", "--target", "llama-server", "llama-bench"],
                          cwd=LLAMA_DIR, env=env)
    if s.backend != kind:
        s.backend = kind
        s.save()
    print(f"\n✔ llama-server ({kind}) built at {LLAMA_DIR / 'build/bin/llama-server'}")
    return 0


def ls() -> int:
    s = Settings.load()
    snap = hardware.snapshot()
    v, r = planner.budgets(s, snap.gpu.mem_total, snap.ram_total)
    from .download import installed_quants
    print(f"{'key':<28}{'params':<14}{'quant':<12}{'size':>8}  {'fit':<7}{'tok/s':>6}  {'IQ':>3} {'code':>4}  installed")
    for m in CATALOG:
        p = planner.best(m, s, v, r)
        if not p:
            continue
        print(f"{m.key:<28}{m.params_label:<14}{p.quant:<12}{p.size_gb:>6.1f}GB  {p.fit:<7}{p.tps:>6.0f}  {m.iq:>3} {m.code:>4}  {','.join(installed_quants(m))}")
    return 0


async def _pull(key: str, quant: str | None) -> int:
    """Queue a background download and follow it. Ctrl+C stops watching, not downloading."""
    from . import download as dl
    s = Settings.load()
    m = BY_KEY[key]
    snap = hardware.snapshot()
    v, r = planner.budgets(s, snap.gpu.mem_total, snap.ram_total)
    quant = quant or planner.best(m, s, v, r).quant
    j = dl.enqueue(m, quant, vision=s.sees())
    try:
        while True:
            await asyncio.sleep(1)
            j = dl.load(j.id) or j
            print(f"\r{m.name} {quant}: {j.state:<8} {j.pct:5.1f}%  {j.done / 1e9:.1f}/{j.total / 1e9:.1f} GB  "
                  f"{j.speed / 1e6:.1f} MB/s  eta {j.eta}   ", end="", flush=True)
            if j.state not in dl.ACTIVE:
                break
    except (KeyboardInterrupt, asyncio.CancelledError):
        print("\nstill downloading in the background — `coral` → f4 to watch")
        return 0
    print(f"\n{j.state} {j.error}")
    return 0 if j.state == "done" else 1


async def _listen(path: str, language: str) -> int:
    from . import voice
    try:
        r = await voice.transcribe(Settings.load(), path, language)
    except voice.VoiceError as e:
        print(e, file=sys.stderr)
        return 1
    print(r["text"])
    return 0


async def _say(text: str, language: str, out: str) -> int:
    from . import voice
    try:
        path = await voice.speak(Settings.load(), text, language)
    except voice.VoiceError as e:
        print(e, file=sys.stderr)
        return 1
    if out:
        shutil.move(path, out)
        return 0
    try:
        subprocess.run(["ffplay", "-nodisp", "-autoexit", "-loglevel", "error", path], check=False)
    finally:
        os.unlink(path)
    return 0


def _image(a) -> int:
    from . import images
    if a.icmd == "setup":
        try:
            images.setup(images.torch_backend(hardware.gpu().vendor))
        except images.ImageError as e:
            print(f"couldn't set up ComfyUI: {e}", file=sys.stderr)
            return 1
        return 0
    if a.icmd == "import":
        from .imgimport import import_comfy
        try:
            for line in import_comfy(Path(os.path.expanduser(a.folder))):
                print(line, flush=True)
        except images.ImageError as e:
            print(f"couldn't import: {e}", file=sys.stderr)
            return 1
        return 0
    for w in images.workflows():
        miss = images.missing(w)
        print(f"{w['id']:<40} {w['source']:<6} " + (f"missing {', '.join(m['file'] for m in miss)}" if miss else "ready")
              + (f"  ({w['note']})" if w.get("note") else ""))
    return 0


def main() -> None:
    ap = argparse.ArgumentParser(prog="coral", description="Coral — local AI forge")
    sub = ap.add_subparsers(dest="cmd")
    sp = sub.add_parser("setup", help="build llama.cpp for this machine (CUDA, Vulkan or CPU)")
    sp.add_argument("--update", action="store_true")
    sp.add_argument("--backend", choices=["cuda", "vulkan", "cpu"], help="default: what this machine has")
    sp.add_argument("piece", nargs="?", choices=["llama", "voice", "whisper", "piper", "models"], default="llama",
                    help="llama (llama.cpp, the default), voice (whisper.cpp, piper and their models), or one of those")
    sub.add_parser("ls", help="list catalog with fit/speed for this machine")
    pp = sub.add_parser("pull", help="download a model")
    pp.add_argument("key", choices=list(BY_KEY))
    pp.add_argument("quant", nargs="?")
    sv = sub.add_parser("serve", help="run the Coral daemon (OpenAI-compatible API on 127.0.0.1:8098)")
    sv.add_argument("key", nargs="?", choices=list(BY_KEY), help="a model to load at once")
    sv.add_argument("quant", nargs="?")
    sv.add_argument("--ctx", type=int)
    sv.add_argument("--port", type=int)
    lp = sub.add_parser("listen", help="write down a recording (whisper.cpp or a provider)")
    lp.add_argument("file")
    lp.add_argument("--language", default="auto")
    yp = sub.add_parser("say", help="say something (piper or a provider); --out keeps the WAV")
    yp.add_argument("text")
    yp.add_argument("--language", default="")
    yp.add_argument("--out", default="")
    ip = sub.add_parser("image", help="image generation (ComfyUI): setup, import, ls")
    isub = ip.add_subparsers(dest="icmd", required=True)
    isub.add_parser("setup", help="install ComfyUI, its Python and custom nodes into Coral's data folder")
    im = isub.add_parser("import", help="move the models and workflows of another ComfyUI into Coral's")
    im.add_argument("folder", help="that ComfyUI's folder (the one with models/ and user/)")
    isub.add_parser("ls", help="workflows, and the models each is missing")
    a = ap.parse_args()
    if a.cmd == "image":
        sys.exit(_image(a))
    if a.cmd == "listen":
        sys.exit(asyncio.run(_listen(a.file, a.language)))
    if a.cmd == "say":
        sys.exit(asyncio.run(_say(a.text, a.language, a.out)))
    if a.cmd == "setup":
        if a.piece != "llama":
            from . import essentials
            try:
                st = essentials.setup(Settings.load(), only="" if a.piece == "voice" else a.piece)
            except essentials.SetupError as e:
                print(f"couldn't set up: {e}", file=sys.stderr)
                sys.exit(1)
            sys.exit(0 if all(st.values()) else 1)
        sys.exit(setup(a.update, a.backend))
    if a.cmd == "ls":
        sys.exit(ls())
    if a.cmd == "pull":
        sys.exit(asyncio.run(_pull(a.key, a.quant)))
    if a.cmd == "serve":
        from .daemon import serve
        try:
            sys.exit(asyncio.run(serve(a.key, a.quant, a.ctx, a.port)))
        except KeyboardInterrupt:
            sys.exit(0)
    from .app import run
    run()


if __name__ == "__main__":
    main()
