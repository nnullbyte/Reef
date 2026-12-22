#!/usr/bin/env python3
"""Reef presets: a whole setup (bars, widgets, colors, wallpaper, and the rest of the shell's
look and behavior) in one file, `<name>.reefpreset`, kept in ~/.config/reef/presets.

A preset is JSON:
    { "reefPreset": 1, "name": ..., "created": ISO time,
      "config": { ...config.json, less the personal and machine-specific groups... },
      "wallpaper": { "name": file name, "path": where it was, "sha256": ..., "data": base64 } }

The wallpaper travels inside the file, so a preset loads the same on another computer: on
load the original file is used when it's there with the same contents, else the embedded copy
is written to ~/Pictures/Wallpapers.

Left out (and kept from the current config on load): who you are, keys and private links,
folders and files on this computer, alarms and places. See PERSONAL.

    presets.py list <dir>
    presets.py save <name> <config.json> <dir>
    presets.py load <preset> <config.json> <wallpaper dir> [monitor ...]
    presets.py import <file> <dir>
    presets.py export <preset> <folder>
    presets.py delete <preset>

Every command prints one line of JSON: {"ok": true, ...} or {"ok": false, "error": "..."}.
"""
import base64
import hashlib
import json
import os
import re
import shutil
import sys
import tempfile
from datetime import datetime, timezone

VERSION = 1
SUFFIX = ".reefpreset"
# Config groups that stay out of a preset: personal (user, coral's keys, calendar links,
# weather places, alarms), tied to this computer (folders, default apps, game profiles, the
# login screen, which needs root to apply), for development, or what may run code (mods).
PERSONAL = ["user", "coral", "calendar", "weather", "clock", "notes", "photos", "screenshots",
            "recordings", "apps", "dive", "greeter", "debug", "mods", "store"]


def out(**kw):
    print(json.dumps(kw), flush=True)


def fail(msg):
    out(ok=False, error=msg)
    sys.exit(1)


def read_json(path):
    with open(path, encoding="utf-8") as f:
        return json.load(f)


def write_atomic(path, text, mode="w"):
    path = os.path.realpath(path)       # a config kept with dotfiles stays a symlink
    d = os.path.dirname(path) or "."
    os.makedirs(d, exist_ok=True)
    fd, tmp = tempfile.mkstemp(dir=d, prefix=".reef-")
    with os.fdopen(fd, mode, **({} if "b" in mode else {"encoding": "utf-8"})) as f:
        f.write(text)
    os.replace(tmp, path)


def sha256(path):
    h = hashlib.sha256()
    with open(path, "rb") as f:
        for chunk in iter(lambda: f.read(1 << 20), b""):
            h.update(chunk)
    return h.hexdigest()


def slug(name):
    s = re.sub(r"[^\w\- ]+", "", name, flags=re.UNICODE).strip().replace(" ", "-")
    return s or "preset"


def unique(path):
    base, ext = os.path.splitext(path)
    n = 2
    while os.path.exists(path):
        path = f"{base}-{n}{ext}"
        n += 1
    return path


def summary(path):
    """What the Settings list shows, without the wallpaper's data."""
    p = read_json(path)
    if p.get("reefPreset") is None:
        raise ValueError("not a Reef preset")
    w = p.get("wallpaper") or {}
    local = w.get("path") or ""
    return {
        "file": path,
        "name": p.get("name") or os.path.basename(path)[: -len(SUFFIX)],
        "created": p.get("created") or "",
        "wallpaperName": w.get("name") or "",
        # A preview: the original picture when it's on this computer.
        "wallpaperPath": local if local and os.path.isfile(local) else "",
        "palette": ((p.get("config") or {}).get("look") or {}).get("palette", ""),
    }


def cmd_list(*folders):
    items = []
    for folder in filter(os.path.isdir, folders):
        for f in sorted(os.listdir(folder)):
            if f.endswith(SUFFIX):
                try:
                    items.append(summary(os.path.join(folder, f)))
                except Exception:
                    continue
    items.sort(key=lambda i: i["created"], reverse=True)
    out(ok=True, presets=items)


