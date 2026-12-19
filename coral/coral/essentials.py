"""What Coral needs beyond itself, set up in its own folder without root (`coral setup voice`,
and by the daemon at start while `auto_setup` is on).

    BIN_DIR    ~/.local/share/coral/bin: whisper-cli, whisper-server (whisper.cpp, built here for
               the GPU like llama.cpp) and piper (piper-tts in its own venv), linked so voice.py
               and Reef find them before anything on PATH
    voice dir  ~/.local/share/coral/voice: a whisper model for listening, a tiny one for the wake
               word, and piper voices (English and Spanish)
    TOOLS_DIR  ~/.local/share/coral/tools: a venv with CMake and Ninja, used only when the system
               has no cmake to build with

Each piece is skipped when it's already there, so running it again only fills gaps.
"""
from __future__ import annotations

import os
import shutil
import subprocess
import sys
from pathlib import Path

from . import hardware
from .config import DATA_DIR, Settings

BIN_DIR = DATA_DIR / "bin"
TOOLS_DIR = DATA_DIR / "tools"
WHISPER_DIR = DATA_DIR / "whisper.cpp"
PIPER_DIR = DATA_DIR / "piper"
WHISPER_TAG = "v1.9.6"
HF = "https://huggingface.co"
WHISPER_MODEL = ("ggml-large-v3-turbo-q5_0.bin", f"{HF}/ggerganov/whisper.cpp/resolve/main/ggml-large-v3-turbo-q5_0.bin")
WAKE_MODEL = ("ggml-tiny-q5_1.bin", f"{HF}/ggerganov/whisper.cpp/resolve/main/ggml-tiny-q5_1.bin")
VOICES = {
    "en": "en/en_US/lessac/medium/en_US-lessac-medium",
    "es": "es/es_AR/daniela/high/es_AR-daniela-high",
}


class SetupError(Exception):
    pass


def voice_dir(s: Settings) -> Path:
    return Path(os.path.expanduser(s.voice_dir)) if s.voice_dir else DATA_DIR / "voice"


def _run(cmd, say, cwd=None, env=None) -> None:
    say("$ " + " ".join(str(c) for c in cmd))
    p = subprocess.run([str(c) for c in cmd], cwd=cwd, env=env)
    if p.returncode != 0:
        raise SetupError(f"{Path(str(cmd[0])).name} failed ({p.returncode})")


def _link(target: Path, name: str) -> None:
    BIN_DIR.mkdir(parents=True, exist_ok=True)
    link = BIN_DIR / name
    if link.is_symlink() or link.exists():
        link.unlink()
    link.symlink_to(target)


def _venv(path: Path, say) -> Path:
    py = path / ".venv" / "bin" / "python"
    if not py.exists():
        _run([sys.executable, "-m", "venv", path / ".venv"], say)
        _run([py, "-m", "pip", "install", "--upgrade", "pip"], say)
    return py


def build_env(say) -> dict:
    """PATH with cmake and ninja (the system's, or a venv's) and CUDA's compiler."""
    env = dict(os.environ)
    if not shutil.which("cmake"):
        py = _venv(TOOLS_DIR, say)
        if not (TOOLS_DIR / ".venv/bin/cmake").exists():
            say("● CMake (the system has none)")
            _run([py, "-m", "pip", "install", "cmake", "ninja"], say)
        env["PATH"] = f"{TOOLS_DIR / '.venv/bin'}:{env['PATH']}"
    if cuda := hardware.cuda_path():
        env["PATH"] = f"{cuda}:{env['PATH']}"
    return env


# ── the pieces ──────────────────────────────────────────────────────────────
def whisper_bin() -> Path:
    return WHISPER_DIR / "build" / "bin" / "whisper-cli"


def piper_bin() -> Path:
    return PIPER_DIR / ".venv" / "bin" / "piper"


