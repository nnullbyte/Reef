#!/usr/bin/env python3
"""Keeps Reef's translations in step with the code (services/I18n, reef/i18n/<code>.json).

  i18n.py wrap [files...]     wraps plain English literals in the properties a person reads
                              (text, label, title, placeholder, subtitle, description, action,
                              Accessible.name/description) in I18n.tr(...), adding the
                              `import qs.services` a file needs. Default: every QML file.
  i18n.py wrap --expr [files] a second, stricter pass for literals in expressions: a
                              ternary's branches, `return "…"`, and display names in maps
                              ({ id: "Name" }), never in comparisons, commands or data keys
  i18n.py extract             adds every I18n.tr("...") string missing from each language
                              file (as ""), drops ones the code no longer uses, and prints
                              how much of each language is translated
  i18n.py check               lists literals `wrap` would still wrap (for CI: exits 1 if any)
  i18n.py todo <code> [n]     prints up to n untranslated strings of a language as JSON

Only literal strings are found: text built with `+` or template strings is written as
I18n.tr("%1 of %2", a, b) by hand.
"""
import glob
import json
import os
import re
import sys

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
I18N = os.path.join(ROOT, "i18n")
PROPS = r"(?:text|label|title|placeholder|placeholderText|subtitle|description|action|Accessible\.name|Accessible\.description)"
LITERAL = re.compile(r'(?<![\w.])(' + PROPS + r'\s*:\s*)"((?:[^"\\\n]|\\.)*)"' + r'(?!\s*[+.\[])')
TR = re.compile(r'I18n\.tr\(\s*"((?:[^"\\\n]|\\.)*)"')
# Window titles Hyprland's rules match (hypr/config/reef/rules.lua): never translated.
KEEP = re.compile(r'^(Choose a (wallpaper|logo|picture)|Attach to the conversation|Coral)$')


def qml_files():
    out = []
    for d in ("modules", "settings", "components", "services", "theme"):
        out += glob.glob(os.path.join(ROOT, d, "**", "*.qml"), recursive=True)
    out.append(os.path.join(ROOT, "shell.qml"))
    return sorted(f for f in out if os.path.basename(f) != "I18n.qml")


def readable(s):
    """A string a person reads: has a letter, and a space or a capital (not an id or icon)."""
    if not re.search(r"[A-Za-z]", s) or KEEP.match(s):
        return False
    if re.fullmatch(r"[a-z0-9_\-./:]+", s):        # ids, icon names, paths, keys
        return False
    if re.fullmatch(r"#[0-9a-fA-F]{3,8}", s) or s.startswith(("file:", "http", "qrc:", "image:")):
        return False
    return " " in s or any(c.isupper() for c in s)


def wrap_line(line):
    code = line.split("//", 1)[0] if not re.search(r'"[^"]*//', line) else line
    if code.strip().startswith(("//", "*")) or "ListElement" in code:
        return line, 0
    n = 0

    def sub(m):
        nonlocal n
        if not readable(m.group(2)):
            return m.group(0)
        n += 1
        return f'{m.group(1)}I18n.tr("{m.group(2)}")'
    head, sep, tail = line.partition("//") if code is not line else (line, "", "")
    return LITERAL.sub(sub, head) + sep + tail, n


# The second pass (wrap --expr): literals in expressions, a stricter test.
STRING = re.compile(r'"((?:[^"\\\n]|\\.)*)"')
DENY_KEYS = {"name", "state", "objectName", "value", "id", "key", "kind", "mode", "icon", "family", "source",
             "path", "command", "type", "url", "mime", "event", "layer", "namespace", "role", "class", "appId",
             "file", "font", "style", "shape", "color", "tone", "edge", "align", "unit", "format", "cmd", "exec",
             "match", "lang", "code", "page", "panel", "target", "to", "from", "sound", "tint", "glyph", "keys",
             "sequence", "sequences", "content", "role", "prompt", "component", "qml", "symbol", "channel", "action_id"}
DENY_LINE = re.compile(r'execDetached|command|Process|console\.|hyprctl|dispatch|notify-send|'
                       r'includes\(|indexOf\(|startsWith|endsWith|JSON|formatDate|formatTime|toLocale|\.family|'
                       r'Qt\.locale|split\(|replace\(|match\(|test\(|\bkeys:|cursorShape|import ')


def strict(s):
    if not re.fullmatch(r"[A-Z¿¡][\w '’,.…:;!?()&/+\-–—·°%]*", s) or KEEP.match(s):
        return False
    if re.fullmatch(r"[A-Z][a-z0-9]+(?:[A-Z][a-z0-9]*)+", s):   # CamelCase ids
        return False
    if re.search(r"\.[A-Za-z0-9]{1,5}$", s) and " " not in s:   # file names
        return False
    if re.fullmatch(r"(Ctrl|Shift|Alt|Super|Meta|Escape|Return|Tab|F\d+)([+ ].*)?", s):   # key sequences
        return False
    return bool(re.search(r"[a-z]", s)) or " " in s


