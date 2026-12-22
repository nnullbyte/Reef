#!/usr/bin/env python3
"""The Store (docs/ARCHITECTURE.md → Store). Python's standard library only. Both sides of it
live here, so the store's workflow and Reef hold an item to the same rules:

  store.py build <repo> <out> [sign]    the repo's workflow: check every item, write <out>/index.json
                                        and the mods' packages, signed with $STORE_KEY
  store.py pack <mod folder> <zip>      reef mod pack: a mod as the store takes it, once it passes
  store.py index <url> <cache> <record> services/Store: the catalog (from the network, else the last
                                        copy) and what's installed
  store.py previews <cache> <dir> <kind>   the pictures of one kind of item, kept in <dir>
  store.py fetch <cache> <id> <dir>     download one item into a folder (trying a preset)
  store.py get <cache> <id> <record> <presets> <wallpapers> <mods>   download, install and record it
  store.py remove <record> <id>
  store.py ratings <cache> <mine>       who likes what: each item has an issue in the repo, its 👍 and 👎
                                        are the ratings (the last copy when GitHub can't be reached)
  store.py rate <cache> <mine> <id> <+1|-1|0>   yours, through gh; <mine> remembers it, to take back
  store.py --self-test

Every answer is one JSON object per line: {"progress": 0..1} while downloading, then
{"ok": true, …} or {"ok": false, "error": …}."""
import base64
import contextlib
import hashlib
import importlib.util
import io
import json
import os
import re
import shutil
import signal
import subprocess
import sys
import tempfile
import urllib.error
import urllib.parse
import urllib.request
import zipfile
from concurrent.futures import ThreadPoolExecutor
from pathlib import Path

sys.dont_write_bytecode = True
spec = importlib.util.spec_from_file_location("mod_check", Path(__file__).resolve().with_name("mod-check.py"))
mods = importlib.util.module_from_spec(spec)
spec.loader.exec_module(mods)

REPO = "nnullbyte/ReefStore"
PAGES = "https://nnullbyte.github.io/ReefStore/"
# shortcut: the first 100 items; read more pages (or put the counts in index.json) past that.
RATINGS = f"https://api.github.com/repos/{REPO}/issues?creator=github-actions%5Bbot%5D&labels=rating&state=all&per_page=100"
KINDS = {"preset": "presets", "wallpaper": "wallpapers", "mod": "mods"}
ID = re.compile(r"[a-z0-9]+([.-][a-z0-9]+)*")
MAGIC = {".png": b"\x89PNG", ".jpg": b"\xff\xd8\xff", ".webp": b"RIFF", ".gif": b"GIF8", ".mp4": b"ftyp", ".webm": b"\x1aE\xdf\xa3"}
MOVING = (".gif", ".mp4", ".webm")
INSIDE = re.compile(r"\w[\w.-]*(/\w[\w.-]*)*")            # a file in a mod's package
MAX = {"preset": 20 << 20, "wallpaper": 300 << 20, "mod": mods.MAX_MOD, "preview": 400 << 10, "repo": 15 << 20}
# What a preset from the store may change: how Reef looks and is laid out, nothing else.
LOOK = {"look", "bar", "island", "home", "controlCenter", "lock", "visualizer", "menus", "motion", "scale", "osd", "toasts"}
TEXT = re.compile(r"[\w .,:;+%/()|#&!?'·…–-]*")


class Bad(Exception):
    pass


def need(ok, why):
    if not ok:
        raise Bad(why)


def out(**kw):
    print(json.dumps(kw), flush=True)


def sha256(path):
    h = hashlib.sha256()
    with open(path, "rb") as f:
        while chunk := f.read(1 << 20):
            h.update(chunk)
    return h.hexdigest()


def read_json(path, fallback=None):
    try:
        return json.loads(Path(path).read_text(encoding="utf-8"))
    except (OSError, ValueError):
        if fallback is None:
            raise
        return fallback


def write_json(path, data):
    path = Path(path)
    path.parent.mkdir(parents=True, exist_ok=True)
    tmp = path.with_name(path.name + ".part")
    tmp.write_text(json.dumps(data, ensure_ascii=False, indent=1), encoding="utf-8")
    tmp.replace(path)


