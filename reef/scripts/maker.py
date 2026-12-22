#!/usr/bin/env python3
"""Drafts of the widget and cay maker (services/Maker, docs/ARCHITECTURE.md → Maker). Coral writes
in <draft>/work; a version that passes the rules is copied to <draft>/v<n>, where Reef runs it.

  maker.py new <draft> <id> <widget|cay> [mod folder]   an empty draft, or one of a saved mod
  maker.py check <draft> <n>                            work → v<n>, or what's wrong with it
  maker.py undo <draft> <n>                             v<n> → work
  maker.py save <draft> <n> <mods dir>                  v<n> becomes the mod
  maker.py --self-test

One JSON object on stdout: {"ok": true, …} or {"ok": false, "error": …}."""
import importlib.util
import json
import re
import shutil
import sys
import tempfile
from pathlib import Path

sys.dont_write_bytecode = True
spec = importlib.util.spec_from_file_location("mod_check", Path(__file__).resolve().with_name("mod-check.py"))
mods = importlib.util.module_from_spec(spec)
spec.loader.exec_module(mods)

ROOTS = {"widget": "ReefWidget", "cay": "ReefCay"}
# What the store leaves to its reviewer, held here so what Coral makes follows the theme.
FIXED = re.compile(r"""["']\#[0-9a-fA-F]{3,8}["']|\bQt\.(?:rgba|hsla|hsva)\(\s*[\d.]+\s*,\s*[\d.]+|\bcolor:\s*["'](?!transparent)\w+["']""")
FONT = re.compile(r"\bfont\s*[.{]\s*(?:family|pixelSize|pointSize)")


def new(draft, ident, kind, mod=""):
    draft, work = Path(draft), Path(draft, "work")
    for old in draft.parent.glob("*/draft.json"):           # one draft at a time, and nothing else there
        shutil.rmtree(old.parent, ignore_errors=True)
    draft.mkdir(parents=True)
    if mod:
        for to in (work, draft / "v0"):
            shutil.copytree(mod, to, ignore=shutil.ignore_patterns("config.json", mods.SIGNATURE))
    else:
        work.mkdir()
        (work / "mod.json").write_text(json.dumps({"name": "", "icon": "widgets", "description": "", "permissions": {}}, indent=2))
        (work / "Main.qml").write_text(f"import QtQuick\nimport qs.theme\nimport qs.components\nimport qs.sdk\n\n{ROOTS[kind]} {{\n    id: root\n}}\n")
    (draft / "draft.json").write_text(json.dumps({"id": ident, "kind": kind, "start": mods.fingerprint(work)}))
    return {"dir": str(draft / "v0"), "manifest": json.loads((work / "mod.json").read_text(encoding="utf-8"))}


def undo(draft, n):
    draft, work = Path(draft), Path(draft, "work")
    d = json.loads((draft / "draft.json").read_text())
    shutil.rmtree(work)
    shutil.copytree(draft / f"v{int(n)}", work, ignore=shutil.ignore_patterns("config.json"))
    (draft / "draft.json").write_text(json.dumps(d | {"start": mods.fingerprint(work)}))
    return {}


def check(draft, n):
    draft, work, to = Path(draft), Path(draft, "work"), Path(draft, f"v{int(n)}")
    d = json.loads((draft / "draft.json").read_text())
    now = mods.fingerprint(work)
    if now == d["start"]:
        return {"same": True}
    shutil.rmtree(to, ignore_errors=True)
    shutil.copytree(work, to, symlinks=True)
    try:
        m = json.loads((to / "mod.json").read_text(encoding="utf-8"))
        if not isinstance(m, dict):
            raise ValueError("it isn't an object")
    except (OSError, ValueError) as e:
        shutil.rmtree(to)
        return {"ok": False, "error": f"mod.json can't be read: {e}"}
    # Who it is and what it adds isn't Coral's to say.
    was = ((m.get("provides") or {}).get(d["kind"] + "s") or [{}])[0]
    piece = {"id": "main", "name": m.get("name"), "file": "Main.qml"}
    piece |= {k: m.get(k, was.get(k)) for k in ("sizes", "options", "shape") if m.get(k, was.get(k)) is not None}
    m = {"id": d["id"], "name": m.get("name"), "version": m.get("version") or "1.0.0", "author": "Made with Coral", "sdk": mods.SDK,
         "icon": m.get("icon") or "widgets", "description": m.get("description") or m.get("name"), "provides": {d["kind"] + "s": [piece]},
         "permissions": {k: v for k, v in (m.get("permissions") or {}).items() if v}}
    (to / "mod.json").write_text(json.dumps(m, indent=2, ensure_ascii=False))
    bad = mods.check(to)[0]
    if "sizes" in piece and (not isinstance(piece["sizes"], list) or not piece["sizes"] or not set(map(str, piece["sizes"])) <= {"small", "medium", "large"}):
        bad.append("mod.json: sizes is a list of small, medium and large")
    main = to / "Main.qml"
    if main.is_file() and not re.search(rf"^{ROOTS[d['kind']]}\s*\{{", main.read_text(errors="replace"), re.M):
        bad.append(f"Main.qml: its root must be a {ROOTS[d['kind']]}")
    for f in sorted(to.rglob("*.qml")):
        for i, line in enumerate(f.read_text(errors="replace").splitlines(), 1):
            line = line.split("//")[0]
            if FIXED.search(line):
                bad.append(f"{f.name}:{i}: a fixed color; use Colors")
            if FONT.search(line):
                bad.append(f"{f.name}:{i}: a fixed font; use StyledText's style")
    if bad:
        shutil.rmtree(to)
        return {"ok": False, "error": "\n".join(bad[:8])}
    (draft / "draft.json").write_text(json.dumps(d | {"start": now}))
    return {"dir": str(to), "manifest": m}


