"""Curated model catalog.

Every repo id below was checked against the Hugging Face API (Dec 2026); quant file
sizes live in data/sizes.json (refresh with `coral catalog --refresh`).

Scores are Coral's own *estimates* (0-100) built from each model card's published
benchmarks, size and release date. They are for ranking at a glance, not a leaderboard.
"""
from __future__ import annotations

import json
from dataclasses import dataclass, field
from pathlib import Path

SIZES_FILE = Path(__file__).parent / "data" / "sizes.json"

# Tiers shown in the Models tab
TIER_L = "MoE 70-130B"
TIER_M = "MoE 15-40B"
TIER_D = "Dense 5-16B"

# Quality order for quant selection (best first)
QUANT_LADDER = [
    "UD-Q6_K_XL", "Q6_K", "UD-Q5_K_M", "Q5_K_M", "UD-Q4_K_XL", "UD-Q4_K_M", "Q4_K_M",
    "MXFP4_MOE", "UD-IQ4_XS", "IQ4_XS", "UD-Q3_K_XL", "UD-Q3_K_M", "Q3_K_M",
    "UD-IQ3_XXS", "UD-Q2_K_XL", "UD-IQ2_M", "UD-IQ2_XXS",
]


@dataclass
class Model:
    key: str
    name: str
    maker: str
    repo: str
    tier: str
    total_b: float        # total params (B)
    active_b: float       # active params per token (B); == total for dense
    ctx: int              # native context
    released: str         # YYYY-MM
    iq: int               # general intelligence (est.)
    code: int             # coding / agentic (est.)
    tags: tuple = ()
    blurb: str = ""
    sizes: dict = field(default_factory=dict)  # quant -> GB (filled from sizes.json)
    mmproj_gb: float = 0.0
    extra_b: float = 0.0  # params stored in the file but not read per token (n-gram embeddings, MTP heads)

    @property
    def moe(self) -> bool:
        return self.active_b < self.total_b * 0.6

    @property
    def params_label(self) -> str:
        t = f"{self.total_b:g}B"
        return f"{t}·A{self.active_b:g}B" if self.moe else t

    def quants(self) -> list[tuple[str, float]]:
        order = {q: i for i, q in enumerate(QUANT_LADDER)}
        qs = [(q, s) for q, s in self.sizes.items() if q in order]
        return sorted(qs, key=lambda x: order[x[0]])


def _m(*a, **k) -> Model:
    return Model(*a, **k)


