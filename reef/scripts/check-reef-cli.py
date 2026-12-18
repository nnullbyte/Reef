#!/usr/bin/env python3
"""Every command cmd_shell handles in bin/reef must be listed in SHELL_CMDS, or `reef <command>`
falls through to the installer's options ("unknown option"). Run by CI (checks.yml)."""
import re
import sys
from pathlib import Path

src = (Path(__file__).resolve().parents[2] / "bin" / "reef").read_text()
listed = set(re.search(r'^SHELL_CMDS="([^"]*)"', src, re.M).group(1).split())
start = src.index("\ncmd_shell()")
body = src[start:src.index("\n# ── main", start)]
handled = set()
for m in re.finditer(r"^ {8}([a-z][a-z|-]*)\)", body, re.M):
    handled.update(m.group(1).split("|"))
missing = sorted(handled - listed)
if missing:
    print("bin/reef: cmd_shell handles these, but SHELL_CMDS doesn't route them:", " ".join(missing))
    sys.exit(1)
print(f"bin/reef: {len(handled)} shell commands, all routed")
