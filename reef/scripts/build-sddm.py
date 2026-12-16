#!/usr/bin/env python3
"""Build Reef's SDDM theme (the login screen) from the lock screen's own QML.

    python3 reef/scripts/build-sddm.py OUT

SDDM runs a theme's QML in its own greeter, without Quickshell, so the theme is the lock
screen (reef/modules/lock/LockSurface.qml and everything it uses) copied into OUT with:

  * the shims in sddm/shims/ in place of the files they're named after: Quickshell's few
    types the lock screen uses (Singleton, SystemClock, FileView, IconImage, shellPath), and
    the services that need a session (Lock logs in through SDDM, Keyboard and Session ask
    SDDM, Config reads what Reef exported to theme.conf.user, Media has nothing playing…);
  * `import qs.x` and `import Quickshell[.Io|.Widgets]` turned into relative folder imports,
    and a qmldir in each folder (SDDM has no `qs` module path);
  * services/defaults.js: Config.qml's defaults as a JS object, for the shimmed Config;
  * services/embedded.js: the text files read with FileView (the Reef mark);
  * services/translations.js: reef/i18n/<code>.json cut to the strings the login screen's
    QML uses, for the shimmed I18n (the language comes from the exported region.language);
  * the fonts, the password's typing sounds, and sddm/Main.qml, metadata.desktop and theme.conf at the top.

Only what LockSurface reaches is copied; a type it reaches that needs Quickshell and has no
shim stops the build with its name. Test the result with
    sddm-greeter-qt6 --test-mode --theme OUT
"""
import json
import os
import re
import shutil
import sys

REPO = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
SHELL = os.path.join(REPO, "reef")
SDDM = os.path.join(REPO, "sddm")
SHIMS = os.path.join(SDDM, "shims")

# Where the closure starts. The side windows load their tiles by path, so they're all in.
ROOTS = ["modules/lock/LockSurface.qml"] + [
    "modules/lock/tiles/" + f for f in sorted(os.listdir(os.path.join(SHELL, "modules/lock/tiles"))) if f.endswith(".qml")
]
# Quickshell modules the shims stand in for (folders under sddm/shims/Quickshell).
# Written below rather than copied.
GENERATED = {"services/defaults.js", "services/embedded.js", "services/translations.js"}
QS_MODULES = {"Quickshell": "Quickshell", "Quickshell.Io": "Quickshell/Io", "Quickshell.Widgets": "Quickshell/Widgets"}


def source(rel):
    """The file for a path under reef/: its shim when there is one."""
    shim = os.path.join(SHIMS, rel)
    return shim if os.path.exists(shim) else os.path.join(SHELL, rel)


def exists(rel):
    return os.path.exists(os.path.join(SHIMS, rel)) or os.path.exists(os.path.join(SHELL, rel))


def strip(code):
    """QML/JS without comments and string contents (so words in them aren't types)."""
    out, i, n = [], 0, len(code)
    while i < n:
        c = code[i]
        if code.startswith("//", i):
            j = code.find("\n", i)
            i = n if j < 0 else j
        elif code.startswith("/*", i):
            j = code.find("*/", i + 2)
            i = n if j < 0 else j + 2
        elif c in "\"'`":
            j = i + 1
            while j < n and code[j] != c:
                j += 2 if code[j] == "\\" else 1
            out.append(c + c)
            i = j + 1
        else:
            out.append(c)
            i += 1
    return "".join(out)


def folder_types(folder):
    """{ TypeName: rel path } for the .qml files in a folder under reef/ (shims included)."""
    names = {}
    for base in (SHELL, SHIMS):
        d = os.path.join(base, folder)
        if os.path.isdir(d):
            for f in os.listdir(d):
                if f.endswith(".qml") and f[0].isupper():
                    names[f[:-4]] = os.path.join(folder, f) if folder else f
    return names


def folder_types_at(path):
    """Type names of the .qml files in an absolute folder."""
    return [f[:-4] for f in os.listdir(path) if f.endswith(".qml") and f[0].isupper()] if os.path.isdir(path) else []


# Types of the real Quickshell modules a shimmed module may lack (the shim has only some).
IO_TYPES = {"Quickshell.Io": {"Process", "StdioCollector", "SplitParser", "IpcHandler", "Socket", "SocketServer", "FileView", "JsonAdapter"}}


