#!/usr/bin/env python3
"""Photos' helper (services/Photos): the library, thumbnails, and changes to real files.

  photos.py index [--videos] <folder>...       JSON: every picture (and video) under the folders,
                                               with its size, dimensions, date and camera, and the
                                               folder tree (albums); metadata is cached by mtime
  photos.py thumbs <size>                      reads paths on stdin, makes freedesktop thumbnails
                                               (large = 256, x-large = 512) in $XDG_CACHE_HOME/thumbnails,
                                               prints "done\\t<path>\\t<thumb>" or "fail\\t<path>"
  photos.py watch <folder>...                  prints "changed" after a burst of changes
  photos.py move <album> <file>...             moves files into an album (" (2)" on a clash),
                                               prints [[from, to], …]
  photos.py unmove '<json pairs>'              moves them back (to free names), prints the pairs
  photos.py mkdir <parent> <name>              makes an album, prints its path
  photos.py rename <folder> <name>             renames an album, prints [[from, to]]
  photos.py edit <in> <out> '<json ops>'       crops, straightens, rotates and flips with ffmpeg;
                                               <out> = <in> puts the original in the trash first

Nothing is ever written over: moves refuse existing names, writes go to a hidden
temporary file renamed into place. Standard library only (ffmpeg and ffprobe for pixels).
"""
import hashlib
import json
import os
import select
import shutil
import struct
import subprocess
import sys
import time
import urllib.parse
from concurrent.futures import ThreadPoolExecutor

IMAGES = {"jpg", "jpeg", "png", "gif", "webp", "bmp", "avif", "heic", "heif", "tif", "tiff", "jxl",
          "svg", "ico", "tga", "qoi", "jp2", "exr", "hdr", "psd", "xcf", "kra", "pcx", "jxr"}
# Camera RAW: Qt reads them through kimageformats (libraw); thumbnails come from the JPEG
# preview every camera embeds.
RAW = {"dng", "cr2", "cr3", "crw", "nef", "nrw", "arw", "srf", "sr2", "orf", "rw2", "raf", "pef", "srw", "x3f", "3fr", "iiq", "erf", "kdc", "mrw"}
IMAGES |= RAW
VIDEOS = {"mp4", "mkv", "webm", "mov", "avi", "m4v", "ogv", "3gp", "mts", "m2ts", "ts", "mpg", "mpeg", "wmv", "flv"}
CACHE = os.environ.get("XDG_CACHE_HOME") or os.path.expanduser("~/.cache")
META = os.path.join(CACHE, "reef", "photos-meta.json")
THUMBS = os.path.join(CACHE, "thumbnails")


def ext(name):
    return name.rsplit(".", 1)[-1].lower() if "." in name else ""


def uri(path):
    return "file://" + urllib.parse.quote(os.path.abspath(path))


def thumb_path(path, size="large"):
    return os.path.join(THUMBS, size, hashlib.md5(uri(path).encode()).hexdigest() + ".png")


# ── metadata ──────────────────────────────────────────────────────
def _exif(data):
    """TIFF-structured EXIF → {orientation, date, camera}."""
    out = {}
    if len(data) < 8:
        return out
    end = "<" if data[:2] == b"II" else ">"

    def u16(o):
        return struct.unpack_from(end + "H", data, o)[0]

    def u32(o):
        return struct.unpack_from(end + "I", data, o)[0]

    def ascii_at(count, off):
        raw = data[off:off + count] if count > 4 else b""
        return raw.split(b"\0")[0].decode(errors="replace").strip()

    def ifd(off, want):
        found = {}
        try:
            n = u16(off)
            for i in range(n):
                e = off + 2 + i * 12
                tag, typ, count = u16(e), u16(e + 2), u32(e + 4)
                if tag not in want:
                    continue
                if typ == 3:
                    found[tag] = u16(e + 8)
                elif typ == 4:
                    found[tag] = u32(e + 8)
                elif typ == 2:
                    found[tag] = ascii_at(count, u32(e + 8)) if count > 4 else data[e + 8:e + 8 + count].split(b"\0")[0].decode(errors="replace")
        except struct.error:
            pass
        return found

    try:
        top = ifd(u32(4), {0x0112, 0x010F, 0x0110, 0x8769, 0x0132})
    except struct.error:
        return out
    out["orientation"] = top.get(0x0112, 1)
    make, model = top.get(0x010F, ""), top.get(0x0110, "")
    out["camera"] = model if make and model.lower().startswith(make.split()[0].lower()) else " ".join(x for x in (make, model) if x)
    date = top.get(0x0132, "")
    if 0x8769 in top:
        sub = ifd(top[0x8769], {0x9003})
        date = sub.get(0x9003, date)
    if date:
        try:
            out["date"] = int(time.mktime(time.strptime(date[:19], "%Y:%m:%d %H:%M:%S")) * 1000)
        except (ValueError, OverflowError):
            pass
    return out


