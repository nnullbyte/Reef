"""Voice for every Coral client: speech to text and text to speech, local or through a provider.

Local listening is whisper.cpp (`whisper-cli`), local speech is piper (`piper-tts`). A
provider with OpenAI's audio API (Groq, OpenAI…) can do either instead (Settings.listen /
Settings.speech name it). Coral sets both up in its own folder (essentials.py: ~/.local/share/coral/bin
and voice). Models live in Settings.voice_dir, or the first of
~/.local/share/coral/voice and Reef's ~/.local/share/reef/voice that exists:
  ggml-*.bin                              whisper models (a ggml-tiny* one only if it's alone)
  <lang>_<REGION>-<name>-<quality>.onnx   piper voices (with their .onnx.json), one per language
"""
from __future__ import annotations

import asyncio
import json
import os
import shutil
import tempfile
import wave
from pathlib import Path

import httpx

from . import providers
from .config import DATA_DIR, HOME, Settings

CODES = {"english": "en", "spanish": "es", "portuguese": "pt", "french": "fr", "german": "de", "italian": "it",
         "catalan": "ca", "dutch": "nl", "russian": "ru", "japanese": "ja", "chinese": "zh", "korean": "ko", "arabic": "ar"}


class VoiceError(Exception):
    pass


def code(lang: str) -> str:
    lang = (lang or "").lower()
    return CODES.get(lang, lang if len(lang) == 2 else "")


def voice_dir(s: Settings) -> Path:
    if s.voice_dir:
        return Path(os.path.expanduser(s.voice_dir))
    data = Path(os.environ.get("XDG_DATA_HOME", HOME / ".local/share"))
    for d in (DATA_DIR / "voice", data / "reef/voice"):
        if d.is_dir():
            return d
    return DATA_DIR / "voice"


def run_dir() -> Path:
    """Where spoken replies are written: the user's runtime folder, never shared."""
    d = Path(os.environ.get("XDG_RUNTIME_DIR") or tempfile.gettempdir()) / "coral"
    d.mkdir(mode=0o700, parents=True, exist_ok=True)
    return d


# Coral's own builds (essentials.py) come first, then the system's.
BIN = DATA_DIR / "bin"


def _which(name: str) -> str | None:
    return shutil.which(name, path=f"{BIN}:{os.environ.get('PATH', '')}")


def _stt_bin() -> str:
    return _which("whisper-cli") or _which("whisper-cpp") or ""


def _tts_bin() -> str:
    # Arch's AUR package calls it piper-tts (extra/piper is a mouse app).
    return _which("piper-tts") or (_which("piper") if _piper_is_tts(_which("piper")) else "") or ""


def _piper_is_tts(path: str | None) -> bool:
    if not path:
        return False
    try:
        import subprocess
        out = subprocess.run([path, "--help"], capture_output=True, text=True, timeout=5)
        return "--model" in (out.stdout + out.stderr)
    except Exception:
        return False


def whisper_model(s: Settings) -> str:
    models = sorted(voice_dir(s).glob("ggml-*.bin"))
    big = [m for m in models if "ggml-tiny" not in m.name]
    return str((big or models or [""])[0]) if models else ""


def voices(s: Settings) -> dict[str, str]:
    out: dict[str, str] = {}
    for f in sorted(voice_dir(s).glob("*.onnx")):
        if Path(str(f) + ".json").is_file():
            lang = f.name.replace("-", "_").split("_")[0]
            out.setdefault(lang, str(f))
    return out


def _provider(s: Settings, name: str) -> providers.Provider | None:
    if not name or name == "local":
        return None
    for p in providers.all_providers(s)[1:]:
        if p.name == name:
            return p
    raise VoiceError(f"no provider called {name!r} (Settings.providers)")


def info(s: Settings) -> dict:
    stt, tts = _stt_bin(), _tts_bin()
    return {"listen": s.listen or "local", "speech": s.speech or "local", "dir": str(voice_dir(s)),
            "whisper": stt, "whisper_model": whisper_model(s), "piper": tts, "voices": voices(s),
            "can_listen": bool(s.listen and s.listen != "local") or bool(stt and whisper_model(s)),
            "can_speak": bool(s.speech and s.speech != "local") or bool(tts and voices(s))}


def _seconds(path: str) -> float:
    try:
        with wave.open(path) as w:
            return w.getnframes() / float(w.getframerate() or 16000)
    except Exception:
        return 30.0


