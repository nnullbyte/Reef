"""Memory-fit and speed planner.

Decode speed on consumer hardware is memory-bandwidth bound: every generated token
reads the *active* weights once. Coral puts attention/shared weights + as many experts
as fit on the GPU and leaves the rest of the experts in system RAM (llama.cpp
--n-cpu-moe / --fit), then estimates tok/s from the two bandwidths.
"""
from __future__ import annotations

from dataclasses import dataclass

from .catalog import QUANT_LADDER, Model
from .config import Settings

# relative quality retained by each quant (≈ from published KLD/PPL comparisons)
QUANT_QUALITY = {
    "UD-Q6_K_XL": 0.995, "Q6_K": 0.993, "UD-Q5_K_M": 0.985, "Q5_K_M": 0.983,
    "UD-Q4_K_XL": 0.97, "UD-Q4_K_M": 0.965, "Q4_K_M": 0.96, "MXFP4_MOE": 0.96,
    "UD-IQ4_XS": 0.95, "IQ4_XS": 0.945, "UD-Q3_K_XL": 0.92, "UD-Q3_K_M": 0.91,
    "Q3_K_M": 0.90, "UD-IQ3_XXS": 0.89, "UD-Q2_K_XL": 0.85, "UD-IQ2_M": 0.82,
    "UD-IQ2_XXS": 0.78,
}
Q4_INDEX = QUANT_LADDER.index("UD-Q4_K_XL")

# families with linear-attention / Mamba layers keep a much smaller KV cache
_HYBRID_PREFIX = ("qwen3-next", "qwen3-coder-next", "qwen3.5", "qwen3.6", "qwen4", "qwen-agentworld",
                  "ornith", "nemotron", "falcon-h1r", "lfm", "inkling", "granite")

FIT_ORDER = {"GPU": 0, "Hybrid": 1, "Tight": 2, "Disk": 3}


@dataclass
class Plan:
    quant: str
    size_gb: float
    kv_gb: float
    gpu_gb: float      # weights placed in VRAM
    cpu_gb: float      # weights placed in RAM
    fit: str           # GPU | Hybrid | Tight | Disk
    tps: float         # estimated decode tok/s
    pp_tps: float      # estimated prompt-processing tok/s
    quality: float     # 0..1 retained vs BF16
    ctx: int = 0       # context this plan was computed for

    @property
    def gpu_pct(self) -> int:
        return int(100 * self.gpu_gb / max(self.size_gb, 0.01))


def kv_gb(m: Model, ctx: int, kv_quant: str = "q8_0") -> float:
    kb = 64.0 if not m.moe else 48.0
    if m.key.startswith(_HYBRID_PREFIX):
        kb /= 4
    kb *= {"f16": 2.0, "q8_0": 1.0, "q4_0": 0.56}.get(kv_quant, 1.0)
    return ctx * kb / 2**20


def budgets(s: Settings, vram_total_mb: float, ram_total_gb: float) -> tuple[float, float]:
    vram = max(0.0, (vram_total_mb - s.vram_reserve_mb) / 1024)
    ram = max(0.0, ram_total_gb - s.ram_reserve_gb)
    return vram, ram


def plan(m: Model, quant: str, s: Settings, vram_gb: float, ram_gb: float, ctx: int | None = None) -> Plan:
    ctx = ctx or min(s.ctx, m.ctx)
    size = m.sizes[quant]
    if s.vision and m.mmproj_gb:
        size_extra_vram = min(m.mmproj_gb, 1.2)
    else:
        size_extra_vram = 0.0
    kv = kv_gb(m, ctx, s.kv_quant)
    compute = 0.5 + ctx / 131072 * 0.4
    gpu_room = max(0.0, vram_gb - kv - compute - size_extra_vram)
    gpu_w = min(size, gpu_room)
    cpu_w = size - gpu_w

    if cpu_w <= 0.01:
        fit = "GPU"
    elif cpu_w <= ram_gb:
        fit = "Hybrid"
    elif cpu_w <= ram_gb * 1.18:
        fit = "Tight"
    else:
        fit = "Disk"

    # bytes read per token
    gb_per_b = size / (m.total_b + m.extra_b)   # n-gram/MTP tables are stored but not read per token
    active = m.active_b * (1.6 if m.key.startswith("inkling") else 1.0)
    active_gb = active * gb_per_b
    if m.moe:
        # attention + shared expert (~25% of active) always on GPU; experts split by placement
        dense_part = active_gb * 0.25
        expert_part = active_gb - dense_part
        expert_total = max(size - dense_part * 3, 0.01)
        cpu_frac = min(1.0, cpu_w / expert_total)
        cpu_b = expert_part * cpu_frac
    else:
        cpu_b = active_gb * (cpu_w / size)
    gpu_b = active_gb - cpu_b
    # 2.5 ms fixed per-token overhead (kernel launches, sampling, CPU↔GPU sync)
    t = 0.0025 + gpu_b / (s.gpu_bandwidth_gbs * 0.62) + cpu_b / (s.ram_bandwidth_gbs * 0.6)
    if fit == "Tight":
        overflow = cpu_w - ram_gb
        t += (cpu_b * overflow / max(cpu_w, 0.01)) / 2.5   # paged from NVMe
    elif fit == "Disk":
        overflow = cpu_w - ram_gb
        t += (cpu_b * overflow / max(cpu_w, 0.01)) / 1.5
    tps = 1 / max(t, 1e-3)

    # prompt processing: GPU-bound for on-GPU weights; CPU experts get streamed through
    pp = 3500 / max(active, 0.5) * (1.0 if fit == "GPU" else 0.45)
    if fit in ("Tight", "Disk"):
        pp *= 0.3
    return Plan(quant, size, kv, gpu_w, cpu_w, fit, round(tps, 1), round(pp), QUANT_QUALITY.get(quant, 0.9), ctx)


def best(m: Model, s: Settings, vram_gb: float, ram_gb: float) -> Plan | None:
    """Pick the default quant for this machine.

    Rule: best quality that fits fully on the GPU (if ≥ Q4); otherwise the best quality
    ≤ UD-Q4_K_XL that fits VRAM+RAM; otherwise the smallest quant (Tight/Disk).
    """
    qs = m.quants()
    if not qs:
        return None
    plans = [plan(m, q, s, vram_gb, ram_gb) for q, _ in qs]
    floor = "IQ4_XS" if m.moe else "UD-Q3_K_XL"   # dense models are far faster fully on GPU
    gpu = [p for p in plans if p.fit == "GPU" and QUANT_LADDER.index(p.quant) <= QUANT_LADDER.index(floor)]
    if gpu:
        return gpu[0]
    if not m.moe and min(s.ctx, m.ctx) > 16384:
        # dense: halving the context to stay fully on GPU beats spilling layers to RAM
        small = [plan(m, q, s, vram_gb, ram_gb, 16384) for q, _ in qs]
        gpu = [p for p in small if p.fit == "GPU" and QUANT_LADDER.index(p.quant) <= QUANT_LADDER.index(floor)]
        if gpu:
            return gpu[0]
    hyb = [p for p in plans if p.fit == "Hybrid" and QUANT_LADDER.index(p.quant) >= Q4_INDEX]
    if hyb:
        return hyb[0]
    hyb = [p for p in plans if p.fit == "Hybrid"]
    if hyb:
        return hyb[0]
    return min(plans, key=lambda p: p.size_gb)


def effective_iq(m: Model, p: Plan | None) -> int:
    q = p.quality if p else 0.97
    return round(m.iq * (1 - (1 - q) * 1.6))