def _jpeg(f):
    meta = {}
    f.seek(2)
    while True:
        b = f.read(1)
        while b and b != b"\xff":
            b = f.read(1)
        while b == b"\xff":
            b = f.read(1)
        if not b:
            break
        marker = b[0]
        if marker in (0xD8, 0x01) or 0xD0 <= marker <= 0xD7:
            continue
        head = f.read(2)
        if len(head) < 2:
            break
        size = struct.unpack(">H", head)[0]
        if marker == 0xE1 and "w" not in meta:
            seg = f.read(size - 2)
            if seg[:6] == b"Exif\0\0":
                meta.update(_exif(seg[6:]))
            continue
        if 0xC0 <= marker <= 0xCF and marker not in (0xC4, 0xC8, 0xCC):
            seg = f.read(5)
            meta["h"], meta["w"] = struct.unpack(">HH", seg[1:5])
            break
        f.seek(size - 2, 1)
    return meta


def _probe(path):
    try:
        r = subprocess.run(["ffprobe", "-v", "error", "-select_streams", "v:0", "-show_entries",
                            "stream=width,height:stream_side_data=rotation:format=duration", "-of", "json", path],
                           capture_output=True, text=True, timeout=20)
        j = json.loads(r.stdout or "{}")
        s = (j.get("streams") or [{}])[0]
        out = {"w": s.get("width", 0), "h": s.get("height", 0)}
        rot = next((d.get("rotation") for d in s.get("side_data_list", []) if "rotation" in d), 0)
        if rot and abs(int(rot)) % 180 == 90:
            out["w"], out["h"] = out["h"], out["w"]
        dur = (j.get("format") or {}).get("duration")
        if dur:
            out["duration"] = round(float(dur))
        return out
    except (OSError, ValueError, subprocess.SubprocessError):
        return {}


def metadata(path, kind):
    meta = {}
    if kind == "image":
        try:
            with open(path, "rb") as f:
                head = f.read(32)
                if head[:2] == b"\xff\xd8":
                    meta = _jpeg(f)
                elif head[:8] == b"\x89PNG\r\n\x1a\n":
                    meta["w"], meta["h"] = struct.unpack(">II", head[16:24])
                elif head[:6] in (b"GIF87a", b"GIF89a"):
                    meta["w"], meta["h"] = struct.unpack("<HH", head[6:10])
                elif head[:2] == b"BM":
                    w, h = struct.unpack("<ii", head[18:26])
                    meta["w"], meta["h"] = w, abs(h)
                elif head[:4] == b"RIFF" and head[8:12] == b"WEBP":
                    f.seek(12)
                    chunk = f.read(30)
                    if chunk[:4] == b"VP8X":
                        meta["w"] = 1 + int.from_bytes(chunk[12:15], "little")
                        meta["h"] = 1 + int.from_bytes(chunk[15:18], "little")
                    elif chunk[:4] == b"VP8L":
                        bits = int.from_bytes(chunk[9:13], "little")
                        meta["w"], meta["h"] = (bits & 0x3FFF) + 1, ((bits >> 14) & 0x3FFF) + 1
                    elif chunk[:4] == b"VP8 ":
                        meta["w"], meta["h"] = (struct.unpack("<HH", chunk[14:18]))
                        meta["w"] &= 0x3FFF
                        meta["h"] &= 0x3FFF
        except (OSError, struct.error):
            pass
        if not meta.get("w") and ext(path) in RAW:
            prev = _raw_preview(path)
            if prev:
                import io
                f = io.BytesIO(prev)
                f.read(2)
                meta = _jpeg(f)
        if not meta.get("w"):
            meta.update(_probe(path))
        if meta.get("orientation", 1) in (5, 6, 7, 8):
            meta["w"], meta["h"] = meta.get("h", 0), meta.get("w", 0)
    else:
        meta = _probe(path)
    return meta