def cmd_save(name, config_path, folder):
    try:
        config = read_json(config_path)
    except Exception as e:
        fail(f"can't read the config: {e}")
    kept = {k: v for k, v in config.items() if k not in PERSONAL}
    preset = {"reefPreset": VERSION, "name": name, "created": datetime.now(timezone.utc).isoformat(timespec="seconds"),
              "config": kept, "wallpaper": None}
    wall = (config.get("look") or {}).get("wallpaper") or ""
    if wall and os.path.isfile(wall):
        with open(wall, "rb") as f:
            data = f.read()
        preset["wallpaper"] = {"name": os.path.basename(wall), "path": wall,
                               "sha256": hashlib.sha256(data).hexdigest(),
                               "data": base64.b64encode(data).decode("ascii")}
    path = unique(os.path.join(folder, slug(name) + SUFFIX))
    write_atomic(path, json.dumps(preset))
    out(ok=True, file=path)


def remap_layouts(layouts, monitors):
    """Widgets laid out on monitors this computer doesn't have go onto the ones it has (each
    monitor without a layout takes the first unused one)."""
    if not monitors or not isinstance(layouts, dict):
        return layouts
    result = {k: v for k, v in layouts.items() if k in monitors}
    spare = [v for k, v in layouts.items() if k not in monitors]
    for m in monitors:
        if m not in result and spare:
            result[m] = spare.pop(0)
    return result


def cmd_load(preset_path, config_path, wall_dir, monitors):
    try:
        preset = read_json(preset_path)
    except Exception as e:
        fail(f"can't read the preset: {e}")
    if preset.get("reefPreset") is None:
        fail("not a Reef preset")
    try:
        current = read_json(config_path)
    except Exception:
        current = {}
    # What the preset doesn't have (a store preset only changes the look) stays as it is.
    config = dict(current)
    for k, v in (preset.get("config") or {}).items():
        if k not in PERSONAL:
            config[k] = {**current.get(k, {}), **v} if isinstance(v, dict) else v
    home = config.get("home")
    if isinstance(home, dict):
        home["layouts"] = remap_layouts(home.get("layouts") or {}, monitors)

    w = preset.get("wallpaper")
    used = ""
    if w and w.get("data"):
        local = w.get("path") or ""
        if local and os.path.isfile(local) and sha256(local) == w.get("sha256"):
            used = local
        else:
            os.makedirs(wall_dir, exist_ok=True)
            target = os.path.join(wall_dir, os.path.basename(w.get("name") or "wallpaper"))
            data = base64.b64decode(w["data"])
            if os.path.isfile(target) and sha256(target) == hashlib.sha256(data).hexdigest():
                used = target
            else:
                target = unique(target)
                write_atomic(target, data, "wb")
                used = target
        config.setdefault("look", {})["wallpaper"] = used
    write_atomic(config_path, json.dumps(config, indent=2))
    out(ok=True, wallpaper=used)


def cmd_import(src, folder):
    try:
        s = summary(src)
    except Exception as e:
        fail(f"not a Reef preset: {e}")
    dest = unique(os.path.join(folder, slug(s["name"]) + SUFFIX))
    os.makedirs(folder, exist_ok=True)
    shutil.copyfile(src, dest)
    out(ok=True, file=dest)


def cmd_export(src, folder):
    if not os.path.isdir(folder):
        fail("not a folder")
    dest = unique(os.path.join(folder, os.path.basename(src)))
    shutil.copyfile(src, dest)
    out(ok=True, file=dest)


def cmd_delete(path):
    if not path.endswith(SUFFIX):
        fail("not a preset file")
    os.remove(path)
    out(ok=True)


def main(argv):
    if len(argv) < 2:
        fail("usage: presets.py list|save|load|import|export|delete …")
    c, a = argv[1], argv[2:]
    try:
        if c == "list" and a:
            cmd_list(*a)
        elif c == "save" and len(a) == 3:
            cmd_save(a[0], a[1], a[2])
        elif c == "load" and len(a) >= 3:
            cmd_load(a[0], a[1], a[2], a[3:])
        elif c == "import" and len(a) == 2:
            cmd_import(a[0], a[1])
        elif c == "export" and len(a) == 2:
            cmd_export(a[0], a[1])
        elif c == "delete" and len(a) == 1:
            cmd_delete(a[0])
        else:
            fail("bad arguments")
    except SystemExit:
        raise
    except Exception as e:
        fail(str(e))


if __name__ == "__main__":
    main(sys.argv)