def status(s: Settings) -> dict:
    """What's here and what's missing: {piece: bool}."""
    vd = voice_dir(s)
    from . import voice
    return {
        "whisper": bool(voice._stt_bin()),
        "whisper_model": any(m for m in vd.glob("ggml-*.bin") if "tiny" not in m.name) if vd.is_dir() else False,
        "wake_model": any(vd.glob("ggml-tiny*.bin")) if vd.is_dir() else False,
        "piper": bool(voice._tts_bin()),
        "voices": all((vd / (Path(v).name + ".onnx")).exists() for v in VOICES.values()) if vd.is_dir() else False,
    }


def setup_whisper(kind: str, say) -> None:
    if not shutil.which("git"):
        raise SetupError("git isn't installed")
    env = build_env(say)
    if not (WHISPER_DIR / "CMakeLists.txt").exists():
        say(f"● whisper.cpp {WHISPER_TAG}")
        _run(["git", "clone", "--depth", "1", "--branch", WHISPER_TAG, "https://github.com/ggml-org/whisper.cpp", WHISPER_DIR], say)
    say(f"● building whisper.cpp ({kind})")
    gen = ["-G", "Ninja"] if shutil.which("ninja", path=env["PATH"]) else []
    _run(["cmake", "-B", "build", *gen, *hardware.cmake_flags(kind), "-DGGML_NATIVE=ON", "-DCMAKE_BUILD_TYPE=Release",
          "-DWHISPER_BUILD_TESTS=OFF", "-DWHISPER_BUILD_EXAMPLES=ON", "-DCMAKE_BUILD_RPATH_USE_ORIGIN=ON"], say, WHISPER_DIR, env)
    _run(["cmake", "--build", "build", f"-j{os.cpu_count()}", "--target", "whisper-cli", "whisper-server"], say, WHISPER_DIR, env)
    _link(whisper_bin(), "whisper-cli")
    if (WHISPER_DIR / "build/bin/whisper-server").exists():
        _link(WHISPER_DIR / "build/bin/whisper-server", "whisper-server")


def setup_piper(say) -> None:
    say("● piper")
    py = _venv(PIPER_DIR, say)
    _run([py, "-m", "pip", "install", "piper-tts"], say)
    _link(piper_bin(), "piper")


def fetch(url: str, dest: Path, say) -> None:
    import httpx
    if dest.exists():
        return
    dest.parent.mkdir(parents=True, exist_ok=True)
    part = dest.with_name(dest.name + ".part")
    have = part.stat().st_size if part.exists() else 0
    say(f"● {dest.name}")
    with httpx.stream("GET", url, follow_redirects=True, timeout=httpx.Timeout(30, read=120),
                      headers={"Range": f"bytes={have}-"} if have else {}) as r:
        if r.status_code == 200:
            have = 0
        elif r.status_code != 206:
            r.raise_for_status()
        with open(part, "ab" if have else "wb") as fh:
            for chunk in r.iter_bytes(1 << 20):
                fh.write(chunk)
    part.rename(dest)


def setup_models(s: Settings, st: dict, say) -> None:
    vd = voice_dir(s)
    if not st["whisper_model"]:
        fetch(WHISPER_MODEL[1], vd / WHISPER_MODEL[0], say)
    if not st["wake_model"]:
        fetch(WAKE_MODEL[1], vd / WAKE_MODEL[0], say)
    for path in VOICES.values():
        name = Path(path).name
        for ext in (".onnx", ".onnx.json"):
            fetch(f"{HF}/rhasspy/piper-voices/resolve/main/{path}{ext}", vd / (name + ext), say)


def setup(s: Settings, say=print, only: str = "") -> dict:
    """Fill what's missing (or one piece: whisper, piper, models). Returns the status after."""
    st = status(s)
    kind = s.engine() if hasattr(s, "engine") else hardware.backend()
    if only in ("", "whisper") and not st["whisper"]:
        setup_whisper(kind, say)
    if only in ("", "piper") and not st["piper"]:
        setup_piper(say)
    if only in ("", "models"):
        setup_models(s, st, say)
    st = status(s)
    say("● ready" if all(st.values()) else "● still missing: " + ", ".join(k for k, v in st.items() if not v))
    return st
