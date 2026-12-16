"""Live hardware telemetry: NVIDIA GPU via NVML, CPU/RAM/disk via psutil."""
from __future__ import annotations

import platform
from dataclasses import dataclass

import psutil

try:
    import pynvml

    pynvml.nvmlInit()
    _GPU = pynvml.nvmlDeviceGetHandleByIndex(0)
except Exception:  # no NVIDIA driver / no GPU
    pynvml = None
    _GPU = None


@dataclass
class GPU:
    name: str = "No NVIDIA GPU"
    util: float = 0.0
    mem_used: float = 0.0   # MiB
    mem_total: float = 0.0  # MiB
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


def gpu() -> GPU:
    if _GPU is None:
        return GPU()
    g = GPU()
    try:
        g.name = _s(pynvml.nvmlDeviceGetName(_GPU)).replace("NVIDIA GeForce ", "")
        m = pynvml.nvmlDeviceGetMemoryInfo(_GPU)
        g.mem_used, g.mem_total = m.used / 2**20, m.total / 2**20
        g.util = float(pynvml.nvmlDeviceGetUtilizationRates(_GPU).gpu)
        g.temp = float(pynvml.nvmlDeviceGetTemperature(_GPU, 0))
        g.power = pynvml.nvmlDeviceGetPowerUsage(_GPU) / 1000
        g.power_limit = pynvml.nvmlDeviceGetEnforcedPowerLimit(_GPU) / 1000
        g.clock_sm = pynvml.nvmlDeviceGetClockInfo(_GPU, 1)
        g.clock_mem = pynvml.nvmlDeviceGetClockInfo(_GPU, 2)
        g.fan = pynvml.nvmlDeviceGetFanSpeed(_GPU)
    except Exception:
        pass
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
                return line.split(":", 1)[1].strip().replace("12th Gen Intel(R) Core(TM) ", "Intel ")
    except Exception:
        pass
    return platform.processor() or "CPU"
