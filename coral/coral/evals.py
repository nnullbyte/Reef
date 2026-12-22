"""A small set of tasks to compare models, quantizations and prompts with: `coral eval`.

Each task (evals/*.json) is a folder made for it, something to do there, and a check that says
whether it was done: a command that has to exit with 0 (`check`, run apart from the agent, in
the sandbox) and/or a pattern its answer has to match (`answer`). They're small on purpose: what
they measure is whether a model can hold the loop (find, read, edit exactly, run, stop), which is
where small ones fail.

    coral eval                                    every task on the loaded model
    coral eval --model qwen3-8b@Q4_K_M --model qwen3-8b@Q6_K --repeat 3
    coral eval --system my-prompt.md --only fix-the-bug
    coral eval --results                          the results kept so far, side by side

Results are kept in ~/.local/share/coral/evals, and each run's log with the others (runlog.py).
"""
from __future__ import annotations

import asyncio
import dataclasses
import hashlib
import json
import re
import subprocess
import sys
import tempfile
import time
from pathlib import Path

from . import runlog, sandbox
from .config import DATA_DIR, Settings, ensure_dirs
from .headless import engine, once

TASKS = Path(__file__).parent / "evals"
RESULTS = DATA_DIR / "evals"


def tasks(only: list[str] | None = None) -> list[dict]:
    out = [{"id": p.stem, **json.loads(p.read_text())} for p in sorted(TASKS.glob("*.json"))]
    return [t for t in out if not only or t["id"] in only]


def _make(t: dict, d: Path) -> None:
    for name, body in t.get("files", {}).items():
        p = d / name
        p.parent.mkdir(parents=True, exist_ok=True)
        # {"repeat": "line {i}", "times": 5000, "with": {"3120": "…"}} for long files
        p.write_text(body if isinstance(body, str) else "".join(
            body.get("with", {}).get(str(i), body["repeat"].replace("{i}", str(i))) + "\n" for i in range(body["times"])))


def judge(t: dict, d: Path, text: str) -> str:
    """Why it isn't done, or ""."""
    if t.get("answer") and not re.search(t["answer"], text, re.I | re.S):
        return "the answer doesn't say it"
    for name in t.get("same", []):
        if (d / name).read_text() != t["files"][name]:
            return f"{name} was changed"
    if t.get("check"):
        cmd = sandbox.command(t["check"], d) if sandbox.ok()[0] else ["bash", "-c", t["check"]]
        r = subprocess.run(cmd, cwd=d, capture_output=True, text=True, timeout=120, env=sandbox.env())
        if r.returncode:
            return ((r.stdout + r.stderr).strip().splitlines() or [f"exit {r.returncode}"])[-1][:160]
    return ""


async def one(t: dict, base: str, s: Settings, model: str, quant: str, system: str) -> dict:
    with tempfile.TemporaryDirectory(prefix="coral-eval-") as tmp:
        d = Path(tmp).resolve()
        _make(t, d)
        r = await once(t["ask"], d, s=s, base=base, mode=t.get("mode", "auto"), model=model, quant=quant, system=system, steps=t.get("steps", 15))
        wrong = judge(t, d, r["text"]) if r["why"] != "error" else "; ".join(r["errors"])[:200]
    log = runlog.summary(Path(r["log"])) if r["log"] else {}
    return {"task": t["id"], "ok": not wrong, "wrong": wrong, "why": r["why"], "steps": r["steps"], "seconds": r["seconds"], "tokens": r["tokens"],
            "tools": len(r["tools"]), "failed": sum(not x["ok"] for x in r["tools"]), "repairs": log.get("repairs", 0), "retries": log.get("retries", 0),
            "loops": log.get("loops", 0), "cache": log.get("cache", 0), "tps": log.get("tps", 0), "model": r["model"], "quant": r["quant"], "log": r["log"]}


async def run(a) -> list[dict]:
    s = dataclasses.replace(Settings.load(), memory=False, subagents=False, skills_off=["write-a-skill"], checkpoints=False, task_models={})
    system = Path(a.system).expanduser().read_text() if a.system else ""
    todo = tasks(a.only)
    out = []
    async with engine(s) as base:
        for spec in a.model or [""]:
            model, _, quant = spec.partition("@")
            rows = []
            for t in todo:
                for n in range(a.repeat):
                    r = await one(t, base, s, model, quant, system)
                    rows.append(r)
                    if not a.json:
                        print(f"  {'✓' if r['ok'] else '✗'} {t['id']:<22}{r['steps']:>3} steps {r['seconds']:>6.0f} s  {r['wrong']}", flush=True)
            res = {"time": int(time.time()), "model": rows[0]["model"] if rows else model, "quant": rows[0]["quant"] if rows else quant,
                   "system": f"{Path(a.system).name} {hashlib.md5(system.encode()).hexdigest()[:6]}" if system else "", "repeat": a.repeat, "rows": rows}
            RESULTS.mkdir(parents=True, exist_ok=True)
            name = re.sub(r"[^\w.-]+", "_", f"{time.strftime('%Y%m%d-%H%M%S')}-{res['model']}-{res['quant']}").strip("_-")
            (RESULTS / f"{name}.json").write_text(json.dumps(res, indent=1))
            out.append(res)
            if not a.json:
                print(table([res]) + "\n")
    return out


def table(results: list[dict]) -> str:
    head = f"{'when':<17}{'model':<30}{'quant':<13}{'prompt':<20}{'passed':>9}{'steps':>7}{'failed':>8}{'repairs':>9}{'cache':>7}{'tok/s':>7}{'s/task':>8}"
    rows = [head]
    for r in results:
        x = r["rows"]
        n = max(1, len(x))
        avg = lambda k: sum(y.get(k, 0) for y in x) / n
        rows.append(f"{time.strftime('%Y-%m-%d %H:%M', time.localtime(r['time'])):<17}{r['model'][:29]:<30}{r['quant'][:12]:<13}{(r.get('system') or 'Coral')[:19]:<20}"
                    f"{sum(y['ok'] for y in x):>4} / {len(x):<2}{avg('steps'):>7.1f}{avg('failed'):>8.1f}{avg('repairs') + avg('retries'):>9.1f}"
                    f"{avg('cache') * 100:>6.0f}%{avg('tps'):>7.1f}{avg('seconds'):>8.0f}")
    return "\n".join(rows)


def kept() -> list[dict]:
    out = []
    for p in sorted(RESULTS.glob("*.json")):
        try:
            out.append(json.loads(p.read_text()))
        except (OSError, ValueError):
            continue
    return out


def main(a) -> int:
    ensure_dirs()
    if a.results:
        have = kept()
        print(json.dumps(have, indent=1) if a.json else table(have) if have else "no results yet: coral eval")
        return 0
    if a.tasks:
        for t in tasks():
            print(f"{t['id']:<22}{t.get('about', '')}")
        return 0
    try:
        res = asyncio.run(run(a))
    except KeyboardInterrupt:
        return 130
    except OSError as e:
        print(f"coral eval: {e}", file=sys.stderr)
        return 1
    if a.json:
        print(json.dumps(res, indent=1))
    return 0 if all(r["ok"] for x in res for r in x["rows"]) else 1
