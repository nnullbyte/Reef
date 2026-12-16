"""`coral` command line: TUI by default, plus setup / ls / pull / serve / bench."""
from __future__ import annotations

import argparse
import asyncio
import os
import shutil
import subprocess
import sys

from . import hardware, planner
from .catalog import BY_KEY, CATALOG
from .config import LLAMA_DIR, Settings, ensure_dirs


def setup(update: bool) -> int:
    """Clone + build llama.cpp with CUDA for this GPU (sm_86 for RTX 30xx)."""
    ensure_dirs()
    if not LLAMA_DIR.exists():
        subprocess.check_call(["git", "clone", "--depth", "1", "https://github.com/ggml-org/llama.cpp", str(LLAMA_DIR)])
    elif update:
        subprocess.check_call(["git", "-C", str(LLAMA_DIR), "pull", "--ff-only"])
    cuda = "/opt/cuda/bin" if os.path.isdir("/opt/cuda/bin") else "/usr/local/cuda/bin"
    env = os.environ | {"PATH": f"{cuda}:{os.environ['PATH']}"}
    cc = "86"
    try:
        cc = subprocess.run(["nvidia-smi", "--query-gpu=compute_cap", "--format=csv,noheader"],
                            capture_output=True, text=True).stdout.split()[0].replace(".", "")
    except Exception:
        pass
    subprocess.check_call(["cmake", "-B", "build", "-DGGML_CUDA=ON", f"-DCMAKE_CUDA_ARCHITECTURES={cc}",
                           "-DGGML_NATIVE=ON", "-DLLAMA_CURL=OFF", "-DCMAKE_BUILD_TYPE=Release",
                           "-DCMAKE_BUILD_RPATH_USE_ORIGIN=ON"], cwd=LLAMA_DIR, env=env)
    subprocess.check_call(["cmake", "--build", "build", f"-j{os.cpu_count()}", "--target", "llama-server", "llama-bench"],
                          cwd=LLAMA_DIR, env=env)
    print(f"\n✔ llama-server built at {LLAMA_DIR / 'build/bin/llama-server'}")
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
    j = dl.enqueue(m, quant, vision=s.vision)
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


async def _serve(key: str, quant: str | None, ctx: int | None) -> int:
    from .download import installed_quants
    from .server import Server
    s = Settings.load()
    m = BY_KEY[key]
    q = quant or (installed_quants(m) or [None])[0]
    if not q:
        print("not installed — run `coral pull`")
        return 1
    sv = Server()
    await sv.start(m, q, s, ctx or min(s.ctx, m.ctx))
    print("\n".join(list(sv.log)[-15:]))
    if sv.state != "ready":
        print("failed")
        return 1
    print(f"\n● {m.name} ready — OpenAI API at {sv.url}/v1  (Ctrl+C to stop)")
    try:
        await sv.proc.wait()
    finally:
        await sv.stop()
    return 0


def main() -> None:
    ap = argparse.ArgumentParser(prog="coral", description="Coral — local AI forge")
    sub = ap.add_subparsers(dest="cmd")
    sp = sub.add_parser("setup", help="build llama.cpp with CUDA")
    sp.add_argument("--update", action="store_true")
    sub.add_parser("ls", help="list catalog with fit/speed for this machine")
    pp = sub.add_parser("pull", help="download a model")
    pp.add_argument("key", choices=list(BY_KEY))
    pp.add_argument("quant", nargs="?")
    sv = sub.add_parser("serve", help="run a model as an OpenAI-compatible server (headless)")
    sv.add_argument("key", choices=list(BY_KEY))
    sv.add_argument("quant", nargs="?")
    sv.add_argument("--ctx", type=int)
    a = ap.parse_args()
    if a.cmd == "setup":
        sys.exit(setup(a.update))
    if a.cmd == "ls":
        sys.exit(ls())
    if a.cmd == "pull":
        sys.exit(asyncio.run(_pull(a.key, a.quant)))
    if a.cmd == "serve":
        sys.exit(asyncio.run(_serve(a.key, a.quant, a.ctx)))
    if not shutil.which("nvidia-smi"):
        print("warning: nvidia-smi not found; GPU telemetry disabled", file=sys.stderr)
    from .app import run
    run()


if __name__ == "__main__":
    main()
