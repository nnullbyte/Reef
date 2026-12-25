"""The daemon's side of the workspace: what the Coral app shows around a conversation.

    POST /coral/extras          {cwd} → commands, skills, agents, rules, hooks, plugins, memory, permissions,
                                MCP servers and trust, for a folder ("~": none)
    GET  /coral/agent-settings  config.agent_settings; POST changes some
    POST /coral/trust           {cwd, on}: let a folder's hooks, MCP servers and check run
    POST /coral/memory          {add | forget: fact, cwd?}
    POST /coral/permissions     {allow, ask, deny}: the person's rules, whole
    POST /coral/plugins         {action: look | add | remove | on | off, source | name}
    POST /coral/mcp             {name, config} (null removes it)
    POST /coral/providers       {action: add | remove, name, base_url?, preset?, key?, key_env?, ctx?}
    GET  /coral/jobs            scheduled runs; POST {action: add | remove | on | off | run | results, …}
    GET  /coral/runs, /coral/runs/<id>      what past runs did (runlog.py)
    POST /coral/files, /coral/file          {cwd, path} → a folder's entries, a file's text
    POST /coral/find            {cwd, q} → {paths}: files whose path has it (for @ in the prompt box)
    POST /coral/run             {cwd, command, id} → server-sent `output` events, then `exit`: the person's
                                own command (not the agent's: no sandbox); /coral/run/stop {id}

Everything that can run something, and the agent sessions, want the X-Coral-Token header: the line
in ~/.config/coral/token, which only the person can read and the sandbox can't see. So neither
another user of this computer nor a command the agent runs can drive the agent.
"""
from __future__ import annotations

import asyncio
import hmac
import os
import secrets
from pathlib import Path

from . import config, extras, hooks, memory, permissions, plugins, providers, runlog, schedule, sessions, verify
from .config import CONFIG_DIR, HOME, Settings
from .tools import SKIP_DIRS, Workspace

TOKEN_FILE = CONFIG_DIR / "token"
GUARDED = ("/coral/agent", "/coral/extras", "/coral/trust", "/coral/memory", "/coral/permissions", "/coral/plugins", "/coral/mcp", "/coral/providers",
           "/coral/jobs", "/coral/runs", "/coral/file", "/coral/find", "/coral/run", "/coral/model-settings", "/coral/images/make")
OPEN_TO_READ = ("/coral/mcp", "/coral/providers", "/coral/agent-settings", "/coral/model-settings")
FILE_MAX = 400_000


class ApiError(Exception):
    def __init__(self, status: int, message: str):
        super().__init__(message)
        self.status = status


# ── the token ─────────────────────────────────────────────────────────
def token() -> str:
    """The line a client sends, made the first time (the app makes it too: whoever's first)."""
    try:
        t = TOKEN_FILE.read_text().strip()
        if t:
            return t
        TOKEN_FILE.unlink()
    except OSError:
        pass
    CONFIG_DIR.mkdir(parents=True, exist_ok=True)
    try:
        fd = os.open(TOKEN_FILE, os.O_WRONLY | os.O_CREAT | os.O_EXCL, 0o600)
    except FileExistsError:
        return TOKEN_FILE.read_text().strip()
    with os.fdopen(fd, "w") as f:
        f.write(f"X-Coral-Token: {secrets.token_hex(24)}\n")
    return TOKEN_FILE.read_text().strip()


def allowed(method: str, path: str, headers: dict) -> bool:
    if not path.startswith(GUARDED) or method == "GET" and path in OPEN_TO_READ:
        return True
    want = token().partition(":")[2].strip()
    return hmac.compare_digest(headers.get("x-coral-token", "").encode(), want.encode())


# ── what a folder has ─────────────────────────────────────────────────
def everything(raw: str, s: Settings) -> dict:
    cwd = _folder(raw)
    work = cwd != HOME
    at = cwd if work else None
    own = extras.project_config(cwd).get("verify") if work else None
    return {
        "cwd": str(cwd),
        "commands": [i.public() for i in extras.commands(at).values()],
        "skills": [i.public() | {"on": i.name not in s.skills_off} for i in extras.skills(at).values()],
        "agents": [i.public() for i in extras.agents(at).values()],
        "rules": [i.public() | {"paths": extras.as_list(i.head.get("paths") or i.head.get("globs"))} for i in extras.rules(at).values()],
        "hooks": [{"event": e, "match": h.match, "command": h.command, "source": h.source} for e, hs in hooks.load(cwd).items() for h in hs],
        "plugins": [p.public() for p in plugins.installed()],
        "memory": {"everywhere": memory.facts(), "here": memory.facts(cwd) if work else []},
        "permissions": {k: getattr(permissions.load(), k) for k in permissions.LISTS},
        "mcp": sessions.mcp_servers(cwd),
        "trust": extras.trust_state(cwd) if work else {"files": [], "trusted": True},
        "verify": (own if isinstance(own, str) else "") or (verify.detect(cwd) if work else ""),
        "instructions": next((n for n in ("AGENTS.md", "CORAL.md", "CLAUDE.md") if work and (cwd / n).is_file()), ""),
    }


