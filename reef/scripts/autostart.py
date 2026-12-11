#!/usr/bin/env python3
"""Reef's startup apps helper (Task Manager → Startup apps; services/TaskManager.qml).

XDG autostart entries from $XDG_CONFIG_HOME/autostart (the user's) over each of
$XDG_CONFIG_DIRS/autostart (the system's; the user's copy of a file wins). An entry is on
unless it says Hidden=true or X-GNOME-Autostart-enabled=false, or lists other desktops in
OnlyShowIn / this one in NotShowIn. Switching one writes the user's copy (a system entry is
copied first) and never touches the system's files. Python's standard library only.

Usage:
    autostart.py list            JSON: [{ id, name, exec, icon, enabled, system }]
    autostart.py set ID on|off
"""
import json
import os
import sys
from pathlib import Path

HOME = Path(os.environ.get("XDG_CONFIG_HOME") or Path.home() / ".config") / "autostart"
SYSTEM = [Path(d) / "autostart" for d in (os.environ.get("XDG_CONFIG_DIRS") or "/etc/xdg").split(":") if d]
DESKTOP = {d for d in os.environ.get("XDG_CURRENT_DESKTOP", "Hyprland").split(":") if d}


def read(path):
    out, section = {}, None
    try:
        for line in path.read_text(errors="replace").splitlines():
            line = line.strip()
            if line.startswith("["):
                section = line
            elif section == "[Desktop Entry]" and "=" in line and not line.startswith("#"):
                k, v = line.split("=", 1)
                out.setdefault(k.strip(), v.strip())
    except OSError:
        pass
    return out


def enabled(e):
    if e.get("Hidden", "").lower() == "true" or e.get("X-GNOME-Autostart-enabled", "").lower() == "false":
        return False
    only = {d for d in e.get("OnlyShowIn", "").split(";") if d}
    never = {d for d in e.get("NotShowIn", "").split(";") if d}
    return (not only or bool(only & DESKTOP)) and not (never & DESKTOP)


def entries():
    found = {}
    for d in reversed(SYSTEM):
        for f in sorted(d.glob("*.desktop")) if d.is_dir() else []:
            found[f.name] = (f, True)
    for f in sorted(HOME.glob("*.desktop")) if HOME.is_dir() else []:
        found[f.name] = (f, found.get(f.name, (None, False))[1])
    return found


def listing():
    out = []
    for name, (path, system) in sorted(entries().items()):
        e = read(path)
        if e.get("Type", "Application") != "Application":
            continue
        out.append({
            "id": name,
            "name": e.get("Name") or name.removesuffix(".desktop"),
            "exec": e.get("Exec", ""),
            "icon": e.get("Icon", ""),
            "enabled": enabled(e),
            "system": system,
        })
    return out


def set_enabled(name, on):
    if "/" in name or not name.endswith(".desktop"):
        raise SystemExit("bad id")
    path, _ = entries().get(name, (None, False))
    if path is None:
        raise SystemExit("no such entry")
    lines = path.read_text(errors="replace").splitlines()
    out, section, done = [], None, False
    for line in lines:
        s = line.strip()
        if s.startswith("["):
            if section == "[Desktop Entry]" and not done:
                out.append(f"Hidden={'false' if on else 'true'}")
                done = True
            section = s
        elif section == "[Desktop Entry]" and s.split("=", 1)[0].strip() in ("Hidden", "X-GNOME-Autostart-enabled"):
            if s.startswith("Hidden") and not done:
                out.append(f"Hidden={'false' if on else 'true'}")
                done = True
            continue
        out.append(line)
    if not done:
        out.append(f"Hidden={'false' if on else 'true'}")
    HOME.mkdir(parents=True, exist_ok=True)
    tmp = HOME / (name + ".tmp")
    tmp.write_text("\n".join(out) + "\n")
    tmp.replace(HOME / name)


def main():
    if len(sys.argv) >= 2 and sys.argv[1] == "list":
        print(json.dumps(listing()))
    elif len(sys.argv) == 4 and sys.argv[1] == "set":
        set_enabled(sys.argv[2], sys.argv[3] == "on")
    else:
        raise SystemExit(__doc__)


if __name__ == "__main__":
    main()
