#!/usr/bin/env python3
"""Reef's game library (Dive → Library): installed Steam and Heroic games, printed as JSON.

Only local files are read (no network): Steam's library folders and app manifests, and its
librarycache for covers; Heroic's installed lists, its library cache for titles and its
timestamps for when each was played. Native and Flatpak installs are both looked at.
Desktop entries in the Game category are added by the shell (services/GameLibrary).

Usage (from reef/services/GameLibrary.qml):
    game-library.py
Prints [{ "id", "source", "name", "lastPlayed" (ms), "cover" (path or ""), "launch" (url) }].
"""
import glob
import json
import os
import re
import sys

HOME = os.path.expanduser("~")
DATA = os.environ.get("XDG_DATA_HOME") or os.path.join(HOME, ".local/share")
CONFIG = os.environ.get("XDG_CONFIG_HOME") or os.path.join(HOME, ".config")

# Steam's own runtimes and tools, which are "installed apps" too.
STEAM_TOOLS = re.compile(r"^(Proton|Steam Linux Runtime|Steamworks Common|SteamVR|Steam Audio)", re.I)


def read(path):
    try:
        with open(path, encoding="utf-8", errors="replace") as f:
            return f.read()
    except OSError:
        return ""


def read_json(path):
    try:
        with open(path, encoding="utf-8") as f:
            return json.load(f)
    except (OSError, ValueError):
        return None


def vdf_values(text, key):
    """Every "key" "value" pair's value, in a Valve KeyValues text."""
    return re.findall(r'"%s"\s+"([^"]*)"' % re.escape(key), text, re.I)


def steam_roots():
    roots = [
        os.path.join(DATA, "Steam"),
        os.path.join(HOME, ".steam/steam"),
        os.path.join(HOME, ".var/app/com.valvesoftware.Steam/.local/share/Steam"),
    ]
    seen, out = set(), []
    for r in roots:
        real = os.path.realpath(r)
        if os.path.isdir(os.path.join(real, "steamapps")) and real not in seen:
            seen.add(real)
            out.append(real)
    return out


def steam_cover(root, appid):
    cache = os.path.join(root, "appcache/librarycache")
    # Newer clients keep each app's art in its own folder (sometimes one more level down).
    for pattern in (f"{appid}/library_600x900.jpg", f"{appid}/*/library_600x900.jpg", f"{appid}_library_600x900.jpg",
                    f"{appid}/library_capsule.jpg", f"{appid}/*/library_capsule.jpg"):
        hits = glob.glob(os.path.join(cache, pattern))
        if hits:
            return hits[0]
    return ""


def steam_games():
    games = {}
    for root in steam_roots():
        folders = [root] + vdf_values(read(os.path.join(root, "steamapps/libraryfolders.vdf")), "path")
        for folder in folders:
            for manifest in glob.glob(os.path.join(folder, "steamapps/appmanifest_*.acf")):
                text = read(manifest)
                appid = (vdf_values(text, "appid") or [""])[0]
                name = (vdf_values(text, "name") or [""])[0]
                if not appid or not name or STEAM_TOOLS.match(name) or appid in games:
                    continue
                last = (vdf_values(text, "LastPlayed") or ["0"])[0]
                games[appid] = {
                    "id": "steam:" + appid,
                    "source": "Steam",
                    "name": name,
                    "lastPlayed": int(last) * 1000 if last.isdigit() else 0,
                    "cover": steam_cover(root, appid),
                    "launch": "steam://rungameid/" + appid,
                }
    return list(games.values())


def heroic_roots():
    roots = [os.path.join(CONFIG, "heroic"), os.path.join(HOME, ".var/app/com.heroicgameslauncher.hgl/config/heroic")]
    return [r for r in roots if os.path.isdir(r)]


def heroic_games():
    games = {}
    for root in heroic_roots():
        played = read_json(os.path.join(root, "store/timestamp.json")) or {}

        def add(app, runner, title):
            if not app or not title or f"{runner}:{app}" in games:
                return
            last = (played.get(app) or {}).get("lastPlayed") or ""
            games[f"{runner}:{app}"] = {
                "id": f"heroic:{runner}:{app}",
                "source": "Heroic",
                "name": title,
                "lastPlayed": iso_ms(last),
                "cover": "",
                "launch": f"heroic://launch?appName={app}&runner={runner}",
            }

        # Epic (legendary): installed.json is { appName: { title, … } }.
        for path in (os.path.join(root, "legendaryConfig/legendary/installed.json"), os.path.join(CONFIG, "legendary/installed.json")):
            for app, info in (read_json(path) or {}).items():
                add(app, "legendary", (info or {}).get("title"))
        # GOG: installed.json lists appNames; titles come from the library cache.
        titles = {}
        for g in ((read_json(os.path.join(root, "store_cache/gog_library.json")) or {}).get("games") or []):
            titles[str(g.get("app_name"))] = g.get("title")
        for g in ((read_json(os.path.join(root, "gog_store/installed.json")) or {}).get("installed") or []):
            app = str(g.get("appName"))
            add(app, "gog", titles.get(app) or g.get("title"))
        # Amazon (nile) and sideloaded apps keep the title with each installed game.
        for g in ((read_json(os.path.join(root, "nile_config/nile/installed.json")) or [])):
            add(str(g.get("id")), "nile", g.get("title"))
        for g in ((read_json(os.path.join(root, "sideload_apps/library.json")) or {}).get("games") or []):
            if g.get("is_installed", True):
                add(str(g.get("app_name")), "sideload", g.get("title"))
    return list(games.values())


def iso_ms(text):
    """An ISO date (Heroic's timestamps) in ms since the epoch; 0 when there's none."""
    if not text:
        return 0
    try:
        from datetime import datetime
        return int(datetime.fromisoformat(str(text).replace("Z", "+00:00")).timestamp() * 1000)
    except ValueError:
        return 0


def main():
    games = steam_games() + heroic_games()
    games.sort(key=lambda g: (-g["lastPlayed"], g["name"].lower()))
    json.dump(games, sys.stdout)
    return 0


if __name__ == "__main__":
    sys.exit(main())
