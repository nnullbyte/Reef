"""Background, resumable Hugging Face GGUF downloads.

Downloads run in a detached worker process (`python -m coral.dlworker`) so they keep
going after Coral closes. State lives in ~/.local/share/coral/downloads/<id>.json
(written only by the worker once a job starts); the UI asks for pause/cancel by
dropping a <id>.ctl file. Partial files (*.part) are resumed with HTTP Range.
"""
from __future__ import annotations

import fcntl
import json
import os
import re
import shutil
import subprocess
import sys
import time
from dataclasses import asdict, dataclass, field
from pathlib import Path

from .catalog import BY_KEY, CATALOG, Model
from .config import DATA_DIR, MODELS_DIR

HF = "https://huggingface.co"
UA = {"User-Agent": "coral/0.1"}
JOBS_DIR = DATA_DIR / "downloads"
LOCK = JOBS_DIR / "worker.lock"
ACTIVE = ("queued", "running")


def headers() -> dict:
    h = dict(UA)
    if tok := os.environ.get("HF_TOKEN"):
        h["Authorization"] = f"Bearer {tok}"
    return h


# ── installed models on disk ────────────────────────────────────────────────
def _base(m: Model) -> Path:
    return MODELS_DIR / m.repo.split("/")[1].removesuffix("-GGUF")


def model_dir(m: Model, quant: str) -> Path:
    return _base(m) / quant


def installed_quants(m: Model) -> list[str]:
    b = _base(m)
    return sorted(d.name for d in b.iterdir() if (d / ".complete").exists()) if b.exists() else []


def weight_file(m: Model, quant: str) -> Path | None:
    ggufs = sorted(p for p in model_dir(m, quant).rglob("*.gguf") if "mmproj" not in p.name.lower())
    return ggufs[0] if ggufs else None   # first shard of split models


def mmproj_file(m: Model, quant: str) -> Path | None:
    mm = sorted(p for p in model_dir(m, quant).rglob("*.gguf") if "mmproj" in p.name.lower())
    return mm[0] if mm else None


def disk_usage_gb() -> float:
    return sum(f.stat().st_size for f in MODELS_DIR.rglob("*") if f.is_file()) / 1e9 if MODELS_DIR.exists() else 0.0


def delete(m: Model, quant: str) -> None:
    shutil.rmtree(model_dir(m, quant), ignore_errors=True)
    (JOBS_DIR / f"{job_id(m, quant)}.json").unlink(missing_ok=True)


def select_files(files: list[dict], quant: str, vision: bool, only_mmproj: bool = False) -> list[dict]:
    """The quant's weights (and with `vision` the repo's mmproj, F16 first); `only_mmproj`:
    just the mmproj, for a model downloaded without it."""
    pat = re.compile(rf"(?<!UD)-{re.escape(quant)}(\.gguf$|-\d{{5}}-of-\d{{5}}\.gguf$)", re.I)
    picked = []
    for f in files:
        p = f["path"]
        if only_mmproj or not p.endswith(".gguf") or "mmproj" in p.lower():
            continue
        parts = p.split("/")
        if (len(parts) > 1 and parts[-2].upper() == quant.upper()) or pat.search(parts[-1]):
            picked.append(f)
    if vision or only_mmproj:
        mm = [f for f in files if "mmproj" in f["path"].lower()]
        for pref in ("F16", "BF16", "F32"):
            if hit := [f for f in mm if re.search(rf"(^|[-_.]){pref}\.GGUF$", f["path"].upper().rsplit("/", 1)[-1])]:
                picked.append(hit[0])
                break
    return picked


# ── job records ─────────────────────────────────────────────────────────────
@dataclass
class Job:
    key: str
    quant: str
    state: str = "queued"     # queued | running | paused | done | error | cancelled
    total: int = 0
    done: int = 0
    speed: float = 0.0        # bytes/s
    error: str = ""
    file: str = ""
    vision: bool = False
    only_mmproj: bool = False  # fetching just the mmproj of a quant already downloaded
    created: float = field(default_factory=time.time)
    updated: float = field(default_factory=time.time)

    @property
    def id(self) -> str:
        return f"{self.key}__{self.quant}"

    @property
    def model(self) -> Model:
        return BY_KEY[self.key]

    @property
    def pct(self) -> float:
        return 100 * self.done / self.total if self.total else 0.0

    @property
    def eta(self) -> str:
        if not self.speed or not self.total:
            return "--:--"
        s = int((self.total - self.done) / self.speed)
        return f"{s // 3600}:{s % 3600 // 60:02d}:{s % 60:02d}" if s >= 3600 else f"{s // 60}:{s % 60:02d}"


def job_id(m: Model, quant: str) -> str:
    return f"{m.key}__{quant}"


def _path(jid: str) -> Path:
    return JOBS_DIR / f"{jid}.json"


def save(j: Job) -> None:
    JOBS_DIR.mkdir(parents=True, exist_ok=True)
    j.updated = time.time()
    tmp = _path(j.id).with_suffix(".tmp")
    tmp.write_text(json.dumps(asdict(j)))
    tmp.replace(_path(j.id))           # atomic: readers never see half a file