def _folder(raw) -> Path:
    try:
        return sessions.folder(str(raw or "~"))
    except ValueError as e:
        raise ApiError(400, str(e))


def _in(cwd: Path, raw) -> Path:
    p = (cwd / str(raw or ".")).resolve()
    if p != cwd and cwd not in p.parents:
        raise ApiError(403, "that's outside the folder")
    if any(permissions.path_matches(x, p, cwd) for x in permissions.SECRETS):
        raise ApiError(403, "that holds keys")
    return p


def files(b: dict) -> dict:
    cwd = _folder(b.get("cwd"))
    p = _in(cwd, b.get("path"))
    if not p.is_dir():
        raise ApiError(404, "no such folder")
    rows = []
    for e in sorted(p.iterdir(), key=lambda x: (not x.is_dir(), x.name.lower()))[:1000]:
        if e.name in SKIP_DIRS:
            continue
        try:
            rows.append({"name": e.name, "path": str(e.relative_to(cwd)), "dir": e.is_dir(), "size": 0 if e.is_dir() else e.stat().st_size})
        except OSError:
            continue
    return {"path": str(p.relative_to(cwd)), "entries": rows}


def find(b: dict) -> dict:
    """Files by a piece of their path: names that start with it first, then shorter paths."""
    cwd, q = _folder(b.get("cwd")), str(b.get("q") or "").lower()
    hits = []
    for n, p in enumerate(Workspace(cwd)._walk(cwd)):
        rel = str(p.relative_to(cwd))
        if q in rel.lower():
            hits.append((not p.name.lower().startswith(q), q not in p.name.lower(), len(rel), rel))
        if n > 20_000:
            break
    return {"paths": [h[3] for h in sorted(hits)[:30]]}


def file(b: dict) -> dict:
    p = _in(_folder(b.get("cwd")), b.get("path"))
    if not p.is_file():
        raise ApiError(404, "no such file")
    with p.open("rb") as f:
        data = f.read(FILE_MAX + 1)
    if b"\0" in data[:8192]:
        return {"path": str(b.get("path")), "text": "", "binary": True, "cut": False, "size": p.stat().st_size}
    return {"path": str(b.get("path")), "text": data[:FILE_MAX].decode(errors="replace"), "binary": False, "cut": len(data) > FILE_MAX, "size": p.stat().st_size}


# ── providers ─────────────────────────────────────────────────────────
def _provider(s: Settings, b: dict) -> None:
    name = str(b.get("name") or "").strip()
    rest = [e for e in s.providers if not (isinstance(e, dict) and str(e.get("name") or e.get("preset")) == name)]
    if b.get("action") == "remove":
        s.providers = rest
        s.save()
        return
    e = {"name": name, **{k: str(b[k]).strip() for k in ("preset", "base_url", "key", "key_env") if str(b.get(k) or "").strip()}}
    if isinstance(b.get("ctx"), int) and b["ctx"] > 0:
        e["ctx"] = b["ctx"]
    if "key" not in e and (was := next((x for x in s.providers if isinstance(x, dict) and x.get("name") == name), None)) and was.get("key"):
        e["key"] = was["key"]                  # changing the rest keeps the key
    p = providers.from_entry(e)
    if not p or not p.base_url.startswith(("http://", "https://")):
        raise ApiError(400, "a provider needs a name (without /) and an address")
    s.providers = rest + [e]
    s.save()


