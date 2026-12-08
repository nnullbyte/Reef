#!/usr/bin/env python3
"""Reef's notes helper (the Notes app; services/Notes.qml). Python's standard library only.

It only reads the notes folder: Reef adds no files and no metadata to it (it may be an
Obsidian vault). Hidden folders and files (.obsidian, .trash, .git) are skipped.

Usage:
    notes.py index ROOT          JSON: { "notes": [{ path, name, folder, mtime (ms), line }],
                                         "folders": [first-level folder names] }
    notes.py search ROOT QUERY   JSON: { path: the first matching line } (case is ignored)
    notes.py watch ROOT          prints "changed" (at most every 300 ms) whenever a note or
                                 folder changes; exits when stdin closes
`path` is relative to ROOT; `line` is the note's first line of text (not its title).
"""
import ctypes
import ctypes.util
import json
import os
import select
import struct
import sys
import time

HEAD = 4096            # how much of each note `index` reads
BIG = 4 * 1024 * 1024  # notes larger than this aren't searched


def notes(root):
    for top, dirs, files in os.walk(root):
        dirs[:] = sorted(d for d in dirs if not d.startswith("."))
        for f in files:
            if not f.startswith(".") and f.lower().endswith(".md"):
                yield os.path.join(top, f)


def first_line(path, stem):
    try:
        with open(path, encoding="utf-8", errors="replace") as f:
            text = f.read(HEAD)
    except OSError:
        return ""
    lines = text.splitlines()
    # YAML front matter (Obsidian's properties) isn't text.
    if lines and lines[0].strip() == "---":
        for i in range(1, len(lines)):
            if lines[i].strip() in ("---", "..."):
                lines = lines[i + 1:]
                break
    for line in lines:
        s = line.strip()
        if not s:
            continue
        bare = s.lstrip("#").strip()
        if s.startswith("#") and bare.lower() == stem.lower():
            continue        # the title again
        for mark in ("- [ ] ", "- [x] ", "- [X] ", "* ", "- ", "+ ", "> "):
            if bare.startswith(mark):
                bare = bare[len(mark):]
                break
        return bare[:200]
    return ""


def index(root):
    out, folders = [], set()
    for path in notes(root):
        rel = os.path.relpath(path, root)
        try:
            st = os.stat(path)
        except OSError:
            continue
        parts = rel.split(os.sep)
        stem = parts[-1][:-3]
        out.append({
            "path": rel,
            "name": stem,
            "folder": parts[0] if len(parts) > 1 else "",
            "mtime": int(st.st_mtime * 1000),
            "line": first_line(path, stem),
        })
    try:
        for d in os.listdir(root):
            if not d.startswith(".") and os.path.isdir(os.path.join(root, d)):
                folders.add(d)
    except OSError:
        pass
    json.dump({"notes": out, "folders": sorted(folders, key=str.lower)}, sys.stdout)


def search(root, query):
    q = query.casefold()
    hits = {}
    for path in notes(root):
        try:
            if os.path.getsize(path) > BIG:
                continue
            with open(path, encoding="utf-8", errors="replace") as f:
                for line in f:
                    i = line.casefold().find(q)
                    if i >= 0:
                        s = line.strip()
                        j = s.casefold().find(q)
                        start = max(0, j - 40)
                        hits[os.path.relpath(path, root)] = ("…" if start else "") + s[start:start + 140]
                        break
        except OSError:
            continue
    json.dump(hits, sys.stdout)


def watch(root):
    libc = ctypes.CDLL(ctypes.util.find_library("c"), use_errno=True)
    fd = libc.inotify_init1(os.O_NONBLOCK | os.O_CLOEXEC)
    if fd < 0:
        return 1
    MASK = 0x2 | 0x8 | 0x40 | 0x80 | 0x100 | 0x200 | 0x400 | 0x800   # modify, close_write, moved, create, delete, self
    IN_ISDIR = 0x40000000
    watches = {}

    def add(d):
        wd = libc.inotify_add_watch(fd, os.fsencode(d), MASK)
        if wd >= 0:
            watches[wd] = d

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
                    continue    # hidden files, and atomic writes' temporary files
                if mask & IN_ISDIR and mask & (0x100 | 0x80) and wd in watches:
                    add(os.path.join(watches[wd], name))
                if not due:
                    due = time.monotonic() + 0.3
        if due and time.monotonic() >= due:
            due = 0.0
            sys.stdout.write("changed\n")
            sys.stdout.flush()


def main():
    if len(sys.argv) < 3 or sys.argv[1] not in ("index", "search", "watch"):
        sys.stderr.write(__doc__)
        return 2
    root = os.path.expanduser(sys.argv[2])
    if not os.path.isdir(root):
        sys.stderr.write(f"notes: no folder {root}\n")
        return 1
    if sys.argv[1] == "index":
        index(root)
    elif sys.argv[1] == "search":
        search(root, sys.argv[3] if len(sys.argv) > 3 else "")
    else:
        return watch(root)
    return 0


if __name__ == "__main__":
    sys.exit(main())