def load(jid: str) -> Job | None:
    try:
        d = json.loads(_path(jid).read_text())
        return Job(**{k: v for k, v in d.items() if k in Job.__dataclass_fields__}) if d.get("key") in BY_KEY else None
    except Exception:
        return None


def jobs() -> list[Job]:
    if not JOBS_DIR.exists():
        return []
    out = [j for p in JOBS_DIR.glob("*.json") if (j := load(p.stem))]
    return sorted(out, key=lambda j: j.created)


def worker_alive() -> bool:
    JOBS_DIR.mkdir(parents=True, exist_ok=True)
    with open(LOCK, "a") as fh:
        try:
            fcntl.flock(fh, fcntl.LOCK_EX | fcntl.LOCK_NB)
        except BlockingIOError:
            return True
        fcntl.flock(fh, fcntl.LOCK_UN)
        return False


def ensure_worker() -> None:
    """Start the detached download worker if it isn't already running."""
    if worker_alive():
        return
    log = open(JOBS_DIR / "worker.log", "a")
    subprocess.Popen([sys.executable, "-m", "coral.dlworker"], stdin=subprocess.DEVNULL, stdout=log, stderr=log,
                     start_new_session=True, cwd=str(Path(__file__).parent.parent))


# ── commands used by the UI / CLI ───────────────────────────────────────────
def enqueue(m: Model, quant: str, vision: bool = False) -> Job:
    j = load(job_id(m, quant))
    if j and j.state in ACTIVE:
        ensure_worker()
        return j
    j = Job(m.key, quant, vision=vision, total=int(m.sizes.get(quant, 0) * 1e9), done=_partial_bytes(m, quant))
    (JOBS_DIR / f"{j.id}.ctl").unlink(missing_ok=True)
    save(j)
    ensure_worker()
    return j


def missing_mmproj() -> list[tuple[Model, str]]:
    """Downloaded quants of vision models (the catalog knows an mmproj for them) without one."""
    out = []
    for m in CATALOG:
        if not m.mmproj_gb:
            continue
        for q in installed_quants(m):
            if not mmproj_file(m, q):
                out.append((m, q))
    return out


def enqueue_mmproj(m: Model, quant: str) -> Job:
    """Fetch only the mmproj for a quant that's already downloaded."""
    j = load(job_id(m, quant))
    if j and j.state in ACTIVE:
        ensure_worker()
        return j
    j = Job(m.key, quant, vision=True, only_mmproj=True, total=int(min(m.mmproj_gb, 1.2) * 1e9))
    (JOBS_DIR / f"{j.id}.ctl").unlink(missing_ok=True)
    save(j)
    ensure_worker()
    return j


def fetch_missing_mmproj() -> list[Job]:
    """Queue the mmproj of every downloaded vision model that lacks it (one failed before
    stays as it is: resume it, or delete its record, to try again)."""
    out = []
    for m, q in missing_mmproj():
        old = load(job_id(m, q))
        if old and old.only_mmproj and old.state in ("error", "cancelled", "paused"):
            continue
        out.append(enqueue_mmproj(m, q))
    return out


def control(jid: str, cmd: str) -> None:
    """pause | cancel for a running job; resume | cancel | clear for an idle one."""
    j = load(jid)
    if not j:
        return
    if cmd == "resume" and j.state in ("paused", "error", "cancelled"):
        j.state, j.error, j.speed = "queued", "", 0.0
        save(j)
        ensure_worker()
    elif cmd == "clear" and j.state not in ACTIVE:
        _path(jid).unlink(missing_ok=True)
    elif j.state == "running":
        (JOBS_DIR / f"{jid}.ctl").write_text(cmd)          # worker picks it up within ~0.5 s
    elif cmd == "pause" and j.state == "queued":
        j.state = "paused"
        save(j)
    elif cmd == "cancel":
        _discard_partial(j.model, j.quant)
        j.state, j.speed = "cancelled", 0.0
        save(j)


def _partial_bytes(m: Model, quant: str) -> int:
    d = model_dir(m, quant)
    return sum(p.stat().st_size for p in d.glob("*.gguf*")) if d.exists() else 0


def _discard_partial(m: Model, quant: str) -> None:
    d = model_dir(m, quant)
    if d.exists() and not (d / ".complete").exists():
        shutil.rmtree(d, ignore_errors=True)


def recover() -> list[Job]:
    """Re-queue downloads that were interrupted (partial files on disk, no live worker)."""
    found = []
    alive = worker_alive()
    for m in CATALOG:
        b = _base(m)
        if not b.exists():
            continue
        for d in b.iterdir():
            if not d.is_dir() or (d / ".complete").exists() or not any(d.glob("*.part")):
                continue
            j = load(job_id(m, d.name))
            if j is None or (j.state in ACTIVE and not alive):
                found.append(enqueue(m, d.name, vision=bool(j and j.vision)))
    for j in jobs():   # stale "running" records from a killed worker
        if j.state == "running" and not alive:
            j.state = "queued"
            save(j)
            found.append(j)
    if found:
        ensure_worker()
    return found
