#!/usr/bin/env python3
"""The rules a mod is held to (docs/SDK.md). One file, used in three places: Reef before it
loads a mod, `reef mod check|pack|publish`, and the store's workflow (nnullbyte/ReefStore).

  mod-check.py <mod folder>…       every rule; prints what's wrong, exits 1 if anything is
  mod-check.py --list <mods dir>   JSON for services/Mods: each mod's manifest, or its problem
  mod-check.py --digest <folder>   what the store signs: every file's sha256
  mod-check.py --self-test

A static scan can't prove QML safe (it can't be sandboxed). It catches mistakes and the plain
ways around the SDK; a person reviews the rest."""
import base64
import hashlib
import json
import os
import re
import subprocess
import sys
import tempfile
from pathlib import Path

SDK = 1
KEY = Path(__file__).resolve().parent.parent / "assets" / "store-key.pem"
SIGNATURE = "mod.sig"
OWN = {SIGNATURE, "config.json"}            # written on this computer, never part of the mod
ID = re.compile(r"[a-z0-9-]+(\.[a-z0-9-]+)+")
KINDS = ("widgets", "cays", "tiles")
FLAGS = ("notify", "open", "process")
IMPORTS = {"QtQuick", "QtQuick.Shapes", "QtQuick.Layouts", "qs.theme", "qs.components", "qs.sdk"}
CODE = {".qml", ".js"}
TEXT = CODE | {".json", ".md", ".txt", ".svg", ""}
BINARY = {".png": b"\x89PNG", ".jpg": b"\xff\xd8", ".jpeg": b"\xff\xd8", ".webp": b"RIFF", ".ogg": b"OggS", ".wav": b"RIFF"}
MAX_FILE, MAX_MOD = 2 << 20, 8 << 20
# Ways around ModContext, or into its private side.
BANNED = re.compile(r"\b(Process|XMLHttpRequest|WebSocket|openUrlExternally|createQmlObject|createComponent|setSource|eval|Function"
                    r"|constructor|__proto__|globalThis|manifest|_spawn|_proc|_refuse|_configFile|_stringsFile)\b|\b(?:mod|Qt)\s*\[|\\u")
STRING = re.compile(r'"(?:\\.|[^"\\\n])*"|\'(?:\\.|[^\'\\\n])*\'|`(?:\\.|[^`\\])*`')
COMMENT_OR_STRING = re.compile(STRING.pattern + r"|//[^\n]*|/\*.*?\*/", re.S)


def files_of(root):
    """Every file of the mod itself, as sorted relative paths."""
    out = []
    for base, dirs, names in os.walk(root):
        out += [Path(base, n).relative_to(root).as_posix() for n in names]
        out += [Path(base, d).relative_to(root).as_posix() for d in dirs if Path(base, d).is_symlink()]
    return sorted(f for f in out if f not in OWN)


def digest(root):
    return "".join(f"{hashlib.sha256(Path(root, f).read_bytes()).hexdigest()}  {f}\n" for f in files_of(root)).encode()


# What services/Mods compares with Config mods.made: a mod made here runs only as it was saved.
def fingerprint(root):
    return hashlib.sha256(digest(root)).hexdigest()


def signed(root):
    sig = Path(root, SIGNATURE)
    if not sig.is_file() or not KEY.is_file():
        return False
    try:
        with tempfile.TemporaryDirectory() as t:
            Path(t, "sig").write_bytes(base64.b64decode(sig.read_text(), validate=True))
            Path(t, "digest").write_bytes(digest(root))
            return subprocess.run(["openssl", "pkeyutl", "-verify", "-pubin", "-inkey", str(KEY), "-rawin",
                                   "-in", f"{t}/digest", "-sigfile", f"{t}/sig"], capture_output=True).returncode == 0
    except (OSError, ValueError):
        return False


def plain(v, limit=80):
    return isinstance(v, str) and 0 < len(v) <= limit and not re.search(r"[<>\x00-\x1f]", v)