# ── the rules ───────────────────────────────────────────────────
def check_picture(path, ext):
    need(ext in MAGIC, f"{ext or 'no extension'} isn't a wallpaper Reef can show")
    with open(path, "rb") as f:
        head = f.read(12)
    need(MAGIC[ext] in (head if ext == ".mp4" else head[:len(MAGIC[ext])]), f"it isn't really a {ext[1:]} file")


def check_preset(path):
    p = read_json(path)
    need(isinstance(p, dict) and p.get("reefPreset") == 1 and isinstance(p.get("config"), dict), "not a Reef preset")
    extra = set(p["config"]) - LOOK
    need(not extra, f"a store preset can't change {', '.join(sorted(extra))}")

    def walk(v, where):
        if isinstance(v, dict):
            for k, x in v.items():
                need(TEXT.fullmatch(str(k)), f"{where} has a name Reef won't take")
                walk(x, f"{where}.{k}")
        elif isinstance(v, list):
            for x in v:
                walk(x, where)
        else:
            need(not isinstance(v, str) or (len(v) < 200 and TEXT.fullmatch(v)), f"{where} has text Reef won't take")
    walk(p["config"], "config")
    need("mod:" not in json.dumps(p["config"]), "a store preset can't use mods")
    w = p.get("wallpaper")
    if w is not None:
        need(isinstance(w, dict) and re.fullmatch(r"[\w-]+\.(png|jpg|webp)", str(w.get("name"))) and not w.get("path"), "its wallpaper needs a plain name and no path")
        data = base64.b64decode(w.get("data") or "", validate=True)
        need(hashlib.sha256(data).hexdigest() == w.get("sha256"), "its wallpaper doesn't match its checksum")
        need(data.startswith(MAGIC[Path(w["name"]).suffix]), "its wallpaper isn't really a picture")


def check_file(kind, path, ext):
    need(os.path.getsize(path) <= MAX[kind], f"over {MAX[kind] >> 20} MB")
    if kind == "preset":
        need(ext == ".reefpreset", "a preset is a .reefpreset file")
        check_preset(path)
    elif kind == "mod":
        need(ext == ".zip", "a mod is a .zip package")
    else:
        check_picture(path, ext)


def check_words(m):
    for k, most in (("name", 40), ("author", 40), ("license", 40), ("description", 200)):
        need(isinstance(m.get(k), str) and 0 < len(m[k]) <= most and not re.search(r"[<>\x00-\x1f]", m[k]), f"{k} is missing, too long or has < or >")
    need(re.fullmatch(r"\d+\.\d+\.\d+", str(m.get("version"))), "version must be like 1.0.0")


def check_preview(path):
    need(path.is_file(), "preview.jpg is missing")
    need(path.stat().st_size <= MAX["preview"], "preview.jpg is over 400 KB")
    check_picture(path, ".jpg")


def check_https(url):
    u = urllib.parse.urlsplit(url)
    need(u.scheme == "https" or (u.scheme == "http" and u.hostname == "127.0.0.1"), f"{url} isn't https")


# ── the repo's side ─────────────────────────────────────────────
def last_commit(repo, folder):
    """The last commit that changed an item: its links never move, so they're cached for good."""
    try:
        return subprocess.run(["git", "-C", str(repo), "log", "-1", "--format=%H", "--", str(folder)], capture_output=True, text=True).stdout.strip() or "main"
    except OSError:
        return "main"


