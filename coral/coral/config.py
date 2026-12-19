"""Paths and user settings for Coral (XDG locations, one JSON file)."""
from __future__ import annotations

import json
import os
from dataclasses import asdict, dataclass, field
from pathlib import Path

HOME = Path.home()
DATA_DIR = Path(os.environ.get("CORAL_HOME", Path(os.environ.get("XDG_DATA_HOME", HOME / ".local/share")) / "coral"))
CONFIG_DIR = Path(os.environ.get("XDG_CONFIG_HOME", HOME / ".config")) / "coral"
MODELS_DIR = DATA_DIR / "models"
SESSIONS_DIR = DATA_DIR / "sessions"
LLAMA_DIR = DATA_DIR / "llama.cpp"
CONFIG_FILE = CONFIG_DIR / "config.json"
MCP_FILE = CONFIG_DIR / "mcp.json"


@dataclass
class Settings:
    # --- engine -----------------------------------------------------------
    llama_server: str = ""            # explicit path; empty = auto-detect
    port: int = 8099                  # llama-server (behind the daemon)
    daemon_port: int = 8098           # `coral serve`: what Reef and other clients talk to
    backend: str = ""                 # cuda | vulkan | cpu; empty = what hardware.backend() finds
    ctx: int = 32768                  # default context window
    kv_quant: str = "q8_0"            # KV cache type (f16 | q8_0 | q4_0)
    threads: int = 0                  # 0 = the CPU's physical cores
    batch_threads: int = 0            # 0 = every logical core
    vram_reserve_mb: int = 900        # left free on the GPU for desktop/compositor
    ram_reserve_gb: float = 5.0       # left free for the OS + Coral itself
    ram_bandwidth_gbs: float = 0.0    # 0 = a cautious guess (hardware.ram_bandwidth_gbs); ~60 for DDR5
    gpu_bandwidth_gbs: float = 0.0    # 0 = measured (NVML) or guessed
    extra_args: str = ""              # appended to llama-server, e.g. "--spec-type ngram-mod"
    vision: bool = False              # (older name for mmproj; either one on means on)
    auto_setup: bool = True           # the daemon sets up what's missing at start (essentials.py: whisper.cpp,
                                      # piper and their models, in Coral's folder)
    mmproj: bool = True               # a vision model's mmproj (image input) is downloaded with it, fetched
                                      # for ones already downloaded, and loaded when it's there
    # --- providers ----------------------------------------------------------
    # Engines other than the local llama.cpp, all OpenAI-compatible (providers.py):
    # [{"name": "groq", "preset": "groq", "key_env": "GROQ_API_KEY"},
    #  {"name": "lab", "base_url": "http://10.0.0.5:8080/v1", "key": ""}]
    providers: list = field(default_factory=list)
    # --- voice (voice.py) ----------------------------------------------------
    voice_dir: str = ""               # whisper models and piper voices; "" = coral/voice or reef/voice
    listen: str = "local"             # local (whisper.cpp) or a provider's name
    listen_model: str = "whisper-large-v3-turbo"
    speech: str = "local"             # local (piper) or a provider's name
    speech_model: str = "playai-tts"
    speech_voice: str = "Fritz-PlayAI"
    speech_languages: list = field(default_factory=lambda: ["en"])   # what the provider's voice speaks
    voice_language: str = "en"        # the local voice for a language with none of its own
    # --- agent ------------------------------------------------------------
    permission_mode: str = "ask"      # ask | edits | yolo | all (yolo plus the computer and image workflows)
    temperature: float = 0.6
    max_tool_rounds: int = 40
    last_model: str = ""
    # --- images (images.py: ComfyUI) -------------------------------------------
    image_dir: str = ""               # where pictures are saved; "" = ~/Pictures/Coral
    image_workflow: str = "reef-z-image-turbo"   # the workflow used unless one is named
    image_idle_min: int = 15          # ComfyUI stops after this long without work (0: never)
    image_free_gpu: bool = True       # unload the language model first when both don't fit the GPU
    comfy_port: int = 8188            # ComfyUI, on 127.0.0.1 only
    # --- per model (the Coral app's model settings) --------------------------
    # {"qwen3-coder-30b": {"ctx": 65536, "kv_quant": "q8_0", "think": false, "temperature": 0.6,
    #   "max_tokens": 8192, "extra_args": "…"}, "groq/openai/gpt-oss-120b": {"effort": "high"}}
    # Anything left out follows the settings above (or the service). See model_settings().
    model_settings: dict = field(default_factory=dict)
    last_quant: dict = field(default_factory=dict)

    @classmethod
    def load(cls) -> "Settings":
        try:
            raw = json.loads(CONFIG_FILE.read_text())
            known = {k: v for k, v in raw.items() if k in cls.__dataclass_fields__}
            return cls(**known)
        except Exception:
            return cls()

    def sees(self) -> bool:
        """Whether models get their mmproj, so they can look at images."""
        return self.vision or self.mmproj

    # The engine numbers with "auto" resolved for this machine.
    def gen_threads(self) -> int:
        from .hardware import physical_cores
        return self.threads or physical_cores()

    def all_threads(self) -> int:
        return self.batch_threads or os.cpu_count() or 4

    def gpu_bw(self) -> float:
        from .hardware import gpu_bandwidth_gbs
        return self.gpu_bandwidth_gbs or gpu_bandwidth_gbs()

    def ram_bw(self) -> float:
        from .hardware import ram_bandwidth_gbs
        return self.ram_bandwidth_gbs or ram_bandwidth_gbs()

    def engine(self) -> str:
        from .hardware import backend
        return self.backend or backend()

    def save(self) -> None:
        CONFIG_DIR.mkdir(parents=True, exist_ok=True)
        CONFIG_FILE.write_text(json.dumps(asdict(self), indent=2))


# What a model's settings may hold, and the values each takes.
KV_QUANTS = ("f16", "q8_0", "q4_0")
EFFORTS = ("low", "medium", "high")


def clean_model_settings(raw: dict) -> dict:
    """Only the known keys, with sane values (a bad one is dropped, not guessed)."""
    out: dict = {}
    if not isinstance(raw, dict):
        return out
    if isinstance(raw.get("ctx"), int) and 1024 <= raw["ctx"] <= 1 << 21:
        out["ctx"] = raw["ctx"]
    if raw.get("kv_quant") in KV_QUANTS:
        out["kv_quant"] = raw["kv_quant"]
    if isinstance(raw.get("think"), bool):
        out["think"] = raw["think"]
    if raw.get("effort") in EFFORTS:
        out["effort"] = raw["effort"]
    t = raw.get("temperature")
    if isinstance(t, (int, float)) and not isinstance(t, bool) and 0 <= t <= 2:
        out["temperature"] = round(float(t), 2)
    if isinstance(raw.get("max_tokens"), int) and 0 < raw["max_tokens"] <= 1 << 20:
        out["max_tokens"] = raw["max_tokens"]
    if isinstance(raw.get("extra_args"), str) and raw["extra_args"].strip():
        out["extra_args"] = raw["extra_args"].strip()[:500]
    return out


def model_settings(s: "Settings", model: str) -> dict:
    return clean_model_settings(s.model_settings.get(model) or {})


def ensure_dirs() -> None:
    for d in (DATA_DIR, MODELS_DIR, SESSIONS_DIR, CONFIG_DIR):
        d.mkdir(parents=True, exist_ok=True)
    if not MCP_FILE.exists():
        MCP_FILE.write_text(json.dumps({"mcpServers": {}}, indent=2) + "\n")
