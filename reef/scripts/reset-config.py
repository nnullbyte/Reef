#!/usr/bin/env python3
"""Reef settings reset (Settings → About → Reset): takes groups out of config.json so the
shell, reloaded right after, starts them from their defaults.

    reset-config.py <config.json> all              everything but who you are and your accounts
    reset-config.py <config.json> <group> [...]    those top-level groups (look, bar, lock, …)

Prints one line of JSON: {"ok": true} or {"ok": false, "error": "..."}.
"""
import json
import os
import sys
import tempfile

# What "all" keeps: your name and picture, Coral's keys, calendar links and weather places.
KEEP = ["user", "coral", "calendar", "weather"]


def main(argv):
    if len(argv) < 3:
        print(json.dumps({"ok": False, "error": "usage: reset-config.py <config> all|<group> ..."}))
        return 1
    path, groups = argv[1], argv[2:]
    try:
        with open(path, encoding="utf-8") as f:
            config = json.load(f)
    except FileNotFoundError:
        print(json.dumps({"ok": True}))
        return 0
    except Exception as e:
        print(json.dumps({"ok": False, "error": f"can't read the config: {e}"}))
        return 1
    if groups == ["all"]:
        config = {k: v for k, v in config.items() if k in KEEP}
    else:
        for g in groups:
            config.pop(g, None)
    fd, tmp = tempfile.mkstemp(dir=os.path.dirname(path) or ".", prefix=".reef-")
    with os.fdopen(fd, "w", encoding="utf-8") as f:
        json.dump(config, f, indent=2)
    os.replace(tmp, path)
    print(json.dumps({"ok": True}))
    return 0


if __name__ == "__main__":
    sys.exit(main(sys.argv))