def pack(folder, dest, key=""):
    """The mod's own files, checked, in a zip (always the same bytes for the same files), signed
    if there's a key. Hidden files (.git) stay behind."""
    with tempfile.TemporaryDirectory() as t:
        root = Path(t, "mod")
        root.mkdir()
        for f in mods.files_of(folder):
            if any(part.startswith(".") for part in Path(f).parts):
                continue
            need(INSIDE.fullmatch(f), f"{f}: file names are letters, digits, - _ and .")
            need(Path(folder, f).is_file() and not Path(folder, f).is_symlink(), f"{f}: links aren't allowed")
            (root / f).parent.mkdir(parents=True, exist_ok=True)
            shutil.copyfile(Path(folder, f), root / f)
        bad, look = mods.check(root)
        need(not bad, "\n  ".join(bad))
        m = read_json(root / "mod.json")
        check_words(m)
        check_preview(root / "preview.jpg")
        if key:
            Path(t, "digest").write_bytes(mods.digest(root))
            r = subprocess.run(["openssl", "pkeyutl", "-sign", "-inkey", "/dev/stdin", "-rawin", "-in", f"{t}/digest"], input=key.encode(), capture_output=True)
            need(r.returncode == 0, "couldn't be signed with $STORE_KEY")
            (root / mods.SIGNATURE).write_text(base64.b64encode(r.stdout).decode())
            need(mods.signed(root), "$STORE_KEY isn't the key Reef trusts (reef/assets/store-key.pem)")
        Path(dest).parent.mkdir(parents=True, exist_ok=True)
        with zipfile.ZipFile(dest, "w", zipfile.ZIP_DEFLATED) as z:
            for f in mods.files_of(root) + [mods.SIGNATURE] * bool(key):
                z.writestr(zipfile.ZipInfo(f, (1980, 1, 1, 0, 0, 0)), (root / f).read_bytes(), zipfile.ZIP_DEFLATED)
    return m, look


def build_mod(repo, folder, dest, key):
    """mods/<id>/ is the mod's own folder: its mod.json says all a store.json would."""
    path = Path(dest, "mods", "package.zip")
    m, look = pack(folder, path, key)
    need(m["id"] == folder.name and ID.fullmatch(folder.name), "its folder must be called by its id")
    path = path.replace(path.with_name(f"{m['id']}-{m['version']}.zip"))
    for l in look:
        print(f"! mods/{m['id']} {l}: needs a person's review")
    return {k: m[k] for k in ("id", "name", "author", "version", "description", "license", "provides")} | {
        "kind": "mod", "icon": m.get("icon", "extension"), "permissions": m.get("permissions", {}), "ext": ".zip", "size": path.stat().st_size,
        "sha256": sha256(path), "url": PAGES + "mods/" + path.name, "preview": link(repo, folder) + "preview.jpg"}


def link(repo, folder):
    return f"https://cdn.jsdelivr.net/gh/{REPO}@{last_commit(repo, folder)}/{folder.relative_to(repo).as_posix()}/"


def build_item(repo, folder, kind):
    m = read_json(folder / "store.json")
    need(isinstance(m, dict), "store.json isn't an object")
    need(m.get("id") == folder.name and ID.fullmatch(folder.name), "id must be its folder's name: small letters, digits, - and .")
    need(m.get("kind") == kind, f"kind must be {kind}")
    check_words(m)
    name = str(m.get("file"))
    need(re.fullmatch(r"[\w-]+\.\w+", name), "file must be a plain file name")
    check_preview(folder / "preview.jpg")

    base = link(repo, folder)
    entry = {k: m[k] for k in ("id", "kind", "name", "author", "version", "description", "license")}
    ext = Path(name).suffix.lower()
    with tempfile.TemporaryDirectory() as t:
        if "url" in m:          # a big file, in one of the repo's releases
            need(str(m["url"]).startswith(f"https://github.com/{REPO}/releases/download/"), "url must be a file in the store's releases")
            path = Path(t, "file")
            download(m["url"], path, MAX[kind], lambda p: None)
            need(sha256(path) == m.get("sha256"), "sha256 doesn't match the file")
            entry["url"] = m["url"]
        else:
            path = folder / name
            need(path.is_file() and not path.is_symlink(), f"no file {name}")
            need(path.stat().st_size <= MAX["repo"], "over 15 MB: put it in a release")
            entry["url"] = base + name
        check_file(kind, path, ext)
        entry |= {"ext": ext, "size": path.stat().st_size, "sha256": sha256(path), "preview": base + "preview.jpg"}
    if ext in MOVING:
        entry["moving"] = True
    return entry


