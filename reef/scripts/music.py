#!/usr/bin/env python3
"""The Music app's library helper (services/MusicLibrary).

  music.py index <folder>...     JSON: { "tracks": [...] } for every audio file under the
                                 folders: path, title, artist, album, albumArtist, track, disc,
                                 year, genre, duration (s) and cover (a picture file or "").
                                 Tags come from ffprobe and are cached by mtime and size in
                                 $XDG_CACHE_HOME/reef/music-meta.json; covers are a cover/folder
                                 picture beside the files, else the embedded art, extracted once
                                 per album to $XDG_CACHE_HOME/reef/music-art/.

Hidden folders are skipped. Standard library only (ffprobe and ffmpeg do the reading).
"""
import hashlib
import json
import os
import subprocess
import sys
from concurrent.futures import ThreadPoolExecutor

AUDIO = {"mp3", "flac", "ogg", "oga", "opus", "m4a", "aac", "wav", "wma", "alac", "aiff", "aif", "ape", "wv", "mka"}
COVERS = ("cover", "folder", "front", "album", "artwork")
PICTURES = (".jpg", ".jpeg", ".png", ".webp")
CACHE = os.environ.get("XDG_CACHE_HOME") or os.path.expanduser("~/.cache")
META = os.path.join(CACHE, "reef", "music-meta.json")
ART = os.path.join(CACHE, "reef", "music-art")


def load_meta():
    try:
        with open(META) as f:
            return json.load(f)
    except (OSError, ValueError):
        return {}


def save_meta(meta):
    os.makedirs(os.path.dirname(META), exist_ok=True)
    tmp = META + ".tmp"
    with open(tmp, "w") as f:
        json.dump(meta, f)
    os.replace(tmp, META)


def walk(folders):
    for root in folders:
        root = os.path.realpath(os.path.expanduser(root))
        # Never the whole disk (a mistyped setting), and only folders that exist.
        if root == "/" or not os.path.isdir(root):
            continue
        for d, dirs, files in os.walk(root):
            dirs[:] = sorted(x for x in dirs if not x.startswith("."))
            for name in sorted(files):
                if not name.startswith(".") and name.rsplit(".", 1)[-1].lower() in AUDIO:
                    yield os.path.join(d, name)


def num(v):
    """'3/12' → 3"""
    try:
        return int(str(v).split("/")[0])
    except ValueError:
        return 0


def probe(path):
    try:
        out = subprocess.run(["ffprobe", "-v", "quiet", "-print_format", "json", "-show_format", "-show_streams", path],
                             capture_output=True, text=True, timeout=20).stdout
        data = json.loads(out or "{}")
    except (OSError, ValueError, subprocess.TimeoutExpired):
        return None
    fmt = data.get("format", {})
    tags = {k.lower(): v for k, v in (fmt.get("tags") or {}).items()}
    for s in data.get("streams", []):
        if s.get("codec_type") == "audio":
            tags = {**{k.lower(): v for k, v in (s.get("tags") or {}).items()}, **tags}
    has_art = any(s.get("codec_type") == "video" for s in data.get("streams", []))
    base = os.path.splitext(os.path.basename(path))[0]
    year = str(tags.get("date") or tags.get("year") or "")[:4]
    return {
        "title": tags.get("title") or base,
        "artist": tags.get("artist") or tags.get("album_artist") or "",
        "album": tags.get("album") or "",
        "albumArtist": tags.get("album_artist") or tags.get("albumartist") or tags.get("artist") or "",
        "track": num(tags.get("track", 0)),
        "disc": num(tags.get("disc", 0)),
        "year": int(year) if year.isdigit() else 0,
        "genre": tags.get("genre") or "",
        "duration": round(float(fmt.get("duration") or 0), 1),
        "embedded": has_art,
    }


def folder_cover(d):
    try:
        names = os.listdir(d)
    except OSError:
        return ""
    for want in COVERS:
        for n in names:
            low = n.lower()
            if low.endswith(PICTURES) and os.path.splitext(low)[0] == want:
                return os.path.join(d, n)
    return ""


def extract(path, key):
    os.makedirs(ART, exist_ok=True)
    out = os.path.join(ART, hashlib.md5(key.encode()).hexdigest() + ".jpg")
    if os.path.exists(out):
        return out
    tmp = out + ".tmp.jpg"
    r = subprocess.run(["ffmpeg", "-v", "quiet", "-y", "-i", path, "-an", "-frames:v", "1", "-vf", "scale='min(600,iw)':-2", tmp],
                       capture_output=True, timeout=30)
    if r.returncode == 0 and os.path.exists(tmp):
        os.replace(tmp, out)
        return out
    return ""


def index(folders):
    meta = load_meta()
    paths = list(walk(folders))
    todo = []
    for p in paths:
        try:
            st = os.stat(p)
        except OSError:
            continue
        stamp = f"{int(st.st_mtime)}:{st.st_size}"
        if meta.get(p, {}).get("stamp") != stamp:
            todo.append((p, stamp))
    with ThreadPoolExecutor(max_workers=min(8, os.cpu_count() or 4)) as pool:
        for (p, stamp), info in zip(todo, pool.map(lambda t: probe(t[0]), todo)):
            if info:
                meta[p] = {**info, "stamp": stamp}
    # Forget files that are gone.
    alive = set(paths)
    meta = {p: m for p, m in meta.items() if p in alive}

    covers = {}
    tracks = []
    for p in paths:
        m = meta.get(p)
        if not m:
            continue
        d = os.path.dirname(p)
        key = (m["albumArtist"] + "\u0001" + m["album"]) if m["album"] else d
        if key not in covers:
            covers[key] = folder_cover(d)
        if not covers[key] and m.get("embedded"):
            covers[key] = extract(p, key)
        t = {k: v for k, v in m.items() if k not in ("stamp", "embedded")}
        t["path"] = p
        t["cover"] = covers[key]
        tracks.append(t)
    save_meta(meta)
    json.dump({"tracks": tracks}, sys.stdout)


def main():
    if len(sys.argv) >= 2 and sys.argv[1] == "index":
        index(sys.argv[2:])
    else:
        sys.exit(__doc__)


if __name__ == "__main__":
    main()