def wrap_expr_line(line):
    stripped = line.strip()
    if stripped.startswith(("//", "*", "property ", "readonly property ")) and "?" not in line:
        return line, 0
    if DENY_LINE.search(line) or "ListElement" in line:
        return line, 0
    lead = re.match(r"\s*(?:readonly\s+)?(?:property\s+\w+\s+)?([\w.]+)\s*:", line)
    if lead and lead.group(1).split(".")[-1] in DENY_KEYS:
        return line, 0
    code, sep, tail = line, "", ""
    m = re.search(r'\s//\s', line)
    if m and line.count('"', 0, m.start()) % 2 == 0:
        code, sep, tail = line[:m.start()], line[m.start():], ""
    out, last, n = [], 0, 0
    for m in STRING.finditer(code):
        before = code[:m.start()].rstrip()
        if before.endswith("I18n.tr(") or not strict(m.group(1)):
            continue
        ok = False
        if before.endswith("?") or re.search(r"\breturn$", before):
            ok = True
        elif before.endswith(":"):
            head = before[:-1].rstrip()
            if head.endswith('"') or head.endswith(")"):
                ok = "?" in code[:m.start()]           # a ternary's else
            else:
                k = re.search(r"([\w.]+)$", head)
                key = k.group(1) if k else ""
                ok = key and key.split(".")[-1] not in DENY_KEYS and ("{" in code[:m.start()] or code.rstrip().endswith((",", "{")) or code.rstrip().endswith('"'))
                after = code[m.end():].lstrip()
                ok = ok and (after == "" or after[0] in ",}")
        if ok:
            out.append(code[last:m.start()] + f'I18n.tr("{m.group(1)}")')
            last = m.end()
            n += 1
    if not n:
        return line, 0
    out.append(code[last:])
    return "".join(out) + sep + tail, n


def needs_import(path, src):
    return "/services/" not in path and "import qs.services" not in src


def wrap(files, expr=False):
    total = 0
    for f in files:
        src = open(f).read()
        lines = src.split("\n")
        changed = 0
        for i, line in enumerate(lines):
            lines[i], n = (wrap_expr_line if expr else wrap_line)(line)
            changed += n
        if not changed:
            continue
        out = "\n".join(lines)
        if needs_import(f, out):
            imports = [i for i, l in enumerate(lines) if l.startswith("import ")]
            at = imports[-1] + 1 if imports else 0
            lines.insert(at, "import qs.services")
            out = "\n".join(lines)
        open(f, "w").write(out)
        total += changed
        print(f"{changed:4}  {os.path.relpath(f, ROOT)}")
    print(f"{total} strings wrapped")


def used():
    keys = set()
    for f in qml_files():
        for m in TR.finditer(open(f).read()):
            keys.add(json.loads('"' + m.group(1) + '"'))
    return keys


def languages():
    return sorted(glob.glob(os.path.join(I18N, "*.json")))


def extract():
    keys = used()
    for path in languages():
        data = json.load(open(path))
        data = {k: data.get(k, "") for k in sorted(keys, key=lambda k: (k.lower(), k))}
        with open(path, "w") as f:
            json.dump(data, f, ensure_ascii=False, indent=1)
            f.write("\n")
        done = sum(1 for v in data.values() if v)
        print(f"{os.path.basename(path)}: {done}/{len(data)} translated")


def check():
    left = 0
    for f in qml_files():
        for no, line in enumerate(open(f), 1):
            _, n = wrap_line(line)
            if n:
                left += n
                print(f"{os.path.relpath(f, ROOT)}:{no}: {line.strip()}")
    sys.exit(1 if left else 0)


def todo(code, n):
    data = json.load(open(os.path.join(I18N, code + ".json")))
    json.dump([k for k, v in data.items() if not v][:n], sys.stdout, ensure_ascii=False, indent=0)
    print()


def main():
    a = sys.argv[1:]
    if a[:1] == ["wrap"]:
        expr = "--expr" in a
        files = [os.path.abspath(f) for f in a[1:] if f != "--expr"]
        wrap(files or qml_files(), expr)
    elif a[:1] == ["extract"]:
        extract()
    elif a[:1] == ["check"]:
        check()
    elif a[:1] == ["todo"] and len(a) >= 2:
        todo(a[1], int(a[2]) if len(a) > 2 else 100)
    else:
        sys.exit(__doc__)


if __name__ == "__main__":
    main()