def build(repo, dest, sign=""):
    repo, items, bad = Path(repo).resolve(), [], []
    key = os.environ.get("STORE_KEY", "") if sign else ""
    for kind, plural in KINDS.items():
        for folder in sorted(p for p in (repo / plural).glob("*") if p.is_dir()):
            try:
                need(kind != "mod" or key or not sign, "there's no $STORE_KEY to sign it with")
                items.append(build_mod(repo, folder, dest, key) if kind == "mod" else build_item(repo, folder, kind))
            except (Bad, OSError, ValueError) as e:
                bad.append(f"{plural}/{folder.name}: {e}")
    ids = [i["id"] for i in items]
    bad += [f"two items are called {i}" for i in sorted({i for i in ids if ids.count(i) > 1})]
    for b in bad:
        print("✗ " + b)
    if bad:
        sys.exit(1)
    write_json(Path(dest) / "index.json", {"store": 1, "items": items})
    print(f"{len(items)} items, all fine")


# ── Reef's side ─────────────────────────────────────────────────
def download(url, dest, most, progress):
    check_https(url)
    req = urllib.request.Request(url, headers={"User-Agent": "Reef"})
    with urllib.request.urlopen(req, timeout=20) as r, open(dest, "wb") as f:
        check_https(r.url)
        total, got, said = int(r.headers.get("Content-Length") or 0), 0, 0
        while chunk := r.read(1 << 16):
            got += len(chunk)
            need(got <= most, "bigger than it said")
            f.write(chunk)
            if total and got / total - said >= 0.02:
                said = got / total
                progress(said)


def shown(i):
    try:
        need(isinstance(i, dict) and i.get("kind") in KINDS and ID.fullmatch(str(i.get("id"))), "")
        check_words(i)
        if i["kind"] == "mod":
            need(not mods.permission_problems(i["permissions"]) and re.fullmatch(r"[a-z0-9_]+", i["icon"]), "")
            need(all(isinstance(i["provides"].get(k, []), list) for k in mods.KINDS), "")
        return True
    except (Bad, KeyError, TypeError, AttributeError):
        return False


def index(url, cache, record):
    offline = False
    try:
        with tempfile.TemporaryDirectory() as t:
            download(url, Path(t, "index"), 4 << 20, lambda p: None)
            data = read_json(Path(t, "index"))
        need(isinstance(data, dict) and data.get("store") == 1 and isinstance(data.get("items"), list), "made for another version of Reef")
        write_json(cache, data)
    except (Bad, OSError, ValueError):
        data, offline = read_json(cache, {"items": []}), True
    # What was deleted by hand isn't installed any more.
    installed = {k: v for k, v in read_json(record, {}).items() if os.path.exists(v["file"])}
    # A kind this Reef doesn't know (a newer store) isn't shown.
    out(ok=True, items=[i for i in data["items"] if shown(i)], installed=installed, offline=offline,
        time=os.path.getmtime(cache) if os.path.exists(cache) else 0)


def previews(cache, folder, kind):
    """shortcut: every picture of a kind is fetched, up to 400 KB each; by page once there are hundreds."""
    folder = Path(folder)
    folder.mkdir(parents=True, exist_ok=True)
    every = {hashlib.sha256(str(i.get("preview")).encode()).hexdigest()[:16] + ".jpg": i for i in read_json(cache, {"items": []})["items"] if shown(i)}
    for old in folder.iterdir():
        if old.name not in every:
            old.unlink()

    def one(name):
        i, dest, part = every[name], folder / name, folder / (name + ".part")
        try:
            if not dest.exists():
                download(i["preview"], part, MAX["preview"], lambda p: None)
                check_picture(part, ".jpg")
                part.replace(dest)
            return i["id"], str(dest)
        except (Bad, OSError, KeyError):
            part.unlink(missing_ok=True)
    with ThreadPoolExecutor(6) as pool:
        out(ok=True, previews=dict(p for p in pool.map(one, [n for n, i in every.items() if i["kind"] == kind]) if p))