def index(roots, videos):
    try:
        with open(META) as f:
            cache = json.load(f)
    except (OSError, ValueError):
        cache = {}
    fresh = {}
    files = []
    seen = set()

    def tree(d, root):
        node = {"path": d, "name": os.path.basename(d) or d, "count": 0, "cover": "", "children": []}
        try:
            entries = sorted(os.scandir(d), key=lambda e: e.name.lower())
        except OSError:
            return node
        newest = 0
        for e in entries:
            if e.name.startswith("."):
                continue
            try:
                if e.is_dir(follow_symlinks=False):
                    node["children"].append(tree(e.path, root))
                    continue
                if not e.is_file():
                    continue
            except OSError:
                continue
            x = ext(e.name)
            kind = "image" if x in IMAGES else "video" if videos and x in VIDEOS else None
            if not kind or e.path in seen:
                continue
            seen.add(e.path)
            st = e.stat()
            key = f"{st.st_mtime_ns}:{st.st_size}"
            meta = cache.get(e.path)
            if not meta or meta.get("key") != key:
                meta = dict(metadata(e.path, kind), key=key)
            fresh[e.path] = meta
            t = thumb_path(e.path)
            try:
                has = os.stat(t).st_mtime >= st.st_mtime
            except OSError:
                has = False
            files.append({
                "path": e.path, "dir": d, "name": e.name, "kind": kind, "size": st.st_size,
                "mtime": int(st.st_mtime * 1000), "date": meta.get("date") or int(st.st_mtime * 1000),
                "w": meta.get("w") or 0, "h": meta.get("h") or 0, "camera": meta.get("camera", ""),
                "duration": meta.get("duration", 0), "thumb": t, "hasThumb": has,
            })
            node["count"] += 1
            if st.st_mtime > newest:
                newest = st.st_mtime
                node["cover"] = e.path
                node["coverThumb"] = t
        return node

    trees = [tree(os.path.abspath(r), r) for r in roots if os.path.isdir(r)]
    os.makedirs(os.path.dirname(META), exist_ok=True)
    tmp = META + ".part"
    with open(tmp, "w") as f:
        json.dump(fresh, f)
    os.replace(tmp, META)
    json.dump({"files": files, "folders": trees}, sys.stdout)


# ── thumbnails ────────────────────────────────────────────────────
TRANSPOSE = {2: "hflip", 3: "hflip,vflip", 4: "vflip", 5: "transpose=0", 6: "transpose=1", 7: "transpose=3", 8: "transpose=2"}


def _png_text(png, pairs):
    """Adds tEXt chunks after IHDR (Thumb::URI and Thumb::MTime, as the spec asks)."""
    import zlib
    chunks = b""
    for k, v in pairs:
        body = k.encode() + b"\0" + v.encode()
        chunks += struct.pack(">I", len(body)) + b"tEXt" + body + struct.pack(">I", zlib.crc32(b"tEXt" + body) & 0xFFFFFFFF)
    ihdr_end = 8 + 8 + 13 + 4
    return png[:ihdr_end] + chunks + png[ihdr_end:]