def imports(code):
    return re.findall(r"^import\s+(\S+)(?:\s+as\s+\w+)?\s*$", code, re.M)


def closure():
    seen, todo, scripts = set(), list(ROOTS), set()
    while todo:
        rel = todo.pop()
        if rel in seen:
            continue
        seen.add(rel)
        code = open(source(rel), encoding="utf-8").read()
        folder = os.path.dirname(rel)
        visible = dict(folder_types(folder))
        for imp in imports(code):
            if imp.startswith("qs."):
                visible.update(folder_types(imp[3:].replace(".", "/")))
            elif imp.startswith('"') and imp.endswith('.js"'):
                scripts.add(os.path.normpath(os.path.join(folder, imp.strip('"'))))
            elif imp.startswith("Quickshell") and imp not in QS_MODULES:
                sys.exit(f"build-sddm: {rel} imports {imp}, which has no shim in sddm/shims")
            elif imp in QS_MODULES and imp != "Quickshell":
                # The shim stands in for only some of the module's types (Quickshell.Io: FileView).
                have = set(folder_types_at(os.path.join(SHIMS, QS_MODULES[imp])))
                for t in set(re.findall(r"\b([A-Z][A-Za-z0-9_]*)\s*\{", strip(code))):
                    if t in IO_TYPES.get(imp, ()) and t not in have:
                        sys.exit(f"build-sddm: {rel} uses {t} from {imp}, which the login screen can't run "
                                 f"(give it a shim in sddm/shims/{rel})")
        for word in set(re.findall(r"\b([A-Z][A-Za-z0-9_]*)\b", strip(code))):
            if word in visible and visible[word] != rel:
                todo.append(visible[word])
        # Loaders by path: "tiles/X.qml" beside the file.
        for path in re.findall(r'"([\w/]+\.qml)"', code):
            p = os.path.normpath(os.path.join(folder, path))
            if exists(p):
                todo.append(p)
    return seen, scripts


def rewrite(rel, code):
    depth = rel.count("/")
    up = "../" * depth            # from the file's folder to OUT/reef
    def repl(m):
        imp = m.group(1)
        if imp.startswith("qs."):
            return f'import "{up}{imp[3:].replace(".", "/")}"'
        if imp in QS_MODULES:
            return f'import "{up}../{QS_MODULES[imp]}"'
        return m.group(0)
    code = re.sub(r"^import\s+(qs\.[\w.]+|Quickshell[\w.]*)\s*$", repl, code, flags=re.M)
    # QsWindow (a window's text scale in Settings) has no window here.
    return code.replace("QsWindow.window", "null")


# ── Config.qml's defaults ───────────────────────────────────────────
def config_defaults():
    code = open(os.path.join(SHELL, "services/Config.qml"), encoding="utf-8").read()
    start = code.index("JsonAdapter {")
    lines = code[start:].split("\n")[1:]

    def nocomment(line):
        out, quote = [], None
        for i, c in enumerate(line):
            if quote:
                if c == quote and line[i - 1] != "\\":
                    quote = None
            elif c in "\"'":
                quote = c
            elif line.startswith("//", i):
                break
            out.append(c)
        return "".join(out).rstrip()

    def balance(s):
        return sum(s.count(c) for c in "([{") - sum(s.count(c) for c in ")]}")

    out, depth, i = ["{"], 1, 0
    while i < len(lines) and depth > 0:
        line = nocomment(lines[i]).strip()
        i += 1
        m = re.match(r"property\s+JsonObject\s+(\w+)\s*:\s*JsonObject\s*\{$", line)
        if m:
            out.append(f"{m.group(1)}: {{")
            depth += 1
            continue
        m = re.match(r"property\s+\S+\s+(\w+)\s*:\s*(.*)$", line)
        if m:
            name, value = m.group(1), m.group(2)
            while balance(value) > 0 and i < len(lines):
                value += " " + nocomment(lines[i]).strip()
                i += 1
            out.append(f"{name}: {value},")
            continue
        if line == "}":
            depth -= 1
            out.append("}," if depth > 0 else "}")
    return ".pragma library\n\n// GENERATED by reef/scripts/build-sddm.py from reef/services/Config.qml.\nvar options = " + "\n".join(out) + ";\n"