def entry_of(cache, ident):
    e = next((i for i in read_json(cache)["items"] if i.get("id") == ident), None)
    need(e and e.get("kind") in KINDS and ID.fullmatch(ident), f"the Store has no {ident}")
    return e


def fetch(e, folder):
    """The item's file, checked, in `folder`, under a name made from its id."""
    folder = Path(folder)
    folder.mkdir(parents=True, exist_ok=True)
    ext = str(e.get("ext"))
    need(ext in MAGIC or ext in (".reefpreset", ".zip"), "a kind of file Reef doesn't know")
    fd, tmp = tempfile.mkstemp(prefix=".store-", dir=folder)
    os.close(fd)
    try:
        download(e["url"], tmp, min(int(e["size"]), MAX[e["kind"]]), lambda p: out(progress=round(p, 2)))
        need(sha256(tmp) == e["sha256"], "the download doesn't match the Store's checksum")
        check_file(e["kind"], tmp, ext)
        os.chmod(tmp, 0o644)
        dest = folder / (e["id"] + ext)
        os.replace(tmp, dest)
    except BaseException:
        os.unlink(tmp)
        raise
    return dest


def install_mod(e, folder):
    """A signed package, whole or not at all; the mod's settings (config.json) stay."""
    dest = Path(folder, e["id"])
    dest.parent.mkdir(parents=True, exist_ok=True)
    with tempfile.TemporaryDirectory(prefix=".store-", dir=folder) as t:
        new, old = Path(t, "new"), Path(t, "old")
        with zipfile.ZipFile(fetch(e, t)) as z:
            need(sum(i.file_size for i in z.infolist()) <= mods.MAX_MOD and len(z.infolist()) <= 1000, "too big once unpacked")
            for i in z.infolist():
                need(INSIDE.fullmatch(i.filename) and i.filename != "config.json", f"a file Reef won't take: {i.filename}")
                (new / i.filename).parent.mkdir(parents=True, exist_ok=True)
                (new / i.filename).write_bytes(z.read(i))
        need(mods.signed(new), "the Store hasn't signed it")
        bad = mods.check(new)[0]
        need(not bad, bad and bad[0])
        m = read_json(new / "mod.json")
        # What you were shown is what you get.
        need(all(m.get(k, d) == e.get(k) for k, d in (("id", ""), ("version", ""), ("permissions", {}))), "its package isn't what the catalog says")
        if dest.exists():
            if (dest / "config.json").is_file():
                shutil.copyfile(dest / "config.json", new / "config.json")
            dest.rename(old)
        try:
            new.rename(dest)
        except OSError:
            old.rename(dest)
            raise
    return dest


def get(cache, ident, record, presets, wallpapers, modsdir):
    e = entry_of(cache, ident)
    have = read_json(record, {})
    folder = Path({"preset": presets, "wallpaper": wallpapers, "mod": modsdir}[e["kind"]])
    target = folder / (e["id"] + (str(e.get("ext")) if e["kind"] != "mod" else ""))
    # Never over a file of yours that happens to have the name.
    need(not target.exists() or have.get(ident, {}).get("file") == str(target), f"{target} is already there")
    dest = install_mod(e, folder) if e["kind"] == "mod" else fetch(e, folder)
    old = have.get(ident, {}).get("file")
    if old and old != str(dest) and os.path.isfile(old):
        os.unlink(old)
    have[ident] = {k: e[k] for k in ("kind", "name", "author", "version", "sha256", "permissions") if k in e} | {"file": str(dest)}
    write_json(record, have)
    out(ok=True, file=str(dest), installed=have)


def remove(record, ident):
    have = read_json(record, {})
    e = have.pop(ident, None)
    if e and os.path.isfile(e["file"]):
        os.unlink(e["file"])
    elif e and e["kind"] == "mod":
        shutil.rmtree(e["file"], ignore_errors=True)
    write_json(record, have)
    out(ok=True, installed=have)


def tally(issues):
    out = {}
    for i in issues:
        if ID.fullmatch(str(i.get("title"))) and "pull_request" not in i:
            out[i["title"]] = {"issue": int(i["number"]), "up": int(i["reactions"]["+1"]), "down": int(i["reactions"]["-1"])}
    return out