def manifest_problems(m, root):
    """What stops Reef from loading it at all."""
    if not isinstance(m, dict):
        return ["mod.json isn't an object"]
    bad = []
    if not isinstance(m.get("id"), str) or not ID.fullmatch(m["id"]):
        bad.append("id must be reverse-DNS, like dev.example.tea-timer")
    if m.get("sdk") != SDK:
        bad.append(f"made for SDK {m.get('sdk')}; this Reef has SDK {SDK}")
    bad += [f"{k} is missing, too long or has < or >" for k in ("name", "author") if not plain(m.get(k))]
    if "description" in m and not plain(m["description"], 300):
        bad.append("description is too long or has < or >")
    if not re.fullmatch(r"\d+\.\d+\.\d+", str(m.get("version"))):
        bad.append("version must be like 1.0.0")
    if not re.fullmatch(r"[a-z0-9_]+", str(m.get("icon", "extension"))):
        bad.append("icon must be a Material Symbols name")

    provides = m.get("provides") if isinstance(m.get("provides"), dict) else {}
    pieces = [(k, p) for k in KINDS for p in (provides.get(k) or [])]
    if not pieces:
        bad.append("provides no widgets, cays or tiles")
    seen = set()
    for kind, p in pieces:
        if not isinstance(p, dict) or not re.fullmatch(r"[a-z0-9-]+", str(p.get("id"))) or not plain(p.get("name")):
            bad.append(f"every one of {kind} needs an id and a name")
            continue
        if (kind, p["id"]) in seen:
            bad.append(f"two {kind} are called {p['id']}")
        seen.add((kind, p["id"]))
        f = str(p.get("file"))
        if not re.fullmatch(r"[\w-]+(/[\w-]+)*\.qml", f) or not Path(root, f).is_file():
            bad.append(f"{kind} {p['id']}: no file {f}")
        if not isinstance(p.get("options", []), list) or not all(isinstance(o, dict) and plain(o.get("key")) and plain(o.get("label")) for o in p.get("options", [])):
            bad.append(f"{kind} {p['id']}: options need a key and a label")
        elif any(not isinstance(c, dict) or not isinstance(c.get("value"), str) or not plain(c.get("label")) for o in p.get("options", []) for c in o.get("choices", [])):
            bad.append(f"{kind} {p['id']}: choices need a value (text) and a label")

    return bad + permission_problems(m.get("permissions", {}))


def permission_problems(perms):
    if not isinstance(perms, dict):
        return ["permissions isn't an object"]
    bad = []
    for k, v in perms.items():
        if k == "network":
            if not isinstance(v, list) or not v or not all(isinstance(h, str) and re.fullmatch(r"[a-z0-9-]+(\.[a-z0-9-]+)+", h) for h in v):
                bad.append("network must list the hosts it reaches")
        elif k not in FLAGS or not isinstance(v, bool):
            bad.append(f"unknown permission {k}")
    return bad


def read_manifest(root):
    """(manifest, problems)"""
    try:
        m = json.loads(Path(root, "mod.json").read_text(encoding="utf-8"))
    except (OSError, ValueError) as e:
        return {}, [f"mod.json can't be read: {e}"]
    return m, manifest_problems(m, root)


def scan_code(name, src, hosts):
    """(problems, permissions used) of one QML or JS file."""
    bad, used = [], set()
    line = lambda at: f"{name}:{src.count(chr(10), 0, at) + 1}"
    # Same length, so positions still give the line: comments out, strings emptied. A template
    # string stays: it can hold code.
    code = COMMENT_OR_STRING.sub(lambda s: s[0] if s[0][0] == "`" else re.sub(r"[^\n]", " ", s[0]), src)
    for i in re.finditer(r"^[ \t]*(?:\.import|import)\b([^\n;]*)", code, re.M):
        what = src[i.start(1):i.end(1)].split(" as ")[0].strip()
        local = re.fullmatch(r"""["'](\.?/?[\w-]+(?:/[\w-]+)*(?:\.js)?)["']""", what)
        if what.split(" ")[0] not in IMPORTS and not local:
            bad.append(f"{line(i.start(1))}: imports {what}, which isn't part of the SDK")
    for b in BANNED.finditer(code):
        bad.append(f"{line(b.start())}: uses {b[0]}, which goes around the SDK")
    for u in re.finditer(r"\bmod\s*\??\.\s*(run|fetch|notify|open)\b", code):
        used.add({"run": "process", "fetch": "network"}.get(u[1], u[1]))
    for s in COMMENT_OR_STRING.finditer(src):
        if s[0][0] == "/":
            continue
        for url in re.finditer(r"\b([a-z][a-z0-9+.-]*):/{0,2}([^/\"'`?#\s]*)", s[0]):
            if url[1] in ("http", "https", "file", "qrc", "qs", "data", "ftp") and "open" not in used and not any(url[2] == h or url[2].endswith("." + h) for h in hosts):
                bad.append(f"{line(s.start())}: reaches {url[0]}, which its permissions don't name")
        if len(s[0]) > 400 and not re.search(r"\s", s[0]):
            bad.append(f"{line(s.start())}: a long string without spaces (hidden code?)")
    if any(len(l) > 1000 for l in src.splitlines()):
        bad.append(f"{name}: lines over 1000 characters (minified?)")
    return bad, used


