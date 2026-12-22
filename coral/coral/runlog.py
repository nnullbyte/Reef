"""Logs of what the agent did, to look back at and to compare models: one JSON line per event in
~/.local/share/coral/runs/<day>/<time>-<id>.jsonl (Settings.logs; kept KEEP_DAYS).

    start    the model, quant, context, mode, folder, a fingerprint of the system prompt and tools
    turn     what was asked
    request  tokens read, taken from the cache and written; speeds; seconds
    tool     its name, a short form of its arguments, how it went, seconds
    repair, retry, loop, compact, verify, template, error
    end      why the turn ended, its steps and tokens
"""
from __future__ import annotations

import datetime as dt
import json
import shutil
import time
from pathlib import Path

from .config import DATA_DIR

DIR = DATA_DIR / "runs"
KEEP_DAYS = 30


class RunLog:
    def __init__(self, sid: str, on: bool = True):
        self.on = on
        now = dt.datetime.now()
        self.path = DIR / f"{now:%Y-%m-%d}" / f"{now:%H%M%S}-{sid}.jsonl"

    def write(self, kind: str, **data) -> None:
        if not self.on:
            return
        try:
            if not self.path.parent.exists():
                self.path.parent.mkdir(parents=True, exist_ok=True)
                prune()
            new = not self.path.exists()
            with self.path.open("a") as f:
                if new:
                    self.path.chmod(0o600)
                f.write(json.dumps({"t": round(time.time(), 2), "kind": kind, **data}, ensure_ascii=False, default=str) + "\n")
        except OSError:
            self.on = False


def prune() -> None:
    for d in DIR.iterdir() if DIR.is_dir() else []:
        try:
            if (dt.date.today() - dt.date.fromisoformat(d.name)).days > KEEP_DAYS:
                shutil.rmtree(d, ignore_errors=True)
        except ValueError:
            continue


def read(p: Path) -> list[dict]:
    out = []
    try:
        for line in p.read_text(errors="replace").splitlines():
            try:
                out.append(json.loads(line))
            except ValueError:
                continue
    except OSError:
        pass
    return out


def summary(p: Path) -> dict:
    """A run in one row."""
    ev = read(p)
    start = next((e for e in ev if e["kind"] == "start"), {})
    req = [e for e in ev if e["kind"] == "request"]
    tools = [e for e in ev if e["kind"] == "tool"]
    count = lambda k: sum(e["kind"] == k for e in ev)
    read_, cached = sum(e.get("read", 0) for e in req), sum(e.get("cached", 0) for e in req)
    speeds = [e["tps"] for e in req if e.get("tps")]
    return {"id": p.stem, "path": str(p), "day": p.parent.name, "time": ev[0]["t"] if ev else 0, "model": start.get("model", ""), "quant": start.get("quant", ""),
            "mode": start.get("mode", ""), "folder": start.get("folder", ""), "asked": next((e.get("text", "") for e in ev if e["kind"] == "turn"), "")[:160],
            "turns": count("turn"), "requests": len(req), "tools": len(tools), "failed": sum(not e.get("ok") for e in tools),
            "repairs": count("repair"), "retries": count("retry"), "loops": count("loop"), "compactions": count("compact"),
            "read": read_, "cached": cached, "written": sum(e.get("written", 0) for e in req),
            "cache": round(cached / (read_ + cached), 2) if read_ + cached else 0, "tps": round(sum(speeds) / len(speeds), 1) if speeds else 0,
            "end": next((e.get("why", "") for e in reversed(ev) if e["kind"] == "end"), "")}


def runs(limit: int = 50) -> list[dict]:
    files = sorted(DIR.glob("*/*.jsonl"), key=lambda p: (p.parent.name, p.name), reverse=True) if DIR.is_dir() else []
    return [summary(p) for p in files[:limit]]


def find(rid: str) -> Path | None:
    return next((p for p in sorted(DIR.glob("*/*.jsonl"), reverse=True) if rid in p.stem), None) if DIR.is_dir() else None
