#!/usr/bin/env python3
"""Measures Reef's memory: starts a second shell from this checkout with its own config
folder (a copy of yours, or defaults), reads its proportional set size (PSS, from
/proc/<pid>/smaps_rollup; shared libraries split fairly between processes) at idle, then
with each app and panel open in turn, and prints a table. Your running shell is untouched.

  measure-memory.py [--config FILE] [--settle SECONDS] [--json]

Run it before and after a change to compare. It opens windows on your screen for a few
seconds each and closes them again.
"""
import argparse
import json
import os
import shutil
import subprocess
import sys
import tempfile
import time

HERE = os.path.dirname(os.path.abspath(__file__))
SHELL = os.path.dirname(HERE)

# (label, open, close): IPC calls (target, function, *args).
SURFACES = [
    ("Settings", ("reef", "settings", "look"), ("reef", "closeSettings")),
    ("Coral", ("coral", "app"), ("coral", "closeApp")),
    ("Music", ("music", "open", "now"), ("music", "close")),
    ("Notes", ("notes", "open", ""), ("notes", "close")),
    ("Photos", ("photos", "open", ""), ("photos", "close")),
    ("Weather", ("weather", "open", ""), ("weather", "close")),
    ("Calendar", ("calendar", "open", ""), ("calendar", "close")),
    ("Clock", ("clock", "open", ""), ("clock", "close")),
    ("Task Manager", ("taskmanager", "open", ""), ("taskmanager", "close")),
    ("Search", ("panel", "toggle", "search"), ("panel", "toggle", "search")),
    ("Control center", ("panel", "toggle", "controlCenter"), ("panel", "toggle", "controlCenter")),
]


def pss_kb(pid):
    total = 0
    for p in [pid] + children(pid):
        try:
            with open(f"/proc/{p}/smaps_rollup") as f:
                for line in f:
                    if line.startswith("Pss:"):
                        total += int(line.split()[1])
        except OSError:
            pass
    return total


def children(pid):
    out = []
    try:
        for c in open(f"/proc/{pid}/task/{pid}/children").read().split():
            out.append(int(c))
            out += children(int(c))
    except OSError:
        pass
    return out


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--config", default=os.path.expanduser("~/.config/reef/config.json"))
    ap.add_argument("--settle", type=float, default=6)
    ap.add_argument("--json", action="store_true")
    a = ap.parse_args()

    tmp = tempfile.mkdtemp(prefix="reef-mem-")
    env = dict(os.environ, XDG_CONFIG_HOME=f"{tmp}/config", XDG_CACHE_HOME=f"{tmp}/cache", XDG_STATE_HOME=f"{tmp}/state")
    os.makedirs(f"{tmp}/config/reef")
    if os.path.exists(a.config):
        shutil.copy(a.config, f"{tmp}/config/reef/config.json")

    def ipc(*args):
        subprocess.run(["qs", "-p", SHELL, "ipc", "call", *args], env=env, capture_output=True, timeout=10)

    proc = subprocess.Popen(["qs", "-p", SHELL, "-n"], env=env, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL, start_new_session=True)
    rows = []
    try:
        time.sleep(a.settle)
        idle = pss_kb(proc.pid)
        rows.append(("Idle", idle, 0))
        for label, opener, closer in SURFACES:
            ipc(*opener)
            time.sleep(a.settle / 2)
            open_kb = pss_kb(proc.pid)
            if closer:
                ipc(*closer)
            time.sleep(a.settle / 2)
            after = pss_kb(proc.pid)
            rows.append((label, open_kb, after))
        rows.append(("Idle again", pss_kb(proc.pid), 0))
    finally:
        proc.terminate()
        try:
            proc.wait(5)
        except subprocess.TimeoutExpired:
            proc.kill()
        shutil.rmtree(tmp, ignore_errors=True)

    if a.json:
        json.dump([{"surface": r[0], "open_mb": round(r[1] / 1024, 1), "after_mb": round(r[2] / 1024, 1)} for r in rows], sys.stdout, indent=1)
        print()
        return
    base = rows[0][1]
    print(f"{'':16}{'PSS MB':>9}{'+ open':>9}{'after close':>13}")
    for label, kb, after in rows:
        extra = f"{(kb - base) / 1024:+9.1f}" if label not in ("Idle",) else ""
        aft = f"{after / 1024:13.1f}" if after else ""
        print(f"{label:16}{kb / 1024:9.1f}{extra:>9}{aft}")


if __name__ == "__main__":
    main()
