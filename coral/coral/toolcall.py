"""Tool calls that hold up with small models.

A local model's calls are already constrained while it writes them: llama-server (--jinja)
turns the tools' JSON schemas into a grammar. Everything still goes through here, because
other servers don't, templates differ, and a grammar can't stop a wrong name in plain text:

    calls_in_text()   calls a model wrote in its answer instead of calling (<tool_call>, <function=…>,
                      [TOOL_CALLS], a JSON object), taken out of the text
    name()            "bash" → "shell", "Read" → "read", "serach" → "search"
    parse()           arguments that aren't quite JSON: fences, raw newlines in strings, trailing
                      commas, Python literals, a missing end
    check()           against the tool's schema: other names for an argument, "10" for 10, what's
                      missing or of the wrong kind

What can't be fixed goes back to the model with the schema (agent.py), which tries again; the
second time in a row it answers under the schema itself (response_format).

    prompted()        for models whose chat template drops tools (template.py): the tools go in the
                      system prompt, and calls and results travel as text
"""
from __future__ import annotations

import ast
import difflib
import json
import re

# What models call Coral's tools when they remember another agent's.
ALIASES = {
    "bash": "shell", "sh": "shell", "run": "shell", "exec": "shell", "terminal": "shell", "run_command": "shell",
    "execute_command": "shell", "run_shell_command": "shell", "shell_command": "shell",
    "read_file": "read", "cat": "read", "view": "read", "open_file": "read", "view_file": "read",
    "list_dir": "read", "ls": "read", "list_directory": "read", "list_files": "read",
    "grep": "search", "glob": "search", "find": "search", "rg": "search", "search_files": "search", "grep_search": "search",
    "file_search": "search", "search_file_content": "search",
    "edit_file": "edit", "write_file": "edit", "write": "edit", "create_file": "edit", "str_replace": "edit",
    "replace": "edit", "str_replace_editor": "edit", "replace_in_file": "edit",
    "web_fetch": "fetch", "fetch_url": "fetch", "webfetch": "fetch", "open_url": "fetch", "browse": "fetch", "read_url": "fetch",
    "websearch": "web_search", "search_web": "web_search", "google": "web_search", "internet_search": "web_search",
    "todo_write": "todo", "todowrite": "todo", "update_plan": "todo",
    "task": "agent", "subagent": "agent", "delegate": "agent",
    "use_skill": "skill", "load_skill": "skill", "save_memory": "remember", "memory": "remember",
}
ARGS = {
    "read": {"file": "path", "filename": "path", "file_path": "path", "filepath": "path", "directory": "path", "dir": "path",
             "start": "offset", "start_line": "offset", "line": "offset", "lines": "limit", "count": "limit"},
    "search": {"query": "pattern", "regex": "pattern", "text": "pattern", "glob": "files", "include": "files",
               "file_pattern": "files", "dir": "path", "directory": "path", "case_insensitive": "ignore_case"},
    "edit": {"file": "path", "filename": "path", "file_path": "path", "filepath": "path", "old_string": "old", "old_str": "old",
             "old_text": "old", "search": "old", "find": "old", "new_string": "new", "new_str": "new", "new_text": "new",
             "replace": "new", "replacement": "new", "content": "new", "contents": "new", "text": "new", "replace_all": "all"},
    "shell": {"cmd": "command", "script": "command", "commands": "command", "code": "command", "timeout_seconds": "timeout",
              "unsandboxed": "outside"},
    "fetch": {"link": "url", "uri": "url", "address": "url", "start": "offset"},
    "web_search": {"q": "query", "search": "query", "text": "query", "keywords": "query"},
    "agent": {"name": "role", "agent": "role", "subagent_type": "role", "prompt": "task", "description": "task"},
    "skill": {"skill": "name", "skill_name": "name"},
    "remember": {"text": "fact", "memory": "fact", "content": "fact"},
}


# ── names ─────────────────────────────────────────────────────────────
def name(raw: str, known: list[str]) -> str | None:
    """The tool a model means, or None."""
    n = (raw or "").strip().strip("`\"'")
    if n in known:
        return n
    n = re.sub(r"^(functions?|tools?|default_api)[.:/]", "", n)
    low = n.lower().replace("-", "_").replace(" ", "_")
    for k in known:
        if k.lower() == low:
            return k
    a = ALIASES.get(low)
    if a in known:
        return a
    close = difflib.get_close_matches(low, [k.lower() for k in known], 1, 0.8)
    return next((k for k in known if close and k.lower() == close[0]), None)