def make_thumb(path, size):
    px = 512 if size == "x-large" else 256
    out = thumb_path(path, size)
    try:
        st = os.stat(path)
    except OSError:
        return None
    try:
        if os.stat(out).st_mtime >= st.st_mtime:
            return out
    except OSError:
        pass
    kind = "video" if ext(path) in VIDEOS else "image"
    vf = f"scale={px}:{px}:force_original_aspect_ratio=decrease:flags=lanczos"
    cmd = ["ffmpeg", "-v", "error", "-nostdin"]
    if kind == "image":
        o = 1
        if path.lower().endswith((".jpg", ".jpeg")):
            try:
                with open(path, "rb") as f:
                    f.read(2)
                    o = _jpeg(f).get("orientation", 1)
            except OSError:
                pass
        if o in TRANSPOSE:
            vf = TRANSPOSE[o] + "," + vf
        cmd += ["-noautorotate"]
    else:
        cmd += ["-ss", "1"]
    src_data = None
    if ext(path) in RAW:
        src_data = _raw_preview(path)
        if not src_data:
            return None
        cmd = [c for c in cmd if c != "-noautorotate"]
    cmd += ["-i", "-" if src_data else path, "-frames:v", "1", "-vf", vf, "-f", "image2pipe", "-vcodec", "png", "-"]
    try:
        r = subprocess.run(cmd, input=src_data, capture_output=True, timeout=60)
        if (r.returncode != 0 or not r.stdout) and kind == "video":
            cmd[cmd.index("-ss") + 1] = "0"
            r = subprocess.run(cmd, capture_output=True, timeout=60)
    except (OSError, subprocess.SubprocessError):
        return None
    if r.returncode != 0 or not r.stdout.startswith(b"\x89PNG"):
        return None
    data = _png_text(r.stdout, [("Thumb::URI", uri(path)), ("Thumb::MTime", str(int(st.st_mtime)))])
    os.makedirs(os.path.dirname(out), mode=0o700, exist_ok=True)
    tmp = os.path.join(os.path.dirname(out), f".{os.getpid()}-{os.path.basename(out)}")
    with open(tmp, "wb") as f:
        f.write(data)
    os.replace(tmp, out)
    return out


def _jpeg_end(data, i):
    """Where the JPEG starting at `i` ends (after its EOI), walking its segments, or -1."""
    pos = i + 2
    n = len(data)
    while pos + 4 <= n:
        if data[pos] != 0xFF:
            return -1
        m = data[pos + 1]
        if m == 0xFF:
            pos += 1
            continue
        if 0xD0 <= m <= 0xD7 or m == 0x01:
            pos += 2
            continue
        if m == 0xD9:
            return pos + 2
        seg = int.from_bytes(data[pos + 2:pos + 4], "big")
        pos += 2 + seg
        if m == 0xDA:
            # Entropy-coded data: the next marker that isn't stuffing or a restart.
            while True:
                pos = data.find(b"\xff", pos)
                if pos < 0 or pos + 1 >= n:
                    return -1
                nb = data[pos + 1]
                if nb == 0x00 or 0xD0 <= nb <= 0xD7 or nb == 0xFF:
                    pos += 1 if nb == 0xFF else 2
                    continue
                break
    return -1


def _raw_preview(path):
    """The largest JPEG a RAW file embeds (its preview), or None."""
    try:
        with open(path, "rb") as f:
            data = f.read(96 * 1024 * 1024)
    except OSError:
        return None
    best = None
    i = 0
    while True:
        i = data.find(b"\xff\xd8\xff", i)
        if i < 0:
            break
        end = _jpeg_end(data, i)
        if end > 0:
            if best is None or end - i > best[1] - best[0]:
                best = (i, end)
            i = end          # past this one, so the thumbnail inside it isn't counted again
        else:
            i += 3
    if not best or best[1] - best[0] < 16 * 1024:
        return None
    return data[best[0]:best[1]]