# ── the routes ────────────────────────────────────────────────────────
async def handle(d, method: str, path: str, body, emitter) -> dict | None:
    """The answer, None when it was streamed, or NotImplemented when it isn't one of these. `d` is the
    daemon; `emitter()` starts a stream and gives its emit and end."""
    s: Settings = d.s
    if path == "/coral/agent-settings":
        if method == "POST":
            refused = config.set_agent_settings(s, body())
            s.save()
            for x in d.sessions.values():
                x.agent.configure()
            return {**config.agent_settings(s), "refused": refused}
        from . import sandbox
        works, why = sandbox.ok()
        return {**config.agent_settings(s), "sandbox_works": works, "sandbox_why": why}
    if method == "GET":
        if path == "/coral/jobs":
            return {"jobs": await asyncio.to_thread(schedule.public)}
        if path == "/coral/runs":
            return {"runs": await asyncio.to_thread(runlog.runs)}
        if path.startswith("/coral/runs/"):
            p = runlog.find(path.rsplit("/", 1)[1])
            if not p:
                raise ApiError(404, "no such run")
            return {"run": runlog.summary(p), "events": runlog.read(p)[-400:]}
        return NotImplemented
    if path == "/coral/extras":
        return await asyncio.to_thread(everything, body().get("cwd"), s)
    if path == "/coral/trust":
        b = body()
        cwd = _folder(b.get("cwd"))
        extras.trust(cwd, bool(b.get("on", True)))
        for x in d.sessions.values():                # its servers can start now
            if x.cwd == cwd and extras.trusted(cwd) and not x.busy:
                x.start_mcp()
                x.agent.thaw()
        return extras.trust_state(cwd)
    if path == "/coral/memory":
        b = body()
        cwd = _folder(b["cwd"]) if b.get("cwd") and b["cwd"] != "~" else None
        if b.get("add"):
            memory.add(str(b["add"]), cwd)
        if b.get("forget"):
            memory.forget(str(b["forget"]), cwd)
        return {"everywhere": memory.facts(), "here": memory.facts(cwd) if cwd else []}
    if path == "/coral/permissions":
        r = permissions.clean(body())
        permissions.save(r)
        return {k: getattr(r, k) for k in permissions.LISTS}
    if path == "/coral/plugins":
        b = body()
        action, name = b.get("action"), str(b.get("name") or "")
        try:
            if action == "look":
                return {"plugin": await asyncio.to_thread(plugins.look, str(b.get("source") or ""))}
            if action == "add":
                await asyncio.to_thread(plugins.add, str(b.get("source") or ""))
            elif action == "remove":
                plugins.remove(name)
            elif action in ("on", "off"):
                plugins.turn(name, action == "on")
            else:
                raise ApiError(400, "action is look, add, remove, on or off")
        except (plugins.PluginError, OSError) as e:
            raise ApiError(409, str(e))
        return {"plugins": [p.public() for p in plugins.installed()]}
    if path == "/coral/mcp":
        from .mcp import save_server
        b = body()
        name, cfg = str(b.get("name") or "").strip(), b.get("config")
        if not extras.NAME.match(name) or cfg is not None and not (isinstance(cfg, dict) and (cfg.get("command") or cfg.get("url"))):
            raise ApiError(400, "a server needs a name, and a command or an address")
        save_server(name, cfg)
        return {"servers": sessions.mcp_servers()}
    if path == "/coral/providers":
        _provider(s, body())
        d._models_cache = (0.0, [])
        return {"providers": [p.public() for p in providers.all_providers(s)]}
    if path == "/coral/jobs":
        b = body()
        jid, action = str(b.get("id") or ""), b.get("action")
        try:
            if action == "add":
                await asyncio.to_thread(schedule.add, str(b.get("prompt") or ""), str(b.get("when") or ""), str(b.get("cwd") or "~"),
                                        str(b.get("name") or ""), str(b.get("mode") or "auto"), str(b.get("model") or ""))
            elif action == "remove":
                await asyncio.to_thread(schedule.remove, jid)
            elif action in ("on", "off"):
                await asyncio.to_thread(schedule.turn, jid, action == "on")
            elif action == "run":
                await asyncio.to_thread(schedule.start, jid)
            elif action == "results":
                return {"results": schedule.results(jid)}
            else:
                raise ApiError(400, "action is add, remove, on, off, run or results")
        except (schedule.ScheduleError, OSError) as e:
            raise ApiError(409, str(e))
        return {"jobs": await asyncio.to_thread(schedule.public)}
    if path == "/coral/files":
        return await asyncio.to_thread(files, body())
    if path == "/coral/find":
        return await asyncio.to_thread(find, body())
    if path == "/coral/file":
        return await asyncio.to_thread(file, body())
    if path == "/coral/run":
        b = body()
        cwd, command = _folder(b.get("cwd")), str(b.get("command") or "").strip()
        if not command:
            raise ApiError(400, "no command")
        emit, end = await emitter()
        w = Workspace(cwd)

        async def out(t: str) -> None:
            await emit({"kind": "output", "text": t})
        w.on_output = out
        task = asyncio.create_task(w.execute(command, 24 * 3600, False))
        rid = str(b.get("id") or id(task))
        d.runs[rid] = task
        code = None
        try:
            code, _ = await task
        except asyncio.CancelledError:
            if asyncio.current_task().cancelling():
                raise
        except (ConnectionError, OSError):
            return None
        finally:
            d.runs.pop(rid, None)
        await emit({"kind": "exit", "code": code})
        await end()
        return None
    if path == "/coral/run/stop":
        if t := d.runs.get(str(body().get("id") or "")):
            t.cancel()
        return {"ok": True}
    return NotImplemented