def check(root):
    """(problems, what a person should look at)"""
    root = Path(root)
    m, bad = read_manifest(root)
    if not m:
        return bad, []
    perms = m.get("permissions") if isinstance(m.get("permissions"), dict) else {}
    hosts = perms.get("network") if isinstance(perms.get("network"), list) else []
    used, total = set(), 0
    for f in files_of(root):
        p = root / f
        if p.is_symlink() or not p.is_file():
            bad.append(f"{f}: links aren't allowed")
            continue
        size, ext = p.stat().st_size, p.suffix.lower()
        total += size
        if size > MAX_FILE:
            bad.append(f"{f}: over {MAX_FILE >> 20} MB")
            continue
        if any(part.startswith(".") for part in Path(f).parts) or ext not in TEXT | BINARY.keys():
            bad.append(f"{f}: not a kind of file a mod may have")
            continue
        data = p.read_bytes()
        if ext in BINARY:
            if not data.startswith(BINARY[ext]):
                bad.append(f"{f}: isn't really a {ext[1:]} file")
            continue
        try:
            text = data.decode("utf-8")
        except UnicodeDecodeError:
            text = "\0"
        if "\0" in text:
            bad.append(f"{f}: binary data in a text file")
        elif ext in CODE:
            b, u = scan_code(f, text, hosts)
            bad += b
            used |= u
    if total > MAX_MOD:
        bad.append(f"over {MAX_MOD >> 20} MB in all")
    declared = {k for k, v in perms.items() if v}
    bad += [f"uses mod.{ {'process': 'run', 'network': 'fetch'}.get(p, p) } without the {p} permission" for p in sorted(used - declared)]
    bad += [f"asks for the {p} permission but never uses it" for p in sorted(declared - used)]
    return bad, [f"asks for {p}" for p in ("process", "network") if p in declared]


def list_mods(folder):
    out = []
    for d in sorted(Path(folder).iterdir()) if Path(folder).is_dir() else []:
        if not (d / "mod.json").is_file():
            continue
        m, bad = read_manifest(d)
        if not bad and m["id"] != d.name:
            bad = [f"its folder must be called {m['id']}"]
        out.append({"id": d.name, "dir": str(d), "manifest": m if not bad else {}, "problem": bad[0] if bad else "", "signed": not bad and signed(d),
                    "digest": "" if bad else fingerprint(d)})
    return out


def self_test():
    bad = lambda src, hosts=(): scan_code("a.qml", src, hosts)[0]
    assert not bad('import QtQuick\nimport qs.sdk\nimport "parts"\n// Process\nText { text: "Process: done" }')
    assert bad("import Quickshell.Io") and bad("import qs.services") and bad('import "../other"') and bad('import "https://x.y"')
    assert bad("Item { Process {} }")[0].startswith("a.qml:1") and bad('x: Qt["open"]') and bad("x: `${eval(1)}`") and bad("x: mod._spawn([])")
    assert bad('Image { source: "https://a.example/x.png" }') and not bad('Image { source: "https://a.example/x.png" }', ["a.example"])
    assert bad('Image { source: "https://evil-a.example/x" }', ["a.example"])
    assert scan_code("a.qml", "x: mod.run([]); y: mod?.fetch()", [])[1] == {"process", "network"}
    with tempfile.TemporaryDirectory() as t:
        root = Path(t, "dev.example.a")
        root.mkdir()
        m = {"id": "dev.example.a", "name": "A", "author": "B", "version": "1.0.0", "sdk": 1, "provides": {"cays": [{"id": "a", "name": "A", "file": "A.qml"}]}}
        write = lambda **kw: Path(root, "mod.json").write_text(json.dumps(m | kw))
        Path(root, "A.qml").write_text("import qs.sdk\nReefCay {}")
        write()
        assert check(root) == ([], []) and list_mods(t)[0]["problem"] == "" and not list_mods(t)[0]["signed"]
        write(permissions={"notify": True})
        assert "never uses" in check(root)[0][0]
        for broken in ({"id": "../a"}, {"sdk": 2}, {"name": "<img src=x>"}, {"provides": {"cays": [{"id": "a", "name": "A", "file": "../A.qml"}]}}):
            write(**broken)
            assert list_mods(t)[0]["problem"], broken
        write()
        before = digest(root)
        Path(root, "config.json").write_text("{}")
        assert digest(root) == before
        Path(root, "x.png").write_bytes(b"MZ")
        assert digest(root) != before and "really" in check(root)[0][0]
    print("mod-check: ok")


def main(a):
    if a == ["--self-test"]:
        return self_test()
    if len(a) == 2 and a[0] == "--list":
        return print(json.dumps({"ok": True, "mods": list_mods(a[1])}))
    if len(a) == 2 and a[0] == "--digest":
        return sys.stdout.buffer.write(digest(a[1]))
    if not a or a[0].startswith("-"):
        sys.exit(__doc__)
    failed = False
    for root in a:
        bad, look = check(root)
        failed = failed or bool(bad)
        print(f"{root}: {'refused' if bad else 'ok'}")
        for b in bad:
            print(f"  ✗ {b}")
        for l in look:
            print(f"  ! {l}: needs a person's review")
    sys.exit(1 if failed else 0)


if __name__ == "__main__":
    main(sys.argv[1:])
