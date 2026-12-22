"""Engines Coral can talk to: the local llama.cpp, and any OpenAI-compatible API.

"The engine" (who answers) is kept apart from "the model" (what answers). Every provider
speaks the same OpenAI chat-completions API (Anthropic, Groq, OpenRouter and Ollama all offer
one), so one code path serves them all. A model is named `provider/model` ("groq/llama-3.3-
70b-versatile"); a bare name is a local catalog model ("qwen3-coder-30b").

Providers come from Settings.providers:
    {"name": "groq", "preset": "groq", "key_env": "GROQ_API_KEY"}
    {"name": "lab", "base_url": "http://10.0.0.5:8080/v1", "key": "…", "ctx": 32768}

Which model does which kind of work is Settings.task_models: {"search": "groq/openai/gpt-oss-20b"}.
"""
from __future__ import annotations

import os
from dataclasses import dataclass, field

import httpx

from .config import Settings

PRESETS = {
    "openai": ("https://api.openai.com/v1", "OPENAI_API_KEY"),
    "anthropic": ("https://api.anthropic.com/v1", "ANTHROPIC_API_KEY"),
    "groq": ("https://api.groq.com/openai/v1", "GROQ_API_KEY"),
    "openrouter": ("https://openrouter.ai/api/v1", "OPENROUTER_API_KEY"),
    "ollama": ("http://127.0.0.1:11434/v1", ""),
}
LOCAL = "local"


@dataclass
class Provider:
    name: str
    base_url: str                 # …/v1
    key: str = ""
    local: bool = False           # the llama-server Coral runs (llama.cpp's extra fields allowed)
    models: list[str] = field(default_factory=list)   # pinned list; empty = ask the API
    ctx: int = 0                  # how much context it gives (0: Settings.cloud_ctx)

    def headers(self) -> dict:
        return {"Authorization": f"Bearer {self.key}"} if self.key else {}

    async def list_models(self) -> list[str]:
        if self.models:
            return list(self.models)
        try:
            async with httpx.AsyncClient(timeout=8) as c:
                r = await c.get(f"{self.base_url}/models", headers=self.headers())
                r.raise_for_status()
                return sorted(m["id"] for m in r.json().get("data", []))
        except (httpx.HTTPError, ValueError, KeyError):
            return []

    def public(self) -> dict:
        """What may be shown to clients: never the key."""
        return {"name": self.name, "base_url": self.base_url, "local": self.local, "has_key": bool(self.key), "ctx": self.ctx}


def from_entry(e: dict) -> Provider | None:
    name = str(e.get("name") or e.get("preset") or "").strip()
    if not name or name == LOCAL or "/" in name:
        return None
    base, env = PRESETS.get(e.get("preset", name), ("", ""))
    base = str(e.get("base_url") or base).rstrip("/")
    if not base:
        return None
    env_name = e.get("key_env") or env
    key = e.get("key") or (os.environ.get(env_name, "") if env_name else "")
    ctx = e.get("ctx")
    return Provider(name, base, key, models=list(e.get("models") or []), ctx=ctx if isinstance(ctx, int) and ctx > 0 else 0)


def all_providers(s: Settings) -> list[Provider]:
    out = [Provider(LOCAL, f"http://127.0.0.1:{s.port}/v1", local=True)]
    names = {LOCAL}
    for e in s.providers:
        p = from_entry(e) if isinstance(e, dict) else None
        if p and p.name not in names:
            out.append(p)
            names.add(p.name)
    return out


def resolve(s: Settings, model: str) -> tuple[Provider, str]:
    """'groq/llama-3.3' → (groq, 'llama-3.3'); anything else is a local model."""
    providers = all_providers(s)
    head, _, rest = model.partition("/")
    if rest:
        for p in providers:
            if p.name == head:
                return p, rest
    return providers[0], model