# ── arguments ─────────────────────────────────────────────────────────
def _balance(s: str) -> str:
    """Close what a cut-off JSON text left open."""
    stack, quoted, esc = [], False, False
    for c in s:
        if esc:
            esc = False
        elif c == "\\" and quoted:
            esc = True
        elif c == '"':
            quoted = not quoted
        elif not quoted and c in "{[":
            stack.append("}" if c == "{" else "]")
        elif not quoted and c in "}]" and stack:
            stack.pop()
    if esc:
        s = s[:-1]
    if quoted:
        s += '"'
    s = re.sub(r"[,:]\s*$", "", s)
    return s + "".join(reversed(stack))


def parse(raw) -> tuple[dict | None, str]:
    """(arguments, "" | "fixed" | "cut"); (None, "bad") when they can't be read. "cut" means the end
    was missing and was closed: good enough to look something up, never to write a file."""
    if isinstance(raw, dict):
        return raw, ""
    s = (raw or "").strip()
    if not s:
        return {}, ""
    try:
        d = json.loads(s)
        if isinstance(d, dict):
            return d, ""
        if isinstance(d, str):            # encoded twice
            inner, how = parse(d)
            return inner, how or "fixed"
        return None, "bad"
    except ValueError:
        pass
    s = re.sub(r"^```\w*\s*|\s*```$", "", s).strip()
    if "{" in s:
        s = s[s.index("{"):]
    tries = [s, re.sub(r",\s*([}\]])", r"\1", s)]

    def read(t: str) -> dict | None:
        try:
            d, _ = json.JSONDecoder(strict=False).raw_decode(t)
            return d if isinstance(d, dict) else None
        except ValueError:
            return None
    for t in tries:
        if (d := read(t)) is not None:
            return d, "fixed"
    try:
        d = ast.literal_eval(s)
        if isinstance(d, dict):
            return d, "fixed"
    except (ValueError, SyntaxError, MemoryError, RecursionError):
        pass
    for t in tries:
        if (d := read(_balance(t))) is not None:
            return d, "cut"
    return None, "bad"


def _fit(v, spec: dict):
    """A value as its schema wants it, or raise ValueError."""
    t = spec.get("type")
    if isinstance(t, list):
        t = next((x for x in t if x != "null"), None)
    if t == "integer":
        if isinstance(v, bool):
            raise ValueError
        if isinstance(v, str):
            v = float(v.strip())
        if not isinstance(v, (int, float)) or v != int(v):
            raise ValueError
        v = int(v)
    elif t == "number":
        if isinstance(v, bool) or not isinstance(v, (int, float, str)):
            raise ValueError
        v = float(v) if isinstance(v, str) else v
    elif t == "boolean":
        if isinstance(v, str) and v.strip().lower() in ("true", "false", "yes", "no", "1", "0"):
            v = v.strip().lower() in ("true", "yes", "1")
        if not isinstance(v, bool):
            raise ValueError
    elif t == "string":
        if isinstance(v, list) and all(isinstance(x, str) for x in v):
            v = "\n".join(v)
        elif isinstance(v, (int, float)) and not isinstance(v, bool):
            v = str(v)
        if not isinstance(v, str):
            raise ValueError
    elif t == "array":
        if isinstance(v, str):
            try:
                d = json.loads(v)
            except ValueError:
                d = None
            v = d if isinstance(d, list) else [v]
        if not isinstance(v, list):
            raise ValueError
        item = spec.get("items")
        if isinstance(item, dict):
            v = [_fit(x, item) for x in v]
    elif t == "object":
        if isinstance(v, str):
            v = parse(v)[0]
        if not isinstance(v, dict):
            raise ValueError
    if "enum" in spec and v not in spec["enum"]:
        low = {str(e).lower(): e for e in spec["enum"]}
        if str(v).lower() not in low:
            raise ValueError
        v = low[str(v).lower()]
    return v


def check(tool: str, args: dict, schema: dict) -> tuple[dict, list[str]]:
    """(arguments as the schema wants them, what's still wrong)."""
    props = schema.get("properties") or {}
    other = ARGS.get(tool, {})
    out, wrong = {}, []
    # The schema's own names first: an alias never overwrites one that's there.
    for k, v in sorted(args.items(), key=lambda kv: kv[0] not in props):
        key = k if k in props else other.get(k.lower(), k.lower())
        if key not in props:
            if not props or schema.get("additionalProperties"):
                out[k] = v
            continue
        if key in out or (v is None and key not in schema.get("required", [])):
            continue
        try:
            out[key] = _fit(v, props[key])
        except (ValueError, TypeError, OverflowError):
            want = props[key].get("enum") or props[key].get("type", "something else")
            wrong.append(f"{key} must be {want if isinstance(want, str) else 'one of ' + ', '.join(map(str, want))}")
    wrong += [f"{k} is missing" for k in schema.get("required", []) if k not in out and not any(w.startswith(k + " ") for w in wrong)]
    return out, wrong