def login():
    """Who gh is signed in as here ("" for nobody), without asking GitHub."""
    try:
        return subprocess.run(["gh", "config", "get", "user", "-h", "github.com"], capture_output=True, text=True, timeout=5).stdout.strip()
    except (OSError, subprocess.TimeoutExpired):
        return ""


def ratings(cache, mine):
    try:
        with tempfile.TemporaryDirectory() as t:
            download(RATINGS, Path(t, "issues"), 4 << 20, lambda p: None)
            write_json(cache, tally(read_json(Path(t, "issues"), [])))
    except (Bad, OSError, ValueError, KeyError, TypeError):
        pass                                 # the Store works without them
    out(ok=True, ratings=read_json(cache, {}), mine=read_json(mine, False) or None, login=login())


def rate(cache, mine, ident, vote):
    """shortcut: a rating given on another computer isn't known here; GitHub keeps it once either way."""
    need(vote in ("+1", "-1", "0"), "not a rating")
    counts, yours = read_json(cache, {}), read_json(mine, {})
    at = f"repos/{REPO}/issues/{counts[ident]['issue']}/reactions"

    def gh(*args):
        try:
            p = subprocess.run(["gh", "api", *args], capture_output=True, text=True, timeout=30)
        except (OSError, subprocess.TimeoutExpired) as e:
            raise Bad(str(e))
        need(p.returncode == 0 or "HTTP 404" in p.stderr and "DELETE" in args, p.stderr.strip().split("\n")[0] or "GitHub didn't answer")
        return p.stdout

    def keep(key, by):
        counts[ident][key] = max(0, counts[ident][key] + by)
        write_json(mine, yours)
        write_json(cache, counts)
    side = {"+1": "up", "-1": "down"}
    if old := yours.get(ident):
        gh("-X", "DELETE", f"{at}/{int(old['reaction'])}")
        del yours[ident]
        keep(side[old["vote"]], -1)
    if vote != "0":
        yours[ident] = {"vote": vote, "reaction": int(json.loads(gh("-X", "POST", at, "-f", f"content={vote}"))["id"])}
        keep(side[vote], 1)
    out(ok=True, ratings=counts, mine=yours)