async def transcribe(s: Settings, path: str, language: str = "auto") -> dict:
    """{text, language} for a recording (any format whisper or the provider reads)."""
    if not Path(path).is_file():
        raise VoiceError(f"no file at {path}")
    language = language or "auto"
    p = _provider(s, s.listen)
    if p:
        data = {"model": s.listen_model, "response_format": "verbose_json"}
        if language != "auto":
            data["language"] = language
        async with httpx.AsyncClient(timeout=90) as c:
            with open(path, "rb") as f:
                r = await c.post(f"{p.base_url}/audio/transcriptions", headers=p.headers(), data=data,
                                 files={"file": (Path(path).name, f)})
        try:
            j = r.json()
        except ValueError:
            raise VoiceError(f"{p.name} answered {r.status_code}")
        if r.status_code != 200:
            raise VoiceError((j.get("error") or {}).get("message") or f"{p.name} answered {r.status_code}")
        return {"text": (j.get("text") or "").strip(), "language": code(j.get("language", ""))}

    binary, model = _stt_bin(), whisper_model(s)
    if not binary or not model:
        raise VoiceError("local listening needs whisper-cli (whisper.cpp) and a ggml-*.bin model in " + str(voice_dir(s)))
    # whisper encodes a 30 s window by default; one as long as the clip (50 frames a second,
    # with a margin) is much faster on a CPU.
    ctx = max(128, min(1500, int(_seconds(path) * 50) + 64))
    with tempfile.TemporaryDirectory(dir=run_dir()) as tmp:
        base = Path(tmp) / "out"
        args = [binary, "-m", model, "-f", path, "-l", language, "-t", str(os.cpu_count() or 4), "-ac", str(ctx),
                "-nf", "-oj", "-of", str(base)]
        proc = await asyncio.create_subprocess_exec(*args, stdout=asyncio.subprocess.DEVNULL, stderr=asyncio.subprocess.PIPE)
        _, err = await proc.communicate()
        if proc.returncode != 0 and b"failed to" in err:
            # The GPU is full (a language model fills it): the CPU, which is quick enough for a clip.
            proc = await asyncio.create_subprocess_exec(*args, "-ng", stdout=asyncio.subprocess.DEVNULL,
                                                        stderr=asyncio.subprocess.PIPE)
            _, err = await proc.communicate()
        try:
            j = json.loads(Path(str(base) + ".json").read_text())
        except (OSError, ValueError):
            raise VoiceError("whisper didn't write anything: " + err.decode(errors="replace").strip()[-300:])
    text = " ".join(t.get("text", "") for t in j.get("transcription", [])).strip()
    return {"text": text, "language": code((j.get("result") or {}).get("language", ""))}


async def speak(s: Settings, text: str, language: str = "", out: str = "") -> str:
    """Render `text` to a WAV file and return its path (`out` must be in the runtime folder)."""
    text = (text or "").strip()
    if not text:
        raise VoiceError("nothing to say")
    rd = run_dir()
    dest = Path(out).resolve() if out else rd / f"speech-{os.getpid()}-{abs(hash(text)) % 10**8}.wav"
    runtime = Path(os.environ.get("XDG_RUNTIME_DIR") or rd)
    if runtime.resolve() not in dest.parents:
        raise VoiceError("out must be inside the runtime folder ($XDG_RUNTIME_DIR)")
    p = _provider(s, s.speech)
    if p and (not language or not s.speech_languages or language in s.speech_languages):
        body = {"model": s.speech_model, "voice": s.speech_voice, "input": text, "response_format": "wav"}
        async with httpx.AsyncClient(timeout=90) as c:
            r = await c.post(f"{p.base_url}/audio/speech", headers=p.headers(), json=body)
        if r.status_code == 200:
            dest.write_bytes(r.content)
            return str(dest)
        if not _tts_bin():
            try:
                msg = (r.json().get("error") or {}).get("message", "")
            except ValueError:
                msg = ""
            raise VoiceError(msg or f"{p.name} answered {r.status_code}")
        # The provider failed: the local voice, when there is one.

    binary, vs = _tts_bin(), voices(s)
    voice = vs.get(language) or vs.get(s.voice_language) or next(iter(vs.values()), "")
    if not binary or not voice:
        raise VoiceError("local speech needs piper and a voice (*.onnx with its .onnx.json) in " + str(voice_dir(s)))
    proc = await asyncio.create_subprocess_exec(binary, "-m", voice, "-f", str(dest), stdin=asyncio.subprocess.PIPE,
                                                stdout=asyncio.subprocess.DEVNULL, stderr=asyncio.subprocess.PIPE)
    _, err = await proc.communicate((text + "\n").encode())
    if proc.returncode != 0 or not dest.is_file():
        raise VoiceError("piper failed: " + err.decode(errors="replace").strip()[-300:])
    return str(dest)
