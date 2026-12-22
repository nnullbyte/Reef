"""Scheduled runs: a prompt that Coral works on by itself, at a time, in a folder.

Each is a systemd user timer (so it runs when nothing of Coral's is open, and a missed one runs
at the next login) whose service is `coral run --job <id>` (headless.py). What each run said is kept
in ~/.local/share/coral/jobs/<id>/, the last KEEP of them, and a notification says how it went.

When: "daily 03:00", "weekdays 9:00", "mon 9:00", "mon,thu 18:30", "hourly", "every 30min",
or anything systemd's OnCalendar takes ("*-*-01 04:00").
"""
from __future__ import annotations

import json
import os
import re
import shutil
import subprocess
import sys
import time
import uuid
from pathlib import Path

from .config import CONFIG_DIR, DATA_DIR, HOME

FILE = CONFIG_DIR / "jobs.json"
RESULTS = DATA_DIR / "jobs"
UNITS = CONFIG_DIR.parent / "systemd/user"
KEEP = 20
DAYS = {d[:3]: d[:3].capitalize() for d in ("monday", "tuesday", "wednesday", "thursday", "friday", "saturday", "sunday")}


class ScheduleError(Exception):
    pass


def calendar(when: str) -> str:
    """A time as OnCalendar wants it."""
    w = " ".join(when.lower().split())
    if w in ("hourly", "daily", "weekly", "monthly"):
        return w
    if m := re.fullmatch(r"every (\d+) ?(m|min|minutes?|h|hours?)", w):
        n, minutes = int(m[1]), m[2].startswith("m")
        if minutes and 5 <= n < 60:
            return f"*:0/{n}"
        if not minutes and 1 <= n < 24:
            return f"0/{n}:00"
        raise ScheduleError("every 5min to 59min, or 1h to 23h")
    if m := re.fullmatch(r"(daily|weekdays|weekends|[a-z]{3,9}(?:,[a-z]{3,9})*) (?:at )?(\d{1,2}):(\d{2})", w):
        if int(m[2]) > 23 or int(m[3]) > 59:
            raise ScheduleError(f"{m[2]}:{m[3]} isn't a time")
        at = f"{int(m[2]):02}:{m[3]}"
        if m[1] in ("daily", "weekdays", "weekends"):
            return {"daily": "", "weekdays": "Mon..Fri ", "weekends": "Sat,Sun "}[m[1]] + at
        days = [DAYS.get(d[:3]) for d in m[1].split(",")]
        if all(days):
            return ",".join(days) + " " + at
    r = subprocess.run(["systemd-analyze", "calendar", "--", when], capture_output=True, text=True) if shutil.which("systemd-analyze") else None
    if not r or r.returncode:
        raise ScheduleError(f"“{when}” isn't a time: write “daily 03:00”, “weekdays 9:00”, “mon,thu 18:30” or “every 30min”")
    return when.strip()


def jobs() -> list[dict]:
    try:
        d = json.loads(FILE.read_text())
        return [j for j in d if isinstance(j, dict) and j.get("id")] if isinstance(d, list) else []
    except (OSError, ValueError):
        return []


def _save(have: list[dict]) -> None:
    FILE.parent.mkdir(parents=True, exist_ok=True)
    FILE.write_text(json.dumps(have, indent=1, ensure_ascii=False))


def get(jid: str) -> dict:
    j = next((j for j in jobs() if j["id"] == jid), None)
    if not j:
        raise ScheduleError(f"there's no scheduled run {jid}")
    return j


def _systemctl(*a: str) -> None:
    r = subprocess.run(["systemctl", "--user", *a], capture_output=True, text=True)
    if r.returncode:
        raise ScheduleError(r.stderr.strip() or f"systemctl {a[0]} failed")


def _quote(s: str) -> str:
    return '"' + s.replace("\\", "\\\\").replace('"', '\\"').replace("%", "%%").replace("$", "$$") + '"'


