"""Detached download worker: `python -m coral.dlworker`.

Holds an exclusive lock so only one runs, works through queued jobs one at a time
(your line is the bottleneck, not connections), writes progress twice a second and
exits after 15 s with nothing to do.
"""
from __future__ import annotations

import fcntl
import time
from pathlib import Path

import httpx

from .download import HF, JOBS_DIR, LOCK, Job, _discard_partial, headers, jobs, model_dir, save, select_files

IDLE_EXIT = 15


class Stop(Exception):
    def __init__(self, cmd: str):
        self.cmd = cmd


def _check(j: Job) -> None:
    ctl = JOBS_DIR / f"{j.id}.ctl"
    if ctl.exists():
        cmd = ctl.read_text().strip()
        ctl.unlink(missing_ok=True)
        if cmd in ("pause", "cancel"):
            raise Stop(cmd)


def run(j: Job) -> None:
    m = j.model
    with httpx.Client(headers=headers(), timeout=httpx.Timeout(30, read=120), follow_redirects=True) as c:
        r = c.get(f"{HF}/api/models/{m.repo}/tree/main", params={"recursive": "true"})
        r.raise_for_status()
        files = select_files([f for f in r.json() if f.get("type") == "file"], j.quant, j.vision, j.only_mmproj)
        if j.only_mmproj and not files:
            raise RuntimeError(f"{m.repo} has no mmproj")
        if not j.only_mmproj and not any("mmproj" not in f["path"].lower() for f in files):
            raise RuntimeError(f"no {j.quant} files in {m.repo}")
        sizes = [f.get("lfs", {}).get("size") or f.get("size", 0) for f in files]
        j.total = sum(sizes)
        dest = model_dir(m, j.quant)
        dest.mkdir(parents=True, exist_ok=True)
        base, t0, fetched, last = 0, time.monotonic(), 0, 0.0
        for f, size in zip(files, sizes):
            out = dest / Path(f["path"]).name
            j.file = out.name
            if out.exists() and out.stat().st_size == size:
                base += size
                continue
            part = out.with_suffix(out.suffix + ".part")
            have = part.stat().st_size if part.exists() else 0
            hdr = {"Range": f"bytes={have}-"} if have else {}
            with c.stream("GET", f"{HF}/{m.repo}/resolve/main/{f['path']}", headers=hdr) as resp:
                if resp.status_code == 200:
                    have = 0
                elif resp.status_code == 416:      # already complete
                    pass
                elif resp.status_code != 206:
                    resp.raise_for_status()
                with open(part, "ab" if have else "wb") as fh:
                    for chunk in resp.iter_bytes(1 << 20):
                        fh.write(chunk)
                        have += len(chunk)
                        fetched += len(chunk)
                        now = time.monotonic()
                        if now - last > 0.5:
                            j.done = base + have
                            j.speed = fetched / max(now - t0, 1e-3)
                            save(j)
                            _check(j)
                            last = now
            part.rename(out)
            base += size
        (dest / ".complete").write_text(m.repo)
        j.done, j.speed, j.state = j.total, 0.0, "done"
        save(j)


def main() -> None:
    JOBS_DIR.mkdir(parents=True, exist_ok=True)
    lock = open(LOCK, "a")
    try:
        fcntl.flock(lock, fcntl.LOCK_EX | fcntl.LOCK_NB)
    except BlockingIOError:
        return                                   # another worker is already on it
    idle = 0.0
    while idle < IDLE_EXIT:
        for j in jobs():                         # crash leftovers
            if j.state == "running":
                j.state = "queued"
                save(j)
        queued = [j for j in jobs() if j.state == "queued"]
        if not queued:
            time.sleep(1)
            idle += 1
            continue
        idle = 0
        j = queued[0]
        j.state, j.error = "running", ""
        save(j)
        print(f"{time.strftime('%H:%M:%S')} start {j.id}", flush=True)
        try:
            run(j)
            print(f"{time.strftime('%H:%M:%S')} done {j.id}", flush=True)
        except Stop as s:
            if s.cmd == "cancel":
                _discard_partial(j.model, j.quant)
                j.done = 0
            j.state, j.speed = ("paused" if s.cmd == "pause" else "cancelled"), 0.0
            save(j)
        except Exception as e:
            j.state, j.error, j.speed = "error", str(e)[:200], 0.0
            save(j)
            print(f"{time.strftime('%H:%M:%S')} error {j.id}: {e}", flush=True)


if __name__ == "__main__":
    main()