def self_test():
    def refuses(f, *a):
        try:
            f(*a)
        except (Bad, ValueError):
            return True
        return False
    with tempfile.TemporaryDirectory() as t:
        t = Path(t)
        png = b"\x89PNG" + b"0" * 40
        item = t / "repo/wallpapers/a"
        item.mkdir(parents=True)
        (item / "a.png").write_bytes(png)
        (item / "preview.jpg").write_bytes(b"\xff\xd8\xff0")
        m = {"id": "a", "kind": "wallpaper", "name": "A", "author": "B", "version": "1.0.0", "license": "CC0-1.0", "description": "C", "file": "a.png"}
        write_json(item / "store.json", m)
        e = build_item(t / "repo", item, "wallpaper")
        assert e["sha256"] == hashlib.sha256(png).hexdigest() and e["url"].endswith("/wallpapers/a/a.png")
        for broken in ({"id": "../a"}, {"file": "../a.png"}, {"name": "<b>"}, {"version": "1"}, {"url": "https://evil.example/a.png"}):
            write_json(item / "store.json", m | broken)
            assert refuses(build_item, t / "repo", item, "wallpaper"), broken

        preset = lambda **c: (write_json(t / "p", {"reefPreset": 1, "config": c}), t / "p")[1]
        check_preset(preset(look={"theme": "dark"}))
        for c in ({"apps": {}}, {"mods": {"enabled": ["x"]}}, {"look": {"font": "$(id)"}}, {"look": {"font": "a\"b"}}, {"bar": {"cays": ["mod:a.b/c"]}}):
            assert refuses(check_preset, preset(**c)), c
        assert refuses(check_https, "http://a.example/x") and refuses(check_https, "file:///etc/passwd")

        # Installing, from a server of our own: only what matches is kept, and removed again.
        import contextlib
        import functools
        import http.server
        import io
        import threading
        class Quiet(http.server.SimpleHTTPRequestHandler):
            def log_message(self, *a):
                pass
        srv = http.server.ThreadingHTTPServer(("127.0.0.1", 0), functools.partial(Quiet, directory=item))
        threading.Thread(target=srv.serve_forever, daemon=True).start()
        e["url"] = f"http://127.0.0.1:{srv.server_port}/a.png"
        cache, rec, walls = t / "index.json", t / "store.json", t / "walls"
        with contextlib.redirect_stdout(io.StringIO()) as said:
            write_json(item / "index.json", {"store": 1, "items": [e | {"preview": e["url"].replace("a.png", "preview.jpg")}, e | {"id": "b", "name": "<img>"}]})
            index(e["url"].replace("a.png", "index.json"), cache, rec)
            previews(cache, t / "pics", "wallpaper")
            answers = [json.loads(x) for x in said.getvalue().splitlines()]
            assert [i["id"] for i in answers[0]["items"]] == ["a"] and not answers[0]["offline"] and list(answers[1]["previews"]) == ["a"]
            index("http://127.0.0.1:1/index.json", cache, rec)
            assert json.loads(said.getvalue().splitlines()[-1])["offline"]
            write_json(cache, {"store": 1, "items": [e | {"sha256": "0" * 64}]})
            assert refuses(get, cache, "a", rec, t / "pre", walls, t / "mods") and not list(walls.iterdir())
            write_json(cache, {"store": 1, "items": [e]})
            get(cache, "a", rec, t / "pre", walls, t / "mods")
            assert (walls / "a.png").read_bytes() == png and read_json(rec)["a"]["version"] == "1.0.0"
            get(cache, "a", rec, t / "pre", walls, t / "mods")
            remove(rec, "a")
            assert not list(walls.iterdir()) and read_json(rec) == {}
            (walls / "a.png").write_text("mine")
            assert refuses(get, cache, "a", rec, t / "pre", walls, t / "mods") and (walls / "a.png").read_text() == "mine"

            # A mod: signed with a key of our own, refused once anything about it is changed.
            openssl = lambda *a: subprocess.run(["openssl", *a], capture_output=True, text=True, check=True).stdout
            key = openssl("genpkey", "-algorithm", "ed25519")
            (t / "key").write_text(key)
            (t / "pub").write_text(openssl("pkey", "-in", str(t / "key"), "-pubout"))
            mods.KEY = t / "pub"
            src = t / "repo/mods/dev.example.a"
            (src / ".git").mkdir(parents=True)
            (src / ".git/x").write_text("no")
            (src / "A.qml").write_text("import qs.sdk\nReefCay {}")
            (src / "preview.jpg").write_bytes(b"\xff\xd8\xff0")
            mm = {"id": "dev.example.a", "name": "A", "author": "B", "version": "1.0.0", "sdk": 1, "license": "MIT", "description": "C",
                  "provides": {"cays": [{"id": "a", "name": "A", "file": "A.qml"}]}}
            write_json(src / "mod.json", mm)
            def offer(key=key, **change):
                e = build_mod(t / "repo", src, item, key)
                e |= {"url": f"http://127.0.0.1:{srv.server_port}/mods/{e['id']}-{e['version']}.zip"} | change
                write_json(cache, {"store": 1, "items": [e]})
                return e
            install = lambda: get(cache, "dev.example.a", rec, t / "pre", walls, t / "mods")
            here = t / "mods/dev.example.a"
            assert offer()["sha256"] == offer()["sha256"] and shown(offer()) and not shown(offer(permissions={"network": ["<b>"]}))
            offer(key="")
            assert refuses(install) and not here.exists()
            offer(permissions={"notify": True})
            assert refuses(install) and not here.exists()
            offer()
            install()
            assert mods.signed(here) and not (here / ".git").exists() and read_json(rec)["dev.example.a"]["permissions"] == {}
            (here / "config.json").write_text("{}")
            write_json(src / "mod.json", mm | {"version": "1.1.0"})
            offer()
            install()
            assert read_json(here / "mod.json")["version"] == "1.1.0" and (here / "config.json").exists() and mods.signed(here)
            (here / "A.qml").write_text("Item {}")
            assert not mods.signed(here)
            for name in ("../evil", "config.json", "/etc/x"):
                with zipfile.ZipFile(item / "mods/bad.zip", "w") as z:
                    z.writestr(name, "x")
                bad = item / "mods/bad.zip"
                offer(url=f"http://127.0.0.1:{srv.server_port}/mods/bad.zip", size=bad.stat().st_size, sha256=sha256(bad))
                assert refuses(install) and read_json(here / "mod.json")["version"] == "1.1.0", name
            assert [p.name for p in here.parent.iterdir()] == ["dev.example.a"]
            remove(rec, "dev.example.a")
            assert not here.exists()
        srv.shutdown()
    issue = {"title": "dusk", "number": 3, "reactions": {"+1": 2, "-1": 1}}
    assert tally([issue, issue | {"title": "../x"}, issue | {"title": "pr", "pull_request": {}}]) == {"dusk": {"issue": 3, "up": 2, "down": 1}}
    with tempfile.TemporaryDirectory() as t:
        # A stand-in gh: every reaction it makes is number 7.
        Path(t, "gh").write_text(f"#!/bin/sh\necho \"$@\" >> {t}/said\necho '{{\"id\": 7}}'\n")
        Path(t, "gh").chmod(0o755)
        path, os.environ["PATH"] = os.environ["PATH"], t + ":" + os.environ["PATH"]
        write_json(Path(t, "c"), tally([issue]))
        with open(os.devnull, "w") as null, contextlib.redirect_stdout(null):
            for vote, up, down, mine in (("+1", 3, 1, "+1"), ("-1", 2, 2, "-1"), ("0", 2, 1, None)):
                rate(Path(t, "c"), Path(t, "m"), "dusk", vote)
                assert read_json(Path(t, "c")) == {"dusk": {"issue": 3, "up": up, "down": down}} and read_json(Path(t, "m")).get("dusk", {}).get("vote") == mine
        # Before a first rating, and with GitHub out of reach.
        real, globals()["RATINGS"] = RATINGS, "https://127.0.0.1:9/"
        with contextlib.redirect_stdout(io.StringIO()) as said:
            ratings(Path(t, "none"), Path(t, "none"))
        globals()["RATINGS"] = real
        assert json.loads(said.getvalue()) == {"ok": True, "ratings": {}, "mine": None, "login": "{\"id\": 7}"}
        os.environ["PATH"] = path
        assert Path(t, "said").read_text().count("DELETE") == 2
    print("store: ok")