def _units(j: dict) -> None:
    UNITS.mkdir(parents=True, exist_ok=True)
    name = f"coral-job-{j['id']}"
    title = re.sub(r"[\r\n%]", " ", j["name"])
    (UNITS / f"{name}.service").write_text(
        f"[Unit]\nDescription=Coral: {title}\n\n[Service]\nType=oneshot\nEnvironment={_quote('PYTHONPATH=' + str(Path(__file__).parent.parent))}\n"
        f"ExecStart={_quote(sys.executable)} -m coral.cli run --job {j['id']}\nTimeoutStartSec=4h\nNice=5\n")
    (UNITS / f"{name}.timer").write_text(
        f"[Unit]\nDescription=Coral: {title}\n\n[Timer]\nOnCalendar={j['calendar'].replace('%', '%%')}\nPersistent=true\nRandomizedDelaySec=30\n\n[Install]\nWantedBy=timers.target\n")


def add(prompt: str, when: str, cwd: str = "~", name: str = "", mode: str = "auto", model: str = "") -> dict:
    folder = Path(os.path.expanduser(cwd or "~")).resolve()
    if not prompt.strip():
        raise ScheduleError("it needs something to do")
    if not folder.is_dir():
        raise ScheduleError(f"{cwd} isn't a folder")
    if mode not in ("plan", "auto"):
        raise ScheduleError("a scheduled run is in plan or auto mode: nobody is there to ask")
    j = {"id": uuid.uuid4().hex[:8], "name": (name or prompt).strip().splitlines()[0][:60], "prompt": prompt.strip(), "when": when.strip(),
         "calendar": calendar(when), "cwd": str(folder), "mode": mode, "model": model, "on": True, "created": int(time.time())}
    _units(j)
    try:
        _systemctl("daemon-reload")
        _systemctl("enable", "--now", f"coral-job-{j['id']}.timer")
    except ScheduleError:
        _forget(j["id"])
        raise
    _save(jobs() + [j])
    return j


def _forget(jid: str) -> None:
    for ext in ("service", "timer"):
        (UNITS / f"coral-job-{jid}.{ext}").unlink(missing_ok=True)


def turn(jid: str, on: bool) -> dict:
    j = get(jid)
    _systemctl("enable" if on else "disable", "--now", f"coral-job-{jid}.timer")
    _save([{**x, "on": on} if x["id"] == jid else x for x in jobs()])
    return {**j, "on": on}


def remove(jid: str) -> None:
    get(jid)
    try:
        _systemctl("disable", "--now", f"coral-job-{jid}.timer")
    except ScheduleError:
        pass
    _forget(jid)
    try:
        _systemctl("daemon-reload")
    except ScheduleError:
        pass
    _save([x for x in jobs() if x["id"] != jid])
    if re.fullmatch(r"[0-9a-f]{8}", jid):
        shutil.rmtree(RESULTS / jid, ignore_errors=True)


def start(jid: str) -> None:
    get(jid)
    _systemctl("start", "--no-block", f"coral-job-{jid}.service")


def keep(jid: str, result: dict) -> Path:
    d = RESULTS / jid
    d.mkdir(parents=True, exist_ok=True)
    p = d / f"{time.strftime('%Y%m%d-%H%M%S')}.json"
    p.write_text(json.dumps(result, ensure_ascii=False, indent=1))
    for old in sorted(d.glob("*.json"))[:-KEEP]:
        old.unlink(missing_ok=True)
    return p


def results(jid: str, limit: int = 5) -> list[dict]:
    out = []
    for p in sorted((RESULTS / jid).glob("*.json"), reverse=True)[:limit]:
        try:
            out.append(json.loads(p.read_text()))
        except (OSError, ValueError):
            continue
    return out


def public() -> list[dict]:
    nxt: dict[str, int] = {}
    try:
        r = subprocess.run(["systemctl", "--user", "list-timers", "coral-job-*", "--all", "--output=json"], capture_output=True, text=True, timeout=5)
        nxt = {t["unit"]: int(t.get("next") or 0) // 1_000_000 for t in json.loads(r.stdout or "[]")}
    except (OSError, ValueError, subprocess.SubprocessError, KeyError, TypeError):
        pass
    return [{**j, "cwd": j["cwd"].replace(str(HOME), "~", 1) if j["cwd"].startswith(str(HOME)) else j["cwd"],
             "next": nxt.get(f"coral-job-{j['id']}.timer", 0) if j.get("on") else 0, "last": next(iter(results(j["id"], 1)), None)} for j in jobs()]
