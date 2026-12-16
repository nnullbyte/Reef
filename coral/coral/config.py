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
    vision: bool = False              # also download/load mmproj for vision models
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
    permission_mode: str = "ask"      # ask | edits | yolo
    temperature: float = 0.6
    max_tool_rounds: int = 40
    last_model: str = ""
    last_quant: dict = field(default_factory=dict)

    @classmethod
    def load(cls) -> "Settings":
        try:
            raw = json.loads(CONFIG_FILE.read_text())
            known = {k: v for k, v in raw.items() if k in cls.__dataclass_fields__}
            return cls(**known)
        except Exception:
            return cls()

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


def ensure_dirs() -> None:
    for d in (DATA_DIR, MODELS_DIR, SESSIONS_DIR, CONFIG_DIR):
        d.mkdir(parents=True, exist_ok=True)
    if not MCP_FILE.exists():
        MCP_FILE.write_text(json.dumps({"mcpServers": {}}, indent=2) + "\n")