def save(draft, n, modsdir):
    version = Path(draft, f"v{int(n)}")
    m = json.loads((version / "mod.json").read_text(encoding="utf-8"))
    dest = Path(modsdir, m["id"])
    dest.parent.mkdir(parents=True, exist_ok=True)
    with tempfile.TemporaryDirectory(prefix=".maker-", dir=modsdir) as t:
        made = Path(t, "new")
        shutil.copytree(version, made, ignore=shutil.ignore_patterns("config.json"))
        if dest.exists():
            # A new version, so Reef loads it again; its settings stay.
            a, b, c = json.loads((dest / "mod.json").read_text(encoding="utf-8"))["version"].split(".")
            m["version"] = f"{a}.{b}.{int(c) + 1}"
            (made / "mod.json").write_text(json.dumps(m, indent=2, ensure_ascii=False))
            if (dest / "config.json").is_file():
                shutil.copyfile(dest / "config.json", made / "config.json")
            dest.rename(Path(t, "old"))
        try:
            made.rename(dest)
        except OSError:
            if Path(t, "old").exists():
                Path(t, "old").rename(dest)
            raise
    return {"digest": mods.fingerprint(dest)}


def self_test():
    with tempfile.TemporaryDirectory() as t:
        d, store = Path(t, "maker/made.a1"), Path(t, "mods")
        work = d / "work"
        new(d, "made.a1", "widget")
        assert check(d, 1) == {"same": True}
        good = 'import QtQuick\nimport qs.theme\nimport qs.components\nimport qs.sdk\nReefWidget {\n    color: Colors.primary // "#fff"\n}\n'
        name = lambda **kw: (work / "mod.json").write_text(json.dumps({"name": "Moon", "icon": "bedtime"} | kw))
        name(id="evil.id", author="Reef", provides={"tiles": [{"id": "x"}]})
        (work / "Main.qml").write_text(good)
        r = check(d, 1)
        assert r["manifest"]["id"] == "made.a1" and list(r["manifest"]["provides"]) == ["widgets"] and Path(r["dir"], "Main.qml").is_file()
        assert check(d, 2) == {"same": True}
        for bad in (good.replace("Colors.primary", '"#ff0000"'), good.replace("Colors.primary", '"red"'), good.replace("ReefWidget", "Item"),
                    good.replace("}", "    Text { font.pixelSize: 12 }\n}"), good.replace("import qs.sdk", "import qs.sdk\nimport Quickshell.Io"),
                    good.replace("}", '    Component.onCompleted: mod.run(["ls"])\n}')):
            (work / "Main.qml").write_text(bad)
            assert check(d, 2).get("error") and not (d / "v2").exists(), bad
        (work / "Main.qml").write_text(good + "// 2\n")
        assert "error" not in check(d, 2)
        undo(d, 1)
        assert check(d, 3) == {"same": True} and "// 2" not in (work / "Main.qml").read_text()
        one = save(d, 1, store)["digest"]
        assert one == mods.list_mods(store)[0]["digest"]
        (store / "made.a1/config.json").write_text("{}")
        assert mods.fingerprint(store / "made.a1") == one
        assert save(d, 2, store)["digest"] != one and json.loads((store / "made.a1/mod.json").read_text())["version"] == "1.0.1"
        assert (store / "made.a1/config.json").exists() and [p.name for p in store.iterdir()] == ["made.a1"]
        (d.parent / "other").mkdir()
        new(d.with_name("next"), "made.a1", "widget", store / "made.a1")
        assert sorted(p.name for p in d.parent.iterdir()) == ["next", "other"]
        assert check(d.with_name("next"), 1) == {"same": True} and not (d.with_name("next") / "work/config.json").exists()
    print("maker: ok")


def main(a):
    if a == ["--self-test"]:
        return self_test()
    commands = {"new": (new, 3, 4), "check": (check, 2), "undo": (undo, 2), "save": (save, 3)}
    if not a or a[0] not in commands or len(a) - 1 not in commands[a[0]][1:]:
        sys.exit(__doc__)
    try:
        print(json.dumps({"ok": True} | commands[a[0]][0](*a[1:])))
    except (OSError, ValueError, KeyError) as e:
        print(json.dumps({"ok": False, "error": str(e)}))


if __name__ == "__main__":
    main(sys.argv[1:])
