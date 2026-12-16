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
    port: int = 8099
    ctx: int = 32768                  # default context window
    kv_quant: str = "q8_0"            # KV cache type (f16 | q8_0 | q4_0)
    threads: int = 6                  # i5-12400: 6 P-cores, no E-cores
    batch_threads: int = 12
    vram_reserve_mb: int = 900        # left free on the GPU for desktop/compositor
    ram_reserve_gb: float = 5.0       # left free for the OS + Coral itself
    ram_bandwidth_gbs: float = 45.0   # DDR4-3200 dual channel ~= 51 GB/s peak
    gpu_bandwidth_gbs: float = 760.0  # RTX 3080 10GB
    extra_args: str = ""              # appended to llama-server, e.g. "--spec-type ngram-mod"
    vision: bool = False              # also download/load mmproj for vision models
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

    def save(self) -> None:
        CONFIG_DIR.mkdir(parents=True, exist_ok=True)
        CONFIG_FILE.write_text(json.dumps(asdict(self), indent=2))


def ensure_dirs() -> None:
    for d in (DATA_DIR, MODELS_DIR, SESSIONS_DIR, CONFIG_DIR):
        d.mkdir(parents=True, exist_ok=True)
    if not MCP_FILE.exists():
        MCP_FILE.write_text(json.dumps({"mcpServers": {}}, indent=2) + "\n")