L, M, D = TIER_L, TIER_M, TIER_D
CATALOG: list[Model] = [
    # ── MoE 70–130B ────────────────────────────────────────────────────────
    _m("qwen3-coder-next", "Qwen3-Coder-Next", "Qwen", "unsloth/Qwen3-Coder-Next-GGUF", L, 80, 3, 262144, "2026-02", 74, 85,
       ("code", "agent", "tools"), "80B hybrid-attention coder with only 3B active — the go-to local agentic coder; fast even with experts in RAM."),
    _m("nemotron-3.5-bolt-74b", "Nemotron 3.5 Bolt 74B", "NVIDIA", "unsloth/NVIDIA-Nemotron-3.5-Bolt-74B-A9B-GGUF", L, 74, 9, 262144, "2026-10", 77, 75,
       ("reasoning", "tools", "hybrid-mamba"), "Mamba-2/MoE hybrid, 9B active. Strong reasoning; Mamba layers keep long-context memory small."),
    _m("qwen3-next-80b-thinking", "Qwen3-Next 80B Thinking", "Qwen", "unsloth/Qwen3-Next-80B-A3B-Thinking-GGUF", L, 80, 3, 262144, "2025-11", 71, 68,
       ("reasoning",), "Deep-thinking variant of Qwen3-Next. Long chains of thought, excellent at math and analysis."),
    _m("qwen3-next-80b-instruct", "Qwen3-Next 80B Instruct", "Qwen", "unsloth/Qwen3-Next-80B-A3B-Instruct-GGUF", L, 80, 3, 262144, "2025-11", 68, 67,
       ("chat", "tools"), "Non-thinking Qwen3-Next: snappy answers, 3B active, huge knowledge base for its speed."),
    _m("laguna-s-2.1", "Laguna S 2.1", "Poolside", "unsloth/Laguna-S-2.1-GGUF", L, 118, 8, 262144, "2026-07", 76, 82,
       ("code", "agent"), "Poolside's 118B coding MoE (8B active). Built for long agentic software tasks. Tight fit at IQ2."),
    _m("mistral-small-4-119b", "Mistral Small 4 119B", "Mistral", "unsloth/Mistral-Small-4-119B-2603-GGUF", L, 119, 6.5, 1048576, "2026-03", 72, 70,
       ("chat", "tools", "vision"), "Sparse 119B with just 6.5B active and 1M context. Fluent multilingual chat with vision."),
    _m("qwen3.5-122b-a10b", "Qwen3.5 122B-A10B", "Qwen", "unsloth/Qwen3.5-122B-A10B-GGUF", L, 122, 10, 262144, "2026-02", 76, 74,
       ("reasoning", "vision", "tools"), "Big-brain Qwen3.5 MoE. Excellent all-rounder; runs at IQ2 on 10GB+32GB with mmap help."),
    _m("ornith-1.5-122b", "Ornith 1.5 122B", "Ornith AI", "unsloth/Ornith-1.5-122B-GGUF", L, 122, 10, 262144, "2026-10", 79, 83,
       ("code", "agent"), "Self-improving agentic-coding fine-tune of Qwen3.5-122B. Top quality but over budget — streams from NVMe."),
    _m("llama-4-scout", "Llama 4 Scout", "Meta", "unsloth/Llama-4-Scout-17B-16E-Instruct-GGUF", L, 108, 17, 10485760, "2025-04", 58, 52,
       ("vision", "long-context"), "109B/17B-active with a 10M-token window. Older, but a solid long-document reader."),
    _m("glm-4.5-air", "GLM-4.5 Air", "Z.ai", "unsloth/GLM-4.5-Air-GGUF", L, 110, 12, 131072, "2025-08", 66, 70,
       ("code", "agent"), "Classic agentic all-rounder. Slightly over budget at IQ2 — expect disk paging."),
    _m("gpt-oss-120b", "gpt-oss 120B", "OpenAI", "unsloth/gpt-oss-120b-GGUF", L, 117, 5.1, 131072, "2025-08", 70, 68,
       ("reasoning", "tools"), "Native MXFP4 (63 GB). Exceeds 10+32 GB, so it pages from disk: works, but slowly."),
    _m("nemotron-3-super-120b", "Nemotron 3 Super 120B", "NVIDIA", "unsloth/NVIDIA-Nemotron-3-Super-120B-A12B-GGUF", L, 120, 12, 1048576, "2026-03", 74, 72,
       ("reasoning", "tools", "hybrid-mamba"), "LatentMoE + Mamba hybrid, 1M context. Smallest quant is 53 GB — stretch pick."),
    _m("nemotron-3.5-super-vl-120b", "Nemotron 3.5 Super VL", "NVIDIA", "unsloth/NVIDIA-Nemotron-3.5-Super-VL-120B-A12B-GGUF", L, 120, 12, 1048576, "2026-10", 78, 74,
       ("vision", "reasoning", "hybrid-mamba"), "Vision-language Super. Superb, but needs ~51 GB — stretch pick."),
    # ── MoE 15–40B ─────────────────────────────────────────────────────────
    _m("qwen4-35b-a3b", "Qwen4 35B-A3B", "Qwen", "unsloth/Qwen4-35B-A3B-GGUF", M, 35, 3, 1048576, "2026-12", 82, 82,
       ("new", "code", "agent", "vision", "tools"), "Brand-new Qwen4 (Dec 3). 35B MoE + 20B n-gram embeddings that live cheaply in RAM; 1M context, MTP.",
       extra_b=22),
    _m("inkling-2-mini", "Inkling 2 Mini", "Thinking Machines", "unsloth/Inkling-2-Mini-GGUF", M, 26.4, 3.4, 1048576, "2026-11", 80, 80,
       ("new", "code", "agent", "vision", "reasoning"), "Looped MoE: middle layers run 3x (≈5.4B effective active). Frontier-class reasoning in 17 GB."),
    _m("qwen3.6-35b-a3b", "Qwen3.6 35B-A3B", "Qwen", "unsloth/Qwen3.6-35B-A3B-GGUF", M, 35, 3, 262144, "2026-04", 73, 74,
       ("code", "agent", "vision", "tools"), "The community's favourite daily driver of 2026. Fast, smart, great tool calling."),
    _m("qwen-agentworld-35b", "Qwen AgentWorld 35B", "Qwen", "unsloth/Qwen-AgentWorld-35B-A3B-GGUF", M, 35, 3, 262144, "2026-06", 73, 76,
       ("agent", "tools", "code"), "Qwen3.6 post-trained on simulated environments for long-horizon tool use."),
    _m("ornith-1.0-35b", "Ornith 1.0 35B", "Ornith AI", "unsloth/Ornith-1.0-35B-GGUF", M, 35, 3, 262144, "2026-07", 72, 78,
       ("code", "agent"), "Agentic-coding specialist on a Qwen3.5 MoE base. Great inside Coral's code mode."),
    _m("flint-v1.1", "Flint 1.1", "Recursive", "unsloth/flint-v1.1-GGUF", M, 39.8, 2.5, 262144, "2026-12", 70, 77,
       ("new", "code", "agent"), "Fresh (Dec 2) coding-agent MoE with only 2.5B active — very fast decode."),
    _m("nemotron-3.5-lightning-30b", "Nemotron 3.5 Lightning", "NVIDIA", "unsloth/NVIDIA-Nemotron-3.5-Lightning-30B-A3B-GGUF", M, 30, 3, 1048576, "2026-08", 72, 70,
       ("reasoning", "tools", "hybrid-mamba"), "Mamba hybrid with 1M context; tiny KV cache, so huge contexts fit on 10 GB."),
    _m("gemma-4-26b-a4b-qat", "Gemma 4 26B-A4B QAT", "Google", "unsloth/gemma-4-26B-A4B-it-qat-GGUF", M, 25.2, 3.8, 262144, "2026-06", 70, 66,
       ("chat", "vision", "qat"), "Quantization-aware-trained Gemma 4 MoE: Q4 with near-BF16 quality in 14 GB."),
    _m("gemma-4-26b-a4b", "Gemma 4 26B-A4B", "Google", "unsloth/gemma-4-26B-A4B-it-GGUF", M, 25.2, 3.8, 262144, "2026-04", 70, 66,
       ("chat", "vision", "multilingual"), "Google's MoE Gemma. Beautiful writing, strong multilingual, image input."),
    _m("glm-4.7-flash", "GLM-4.7 Flash", "Z.ai", "unsloth/GLM-4.7-Flash-GGUF", M, 30, 3, 202752, "2026-01", 67, 71,
       ("code", "agent"), "30B-A3B GLM tuned for coding agents; excellent at front-end work."),
    _m("north-mini-code", "North Mini Code 1.0", "Cohere", "unsloth/North-Mini-Code-1.0-GGUF", M, 30.5, 3, 500000, "2026-06", 66, 74,
       ("code",), "Cohere's sparse coder: 500K context, steady instruction following."),
    _m("lfm2.5-24b-a2b", "LFM2.5 24B-A2B", "Liquid AI", "unsloth/LFM2.5-24B-A2B-GGUF", M, 24, 2, 131072, "2026-10", 64, 62,
       ("agent", "fast"), "Liquid's hybrid conv/attention MoE: 2B active, blazing on CPU+GPU."),
    _m("nemotron-3-nano-omni-30b", "Nemotron 3 Nano Omni", "NVIDIA", "unsloth/NVIDIA-Nemotron-3-Nano-Omni-30B-A3B-Reasoning-GGUF", M, 31, 3, 1048576, "2026-04", 64, 60,
       ("vision", "reasoning", "hybrid-mamba"), "Multimodal reasoning Nano (text + image)."),
    _m("nemotron-3-nano-30b", "Nemotron 3 Nano 30B", "NVIDIA", "unsloth/Nemotron-3-Nano-30B-A3B-GGUF", M, 31, 3, 1048576, "2025-12", 62, 60,
       ("reasoning", "hybrid-mamba"), "Original Nemotron 3 Nano; fast, long-context, reliable tool use."),
    _m("qwen3-coder-30b-a3b", "Qwen3-Coder 30B-A3B", "Qwen", "unsloth/Qwen3-Coder-30B-A3B-Instruct-GGUF", M, 30.5, 3.3, 262144, "2025-07", 58, 66,
       ("code",), "2025's local coding classic. Superseded, but battle-tested."),
    _m("qwen3-30b-a3b-thinking", "Qwen3 30B-A3B Thinking", "Qwen", "unsloth/Qwen3-30B-A3B-Thinking-2507-GGUF", M, 30.5, 3.3, 262144, "2025-07", 62, 58,
       ("reasoning",), "Thinking-only Qwen3 refresh (2507)."),
    _m("gpt-oss-20b", "gpt-oss 20B", "OpenAI", "unsloth/gpt-oss-20b-GGUF", M, 21, 3.6, 131072, "2025-08", 60, 58,
       ("reasoning", "tools"), "OpenAI's open MoE in native MXFP4 (12 GB). Adjustable reasoning effort."),
    # ── Dense 5–16B ────────────────────────────────────────────────────────
    _m("ornith-1.0-9b", "Ornith 1.0 9B", "Ornith AI", "unsloth/Ornith-1.0-9B-GGUF", D, 9, 9, 262144, "2026-07", 61, 65,
       ("code", "agent"), "Best small agentic coder. Fully on GPU at Q6 — fastest smart option."),
    _m("qwen3.5-9b", "Qwen3.5 9B", "Qwen", "unsloth/Qwen3.5-9B-GGUF", D, 9, 9, 262144, "2026-02", 60, 57,
       ("chat", "vision", "tools"), "The most-downloaded small model of 2026. Excellent everyday assistant."),
    _m("gemma-4-12b-qat", "Gemma 4 12B QAT", "Google", "unsloth/gemma-4-12B-it-qat-GGUF", D, 12, 12, 262144, "2026-06", 63, 56,
       ("chat", "vision", "qat"), "QAT Gemma 4 12B: Q4 quality ≈ BF16, all on GPU."),
    _m("gemma-4-12b", "Gemma 4 12B", "Google", "unsloth/gemma-4-12b-it-GGUF", D, 12, 12, 262144, "2026-05", 62, 55,
       ("chat", "vision", "multilingual"), "Dense Gemma 4: great writer, 140 languages, image input."),
    _m("ministral-3-14b-reasoning", "Ministral 3 14B Reasoning", "Mistral", "unsloth/Ministral-3-14B-Reasoning-2512-GGUF", D, 13.5, 13.5, 262144, "2025-12", 57, 54,
       ("reasoning", "vision"), "Mistral's 14B thinker. Q4 sits fully in VRAM."),
    _m("apriel-1.5-15b", "Apriel 1.5 15B Thinker", "ServiceNow", "unsloth/Apriel-1.5-15b-Thinker-GGUF", D, 14.4, 14.4, 262144, "2025-10", 55, 50,
       ("reasoning", "vision"), "Multimodal reasoner punching above its size."),
    _m("qwen3-14b", "Qwen3 14B", "Qwen", "unsloth/Qwen3-14B-GGUF", D, 14.8, 14.8, 40960, "2025-04", 52, 50,
       ("chat", "reasoning"), "Hybrid-thinking 2025 dense model; reliable baseline."),
    _m("nemotron-3.5-bolt-e4b", "Nemotron 3.5 Bolt E4B", "NVIDIA", "unsloth/NVIDIA-Nemotron-3.5-Bolt-E4B-GGUF", D, 7.5, 4, 131072, "2026-10", 54, 50,
       ("fast", "tools"), "NVIDIA's Gemma-4-based small model (4B effective). Very fast."),
    _m("gemma-4-e4b", "Gemma 4 E4B", "Google", "unsloth/gemma-4-E4B-it-GGUF", D, 7.5, 4.5, 131072, "2026-04", 50, 44,
       ("fast", "vision", "audio"), "Per-layer-embedding Gemma: 8B weights, 4.5B effective. Lightning fast."),
    _m("glm-4.6v-flash", "GLM-4.6V Flash", "Z.ai", "unsloth/GLM-4.6V-Flash-GGUF", D, 9.4, 9.4, 131072, "2025-12", 51, 48,
       ("vision", "tools"), "9B vision model with native tool calling."),
    _m("falcon-h1r-7b", "Falcon-H1R 7B", "TII", "unsloth/Falcon-H1R-7B-GGUF", D, 7.6, 7.6, 262144, "2026-01", 51, 47,
       ("reasoning", "hybrid-mamba"), "Mamba-hybrid reasoning model; strong math for 7B."),
    _m("ministral-3-8b", "Ministral 3 8B", "Mistral", "unsloth/Ministral-3-8B-Instruct-2512-GGUF", D, 8.5, 8.5, 262144, "2025-12", 48, 45,
       ("chat", "vision"), "Compact, friendly Mistral with vision."),
    _m("qwen3-vl-8b", "Qwen3-VL 8B", "Qwen", "unsloth/Qwen3-VL-8B-Instruct-GGUF", D, 8.2, 8.2, 262144, "2025-10", 48, 44,
       ("vision",), "Best-in-class small vision-language model of late 2025."),
    _m("granite-4.1-8b", "Granite 4.1 8B", "IBM", "unsloth/granite-4.1-8b-GGUF", D, 8.8, 8.8, 131072, "2026-04", 46, 45,
       ("tools", "enterprise"), "IBM's dependable instruct model; clean tool calling, Apache-2.0."),
    _m("olmo-3-7b-think", "Olmo 3 7B Think", "Ai2", "unsloth/Olmo-3-7B-Think-GGUF", D, 7.3, 7.3, 65536, "2025-11", 44, 40,
       ("reasoning", "open-data"), "Fully open (data + code) reasoning model."),
    _m("lfm2.5-8b-a1b", "LFM2.5 8B-A1B", "Liquid AI", "unsloth/LFM2.5-8B-A1B-GGUF", D, 8.3, 1.5, 128000, "2026-05", 45, 40,
       ("fast", "tiny-moe"), "Tiny MoE (1.5B active): 150+ tok/s. Great for quick edits and summaries."),
]

BY_KEY = {m.key: m for m in CATALOG}


def load_sizes() -> None:
    try:
        data = json.loads(SIZES_FILE.read_text())
    except Exception:
        return
    for m in CATALOG:
        d = dict(data.get(m.repo, {}))
        m.mmproj_gb = d.pop("mmproj", 0.0)
        # drop sidecar files (MTP drafts, partial uploads) that aren't the real weights
        m.sizes = {k: v for k, v in d.items() if v >= m.total_b * 0.2}


load_sizes()