def main():
    if len(sys.argv) != 2:
        sys.exit(__doc__.strip().split("\n\n")[1])
    out = os.path.abspath(sys.argv[1])
    os.makedirs(out, exist_ok=True)
    for d in ("reef", "Quickshell"):
        shutil.rmtree(os.path.join(out, d), ignore_errors=True)

    files, scripts = closure()
    embedded = {}
    for rel in sorted(files):
        code = open(source(rel), encoding="utf-8").read()
        for path in re.findall(r'shellPath\("([^"]+\.svg)"\)', code):
            embedded[path] = open(os.path.join(SHELL, path), encoding="utf-8").read()
        dest = os.path.join(out, "reef", rel)
        os.makedirs(os.path.dirname(dest), exist_ok=True)
        with open(dest, "w", encoding="utf-8") as f:
            f.write(rewrite(rel, code))
    for rel in sorted(scripts - GENERATED):
        dest = os.path.join(out, "reef", rel)
        os.makedirs(os.path.dirname(dest), exist_ok=True)
        shutil.copyfile(source(rel), dest)

    # A qmldir per folder: SDDM imports them as folders, singletons need declaring.
    for folder, _, names in os.walk(os.path.join(out, "reef")):
        qml = sorted(n for n in names if n.endswith(".qml") and n[0].isupper())
        if not qml:
            continue
        lines = []
        for n in qml:
            single = "pragma Singleton" in open(os.path.join(folder, n), encoding="utf-8").read()
            lines.append(f"{'singleton ' if single else ''}{n[:-4]} 1.0 {n}")
        with open(os.path.join(folder, "qmldir"), "w") as f:
            f.write("\n".join(lines) + "\n")

    shutil.copytree(os.path.join(SHIMS, "Quickshell"), os.path.join(out, "Quickshell"))
    services = os.path.join(out, "reef", "services")
    with open(os.path.join(services, "defaults.js"), "w", encoding="utf-8") as f:
        f.write(config_defaults())
    with open(os.path.join(services, "embedded.js"), "w", encoding="utf-8") as f:
        f.write(".pragma library\n\n// GENERATED by reef/scripts/build-sddm.py: files the lock screen reads with FileView.\n"
                "var files = " + json.dumps(embedded) + ";\n")

    with open(os.path.join(services, "translations.js"), "w", encoding="utf-8") as f:
        f.write(translations([os.path.join(out, "reef", rel) for rel in files]))

    shutil.copytree(os.path.join(SHELL, "assets/fonts"), os.path.join(out, "reef/assets/fonts"))
    # The password's typing ticks (services/Sounds, the shim plays them with QtMultimedia).
    if "services/Sounds.qml" in files:
        os.makedirs(os.path.join(out, "reef/assets/sounds"), exist_ok=True)
        for f in sorted(os.listdir(os.path.join(SHELL, "assets/sounds"))):
            if f.startswith("keystroke"):
                shutil.copyfile(os.path.join(SHELL, "assets/sounds", f), os.path.join(out, "reef/assets/sounds", f))
    for f in ("Main.qml", "metadata.desktop", "theme.conf"):
        shutil.copyfile(os.path.join(SDDM, f), os.path.join(out, f))
    print(f"build-sddm: {len(files)} QML files → {out}")


def translations(paths):
    """Each language file cut to the keys these QML files use (I18n.tr/trc/trn/date)."""
    sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
    import i18n
    keys = set()
    for path in paths:
        src = open(path, encoding="utf-8").read()
        for m in i18n.TR.finditer(src):
            keys.add(json.loads('"' + m.group(1) + '"'))
        for m in i18n.TRN.finditer(src):
            keys.add(json.loads('"' + m.group(1) + '"'))
        for m in i18n.TRC.finditer(src):
            keys.add(m.group(1) + "|" + json.loads('"' + m.group(2) + '"'))
        for m in i18n.DATEFMT.finditer(src):
            keys.update(json.loads('"' + g + '"') for g in m.groups() if g)
    langs = {}
    for path in i18n.languages():
        data = json.load(open(path, encoding="utf-8"))
        langs[os.path.basename(path)[:-5]] = {k: v for k, v in data.items() if k.startswith("_") or (k in keys and v)}
    return (".pragma library\n\n// GENERATED by reef/scripts/build-sddm.py from reef/i18n: the strings the login "
            "screen uses.\nvar languages = " + json.dumps(langs, ensure_ascii=False, sort_keys=True) + ";\n")


if __name__ == "__main__":
    main()
