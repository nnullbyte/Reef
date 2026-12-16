"""Live hardware telemetry and what the machine can run on.

The GPU is read through NVML for NVIDIA, and through the kernel's DRM files in sysfs for AMD
and Intel (amdgpu's mem_info_* and gpu_busy_percent, xe's VRAM for Arc cards). An integrated
GPU shares system RAM, so it counts as no VRAM. CPU, RAM and disk come from psutil.

`backend()` picks how llama.cpp is built and run: CUDA for NVIDIA, Vulkan for AMD and Intel
(when the Vulkan headers and glslc are there), else the CPU.
"""
from __future__ import annotations

import os
import platform
import shutil
from dataclasses import dataclass
from functools import lru_cache
from pathlib import Path

import psutil

try:
    import pynvml

    pynvml.nvmlInit()
    _NV = pynvml.nvmlDeviceGetHandleByIndex(0)
except Exception:  # no NVIDIA driver / no GPU
    pynvml = None
    _NV = None

VENDORS = {"0x10de": "nvidia", "0x1002": "amd", "0x8086": "intel"}


@dataclass
class GPU:
    name: str = "No GPU"
    vendor: str = ""          # nvidia | amd | intel | ""
    integrated: bool = False  # shares system RAM (no VRAM of its own)
    util: float = 0.0
    mem_used: float = 0.0   # MiB
    mem_total: float = 0.0  # MiB (0 for integrated GPUs)
    temp: float = 0.0
    power: float = 0.0      # W
    power_limit: float = 0.0
    clock_sm: int = 0
    clock_mem: int = 0
    fan: int = 0

    @property
    def mem_free(self) -> float:
        return max(0.0, self.mem_total - self.mem_used)


@dataclass
class Snapshot:
    gpu: GPU
    cpu: float
    per_core: list[float]
    cpu_freq: float
    ram_used: float   # GiB
    ram_total: float
    ram_avail: float
    swap_used: float
    disk_free: float  # GiB


def _s(x):
    return x.decode() if isinstance(x, bytes) else x


def _read(p: Path) -> str:
    try:
        return p.read_text().strip()
    except OSError:
        return ""


def _num(p: Path) -> float:
    try:
        return float(_read(p))
    except ValueError:
        return 0.0


@lru_cache(maxsize=1)
def _drm_card() -> Path | None:
    """The DRM device to watch: a discrete card first, else the first GPU there is."""
    cards = []
    for d in sorted(Path("/sys/class/drm").glob("card[0-9]*")):
        if "-" in d.name or not (d / "device/vendor").exists():
            continue
        vendor = VENDORS.get(_read(d / "device/vendor"), "")
        if vendor:
            cards.append((d / "device", vendor))
    discrete = [c for c in cards if c[1] == "amd" and _num(c[0] / "mem_info_vram_total") > 2**30
                or c[1] == "intel" and _num(c[0] / "mem_info_vram_total") > 2**30]
    pick = (discrete or cards or [None])[0]
    return pick[0] if pick else None


def _hwmon(dev: Path, name: str) -> float:
    for h in dev.glob("hwmon/hwmon*"):
        if (h / name).exists():
            return _num(h / name)
    return 0.0


def _gpu_name(dev: Path, vendor: str) -> str:
    # lspci knows the marketing name; the PCI id is the fallback.
    slot = dev.resolve().name
    if shutil.which("lspci"):
        try:
            import subprocess
            out = subprocess.run(["lspci", "-s", slot], capture_output=True, text=True, timeout=3).stdout
            if ": " in out:
                name = out.split(": ", 1)[1].strip()
                for junk in ("Advanced Micro Devices, Inc. ", "[AMD/ATI] ", "Intel Corporation "):
                    name = name.replace(junk, "")
                return name.split(" (rev")[0]
        except Exception:
            pass
    return f"{vendor.upper()} GPU {_read(dev / 'device')}"


@lru_cache(maxsize=1)
def _drm_static() -> tuple[str, str, bool]:
    dev = _drm_card()
    if dev is None:
        return "", "", False
    vendor = VENDORS.get(_read(dev / "vendor"), "")
    integrated = _num(dev / "mem_info_vram_total") < 2**30   # no (or a token) VRAM of its own
    return _gpu_name(dev, vendor), vendor, integrated