def thumbs(size):
    pool = ThreadPoolExecutor(max_workers=max(1, min(4, (os.cpu_count() or 2) // 2)))
    pending = set()

    def job(p):
        t = make_thumb(p, size)
        line = f"done\t{p}\t{t}\n" if t else f"fail\t{p}\n"
        sys.stdout.write(line)
        sys.stdout.flush()
        pending.discard(p)

    for line in sys.stdin:
        p = line.rstrip("\n")
        if p and p not in pending:
            pending.add(p)
            pool.submit(job, p)
    pool.shutdown(wait=True)


# ── watching ──────────────────────────────────────────────────────
def watch(roots):
    import ctypes
    import ctypes.util
    libc = ctypes.CDLL(ctypes.util.find_library("c"), use_errno=True)
    fd = libc.inotify_init1(os.O_NONBLOCK | os.O_CLOEXEC)
    if fd < 0:
        return 1
    MASK = 0x8 | 0x40 | 0x80 | 0x100 | 0x200 | 0x400 | 0x800   # close_write, moved, create, delete, self
    IN_ISDIR = 0x40000000
    watches = {}

    def add(d):
        wd = libc.inotify_add_watch(fd, os.fsencode(d), MASK)
        if wd >= 0:
            watches[wd] = d

    for root in roots:
        for top, dirs, _ in os.walk(root):
            dirs[:] = [d for d in dirs if not d.startswith(".")]
            add(top)
    stdin = sys.stdin.fileno()
    due = 0.0
    while True:
        timeout = max(0.0, due - time.monotonic()) if due else None
        ready, _, _ = select.select([stdin, fd], [], [], timeout)
        if stdin in ready and not os.read(stdin, 4096):
            return 0
        if fd in ready:
            try:
                data = os.read(fd, 65536)
            except BlockingIOError:
                data = b""
            i = 0
            while i + 16 <= len(data):
                wd, mask, _, size = struct.unpack_from("iIII", data, i)
                name = data[i + 16:i + 16 + size].rstrip(b"\0").decode(errors="replace")
                i += 16 + size
                if name.startswith("."):
                    continue
                if mask & IN_ISDIR and mask & (0x100 | 0x80) and wd in watches:
                    add(os.path.join(watches[wd], name))
                if not due:
                    due = time.monotonic() + 0.5
        if due and time.monotonic() >= due:
            due = 0.0
            sys.stdout.write("changed\n")
            sys.stdout.flush()


# ── changes ───────────────────────────────────────────────────────
def free_name(folder, name):
    """name, or "name (2).ext", "name (3).ext"… whichever is free."""
    stem, dot, x = name.rpartition(".") if "." in name and not name.startswith(".") else (name, "", "")
    if not dot:
        stem = name
    n = 1
    cand = name
    while os.path.lexists(os.path.join(folder, cand)):
        n += 1
        cand = f"{stem} ({n}){dot}{x}"
    return os.path.join(folder, cand)


def _move(src, dst):
    """Moves a file without ever replacing one: a hard link fails if dst exists."""
    if os.path.lexists(dst):
        raise FileExistsError(dst)
    try:
        os.link(src, dst)
    except OSError as e:
        if e.errno == 17:          # EEXIST
            raise
        shutil.move(src, dst)      # another file system (or no hard links): copy, then remove
        return
    os.unlink(src)


def move(album, paths):
    out = []
    for p in paths:
        if os.path.dirname(os.path.abspath(p)) == os.path.abspath(album):
            continue
        dst = free_name(album, os.path.basename(p))
        try:
            _move(p, dst)
            out.append([p, dst])
        except OSError as e:
            sys.stderr.write(f"photos: couldn't move {p}: {e}\n")
    json.dump(out, sys.stdout)


def unmove(pairs):
    out = []
    for frm, to in pairs:
        back = free_name(os.path.dirname(frm), os.path.basename(frm))
        try:
            _move(to, back)
            out.append([to, back])
        except OSError as e:
            sys.stderr.write(f"photos: couldn't move {to} back: {e}\n")
    json.dump(out, sys.stdout)


def clean_name(name):
    name = name.strip().replace("/", "-")
    return name if name not in ("", ".", "..") and not name.startswith(".") else ""


def mkdir(parent, name):
    name = clean_name(name)
    if not name:
        return 1
    d = free_name(parent, name)
    os.makedirs(d)
    print(d)
    return 0


def rename(folder, name):
    name = clean_name(name)
    if not name:
        return 1
    folder = folder.rstrip("/")
    if name == os.path.basename(folder):
        json.dump([], sys.stdout)
        return 0
    dst = free_name(os.path.dirname(folder), name)
    os.rename(folder, dst)
    json.dump([[folder, dst]], sys.stdout)
    return 0


def edit(src, out, ops):
    """ops: { turns: 0..3 (90° clockwise), flip: bool, angle: degrees, crop: [x, y, w, h] (0..1 of the result) }"""
    vf = []
    o = 1
    if src.lower().endswith((".jpg", ".jpeg")):
        with open(src, "rb") as f:
            f.read(2)
            o = _jpeg(f).get("orientation", 1)
    if o in TRANSPOSE:
        vf.append(TRANSPOSE[o])
    turns = int(ops.get("turns", 0)) % 4
    vf += {1: ["transpose=1"], 2: ["hflip", "vflip"], 3: ["transpose=2"]}.get(turns, [])
    if ops.get("flip"):
        vf.append("hflip")
    angle = float(ops.get("angle", 0))
    if abs(angle) > 0.01:
        vf.append(f"rotate={angle}*PI/180:fillcolor=black@0")
    crop = ops.get("crop")
    if crop and crop != [0, 0, 1, 1]:
        x, y, w, h = crop
        vf.append(f"crop=trunc(iw*{w}):trunc(ih*{h}):trunc(iw*{x}):trunc(ih*{y})")
    folder = os.path.dirname(os.path.abspath(out))
    over = os.path.abspath(out) == os.path.abspath(src)
    if not over and os.path.lexists(out):
        out = free_name(folder, os.path.basename(out))
    tmp = os.path.join(folder, f".{os.getpid()}-edit.{ext(out) or 'png'}")
    cmd = ["ffmpeg", "-v", "error", "-nostdin", "-noautorotate", "-i", src, "-frames:v", "1", "-update", "1"]
    if vf:
        cmd += ["-vf", ",".join(vf)]
    if ext(out) in ("jpg", "jpeg"):
        cmd += ["-q:v", "2"]
    cmd += ["-y", tmp]
    r = subprocess.run(cmd, capture_output=True, text=True)
    if r.returncode != 0 or not os.path.exists(tmp):
        sys.stderr.write(r.stderr)
        try:
            os.unlink(tmp)
        except OSError:
            pass
        return 1
    if over:
        # The original goes to the trash (a copy of it), so Save over can be undone there.
        keep = os.path.join(CACHE, "reef", "photos-originals")
        os.makedirs(keep, exist_ok=True)
        copy = free_name(keep, os.path.basename(src))
        shutil.copy2(src, copy)
        subprocess.run(["gio", "trash", copy])
    os.replace(tmp, out)
    print(out)
    return 0


def main():
    a = sys.argv[1:]
    if not a:
        sys.stderr.write(__doc__)
        return 2
    cmd, args = a[0], a[1:]
    if cmd == "index":
        videos = "--videos" in args
        index([os.path.expanduser(x) for x in args if x != "--videos"], videos)
    elif cmd == "thumbs":
        thumbs(args[0] if args else "large")
    elif cmd == "watch":
        return watch([os.path.expanduser(x) for x in args if os.path.isdir(os.path.expanduser(x))])
    elif cmd == "move" and len(args) >= 2:
        move(args[0], args[1:])
    elif cmd == "unmove" and args:
        unmove(json.loads(args[0]))
    elif cmd == "mkdir" and len(args) == 2:
        return mkdir(args[0], args[1])
    elif cmd == "rename" and len(args) == 2:
        return rename(args[0], args[1])
    elif cmd == "edit" and len(args) == 3:
        return edit(args[0], args[1], json.loads(args[2]))
    else:
        sys.stderr.write(__doc__)
        return 2
    return 0


if __name__ == "__main__":
    sys.exit(main())