def main(a):
    if a == ["--self-test"]:
        return self_test()
    commands = {"build": (build, 2, 3), "pack": (pack, 2), "index": (index, 3), "previews": (previews, 3), "get": (get, 6), "remove": (remove, 2),
                "ratings": (ratings, 2), "rate": (rate, 4),
                "fetch": (lambda cache, ident, folder: out(ok=True, file=str(fetch(entry_of(cache, ident), folder))), 3)}
    if not a or a[0] not in commands or len(a) - 1 not in commands[a[0]][1:]:
        sys.exit(__doc__)
    signal.signal(signal.SIGTERM, lambda *_: sys.exit(1))     # cancelled: the part file goes too
    if a[0] == "build":
        return build(*a[1:])
    if a[0] == "pack":
        try:
            m, look = pack(*a[1:])
        except (Bad, OSError, ValueError) as e:
            sys.exit(f"✗ {a[1]}\n  {e}")
        return print("\t".join([m["id"], m["version"], ", ".join(look)]))
    try:
        commands[a[0]][0](*a[1:])
    except urllib.error.URLError as e:
        out(ok=False, error=f"the Store can't be reached: {e.reason}")
    except (Bad, OSError, ValueError, KeyError) as e:
        out(ok=False, error=str(e))


if __name__ == "__main__":
    main(sys.argv[1:])