def gpu() -> GPU:
    if _NV is not None:
        g = GPU(vendor="nvidia")
        try:
            g.name = _s(pynvml.nvmlDeviceGetName(_NV)).replace("NVIDIA GeForce ", "")
            m = pynvml.nvmlDeviceGetMemoryInfo(_NV)
            g.mem_used, g.mem_total = m.used / 2**20, m.total / 2**20
            g.util = float(pynvml.nvmlDeviceGetUtilizationRates(_NV).gpu)
            g.temp = float(pynvml.nvmlDeviceGetTemperature(_NV, 0))
            g.power = pynvml.nvmlDeviceGetPowerUsage(_NV) / 1000
            g.power_limit = pynvml.nvmlDeviceGetEnforcedPowerLimit(_NV) / 1000
            g.clock_sm = pynvml.nvmlDeviceGetClockInfo(_NV, 1)
            g.clock_mem = pynvml.nvmlDeviceGetClockInfo(_NV, 2)
            g.fan = pynvml.nvmlDeviceGetFanSpeed(_NV)
        except Exception:
            pass
        return g
    dev = _drm_card()
    if dev is None:
        return GPU()
    name, vendor, integrated = _drm_static()
    g = GPU(name=name, vendor=vendor, integrated=integrated)
    if not integrated:
        g.mem_total = _num(dev / "mem_info_vram_total") / 2**20
        g.mem_used = _num(dev / "mem_info_vram_used") / 2**20
    g.util = _num(dev / "gpu_busy_percent")
    g.temp = _hwmon(dev, "temp1_input") / 1000
    g.power = (_hwmon(dev, "power1_average") or _hwmon(dev, "power1_input")) / 1e6
    g.power_limit = _hwmon(dev, "power1_cap") / 1e6
    g.fan = int(_hwmon(dev, "fan1_input"))
    return g


def snapshot(disk_path: str = "/") -> Snapshot:
    vm = psutil.virtual_memory()
    freq = psutil.cpu_freq()
    try:
        disk_free = psutil.disk_usage(disk_path).free / 2**30
    except Exception:
        disk_free = 0.0
    return Snapshot(
        gpu=gpu(),
        cpu=psutil.cpu_percent(),
        per_core=psutil.cpu_percent(percpu=True),
        cpu_freq=freq.current if freq else 0.0,
        ram_used=(vm.total - vm.available) / 2**30,
        ram_total=vm.total / 2**30,
        ram_avail=vm.available / 2**30,
        swap_used=psutil.swap_memory().used / 2**30,
        disk_free=disk_free,
    )


def cpu_name() -> str:
    try:
        for line in open("/proc/cpuinfo"):
            if line.startswith("model name"):
                name = line.split(":", 1)[1].strip()
                for junk in ("(R)", "(TM)", " CPU", " Processor"):
                    name = name.replace(junk, "")
                return " ".join(name.split()).split(" @ ")[0]
    except Exception:
        pass
    return platform.processor() or "CPU"


# ── what to build and how fast it will be ─────────────────────────────────
def _cuda_bin() -> str | None:
    for d in ("/opt/cuda/bin", "/usr/local/cuda/bin"):
        if os.path.isfile(f"{d}/nvcc"):
            return d
    return os.path.dirname(shutil.which("nvcc")) if shutil.which("nvcc") else None


def _has_vulkan_sdk() -> bool:
    return bool(shutil.which("glslc")) and (Path("/usr/include/vulkan/vulkan.h").exists()
                                           or Path("/usr/local/include/vulkan/vulkan.h").exists())


@lru_cache(maxsize=1)
def backend() -> str:
    """cuda | vulkan | cpu: how llama.cpp is built for this machine."""
    g = gpu()
    if g.vendor == "nvidia" and _cuda_bin():
        return "cuda"
    if g.vendor and _has_vulkan_sdk():
        return "vulkan"
    return "cpu"


def cmake_flags(kind: str) -> list[str]:
    if kind == "cuda":
        cc = "86"
        try:
            import subprocess
            cc = subprocess.run(["nvidia-smi", "--query-gpu=compute_cap", "--format=csv,noheader"],
                                capture_output=True, text=True).stdout.split()[0].replace(".", "")
        except Exception:
            pass
        return ["-DGGML_CUDA=ON", f"-DCMAKE_CUDA_ARCHITECTURES={cc}"]
    if kind == "vulkan":
        return ["-DGGML_VULKAN=ON"]
    return []


def cuda_path() -> str | None:
    return _cuda_bin()


def physical_cores() -> int:
    return psutil.cpu_count(logical=False) or os.cpu_count() or 4


@lru_cache(maxsize=1)
def gpu_bandwidth_gbs() -> float:
    """Memory bandwidth, GB/s: measured from NVML's bus width and clock, else a cautious guess."""
    g = gpu()
    if g.vendor == "nvidia" and _NV is not None:
        try:
            bus = pynvml.nvmlDeviceGetMemoryBusWidth(_NV)                 # bits
            clock = pynvml.nvmlDeviceGetMaxClockInfo(_NV, 2)              # MHz
            if bus and clock:
                return bus / 8 * clock * 2 / 1000                         # DDR: two transfers a clock
        except Exception:
            pass
        return 400.0
    if g.integrated or not g.vendor:
        return ram_bandwidth_gbs()
    return 300.0


def ram_bandwidth_gbs() -> float:
    """A cautious system-RAM bandwidth (dual-channel DDR4 ≈ 45 GB/s usable)."""
    return 45.0