# ── calls written as text ─────────────────────────────────────────────
_XML = re.compile(r"<tool_call>\s*(.*?)\s*(?:</tool_call>|\Z)", re.S)
_FN = re.compile(r"<function=([\w.\-]+)>(.*?)(?:</function>|\Z)", re.S)
_PARAM = re.compile(r"<parameter=([\w.\-]+)>\n?(.*?)\n?(?:</parameter>|(?=<parameter=)|\Z)", re.S)
_MISTRAL = re.compile(r"\[TOOL_CALLS\]\s*(\[.*\]|\{.*\})", re.S)
_FENCE = re.compile(r"^\s*```(?:json|tool_call|tool_code)?\s*(\{.*\})\s*```\s*$", re.S)


def _call(d, known: list[str]) -> dict | None:
    if not isinstance(d, dict):
        return None
    if isinstance(d.get("function"), dict):
        d = d["function"]
    n = name(str(d.get("name") or d.get("tool") or ""), known)
    args = next((d[k] for k in ("arguments", "parameters", "args", "input") if k in d), None)
    if not n or args is None:
        return None
    return {"name": n, "arguments": args if isinstance(args, str) else json.dumps(args)}


def calls_in_text(text: str, known: list[str]) -> tuple[str, list[dict]]:
    """(the text without them, [{name, arguments}]). A call shown in a code block inside an answer
    is an example, not a call: only a message that is nothing but the block counts."""
    out: list[dict] = []
    if not text or not known:
        return text, out

    def fn(m) -> str:
        n = name(m[1], known)
        if not n:
            return m[0]
        out.append({"name": n, "arguments": json.dumps({k: v for k, v in _PARAM.findall(m[2])})})
        return ""

    def xml(m) -> str:
        before = len(out)
        _FN.sub(fn, m[1])
        if len(out) > before:
            return ""
        c = _call(parse(m[1])[0], known)
        if not c:
            return m[0]
        out.append(c)
        return ""

    parts = re.split(r"(```.*?(?:```|\Z))", text, flags=re.S)
    for i in range(0, len(parts), 2):
        parts[i] = _FN.sub(fn, _XML.sub(xml, parts[i]))
    rest = "".join(parts)
    if out:
        return rest.strip(), out
    if m := _MISTRAL.search(text):
        try:
            d = json.loads(m[1])
        except ValueError:
            d = None
        for x in d if isinstance(d, list) else [d]:
            if c := _call(x, known):
                out.append(c)
        if out:
            return (text[:m.start()] + text[m.end():]).strip(), out
    body = _FENCE.match(text)
    whole = body[1] if body else text.strip()
    if whole.startswith("{") and whole.endswith("}"):
        if c := _call(parse(whole)[0], known):
            return "", [c]
    return text, out


# ── tools as text, for templates without them ─────────────────────────
def describe(tools: list[dict]) -> str:
    """The tools for a system prompt."""
    rows = [json.dumps(t["function"], ensure_ascii=False) for t in tools]
    return ("\n\n# Tools\nTo use a tool, write exactly this and stop, one call at a time:\n"
            '<tool_call>{"name": "<tool>", "arguments": {…}}</tool_call>\n'
            "The result comes back in <tool_result>. The tools, with the JSON schema of their arguments:\n" + "\n".join(rows))


def prompted(messages: list[dict], tools: list[dict]) -> list[dict]:
    """Messages for a model whose template has no tools: calls and results become text."""
    out: list[dict] = []
    names: dict[str, str] = {}
    for m in messages:
        role, content = m["role"], m.get("content")
        if role == "system":
            out.append({"role": "system", "content": content + describe(tools)})
            continue
        if role == "assistant" and m.get("tool_calls"):
            text = content or ""
            for c in m["tool_calls"]:
                f = c["function"]
                names[c["id"]] = f["name"]
                text += f'\n<tool_call>{{"name": "{f["name"]}", "arguments": {f["arguments"] or "{}"}}}</tool_call>'
            m = {"role": "assistant", "content": text.strip()}
        elif role == "tool":
            m = {"role": "user", "content": f'<tool_result name="{names.get(m.get("tool_call_id"), "")}">\n{content}\n</tool_result>'}
        # Many templates want the roles to take turns.
        if out and out[-1]["role"] == m["role"] and isinstance(out[-1]["content"], str) and isinstance(m.get("content"), str):
            out[-1] = {"role": m["role"], "content": out[-1]["content"] + "\n\n" + m["content"]}
        else:
            out.append(dict(m))
    return out
