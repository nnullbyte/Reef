"""Runs with nobody there: `coral run "…"`, for scripts, CI and scheduled runs (schedule.py).

It uses the daemon when it's up (starting it if it's installed), else an engine of its own on a
free port for as long as it takes. What would ask is refused, since there's nobody to: allow it
with a permission rule, or --yes. It ends with 0 when it finished (and the folder's check passed),
1 when it didn't, 2 when it ran out of steps or went in circles.
"""
from __future__ import annotations

import asyncio
import json
import os
import subprocess
import sys
import time
from contextlib import asynccontextmanager
from pathlib import Path

import httpx

from . import permissions, providers
from .agent import Agent
from .config import Settings, ensure_dirs, model_settings
from .mcp import MCPManager

NOBODY = "no: nobody is here to approve it. Do without it, or say at the end that it's needed."


@asynccontextmanager
async def engine(s: Settings, quiet: bool = True):
    """The address of a daemon that answers: the one that's running, or one of our own."""
    base = f"http://127.0.0.1:{s.daemon_port}"

    async def up() -> bool:
        try:
            async with httpx.AsyncClient(timeout=2) as c:
                return (await c.get(base + "/")).json().get("coral") == "ok"
        except (httpx.HTTPError, ValueError):
            return False
    if await up():
        yield base
        return
    if not os.environ.get("CORAL_OWN_ENGINE") and subprocess.run(["systemctl", "--user", "start", "coral.service"], capture_output=True).returncode == 0:
        for _ in range(20):
            if await up():
                yield base
                return
            await asyncio.sleep(0.5)
    from .daemon import Daemon
    d = Daemon(s)
    srv = await asyncio.start_server(d.handle, "127.0.0.1", 0)
    d.port = srv.sockets[0].getsockname()[1]
    try:
        yield f"http://127.0.0.1:{d.port}"
    finally:
        srv.close()
        await d.server.stop()


class EngineError(Exception):
    pass


async def prepare(a: Agent, base: str, model: str, quant: str = "") -> None:
    """Point an agent at a model, loaded, with its real context and the way its tools travel."""
    s = a.s
    name = model or (s.task_models.get("code", "") if a.work else "") or "default"
    p, short = providers.resolve(s, name)
    a.route = lambda m: (base + "/v1", {}, providers.resolve(s, m or "default")[0].local, m or "default")
    a.api_base, a.api_headers, a.local, a.model_name = a.route(name)
    own = model_settings(s, name)
    if not p.local:
        a.ctx = own.get("ctx") or p.ctx or s.cloud_ctx
        a.tool_style = own.get("tool_format", "native")
        return
    async with httpx.AsyncClient(timeout=httpx.Timeout(10, read=1200)) as c:
        if short in ("", "default", "local"):
            e = (await c.get(base + "/coral/status")).json()["engine"]
            short = e["model"] if e["state"] == "ready" else s.last_model
        if not short:
            raise EngineError("no model: name one with --model, or load one (coral ls, coral pull)")
        r = await c.post(base + "/coral/load", json={"model": short, **({"quant": quant} if quant else {})})
    d = r.json()
    if r.status_code != 200:
        raise EngineError(d.get("error", {}).get("message", r.text)[:600])
    a.ctx, a.quant, a.model_name = d["ctx"], d["quant"], short
    a.tool_style = model_settings(s, short).get("tool_format") or ("native" if d.get("template", {}).get("tools", True) else "prompt")


async def once(prompt: str, cwd: Path, *, s: Settings | None = None, mode: str = "auto", model: str = "", steps: int = 0, yes: bool = False,
               verify: bool | None = None, on_event=None, base: str = "", system: str = "", quant: str = "", work: bool = True) -> dict:
    """One headless turn: {ok, why, text, steps, changed, refused, tools, errors, seconds, tokens, log}."""
    s = s or Settings.load()
    mcp = MCPManager()
    a = Agent(cwd, mcp, s, work=work)
    a.mode = permissions.mode(mode)
    a.system_text = system
    if steps:
        a.max_rounds = steps
    if verify is not None:
        a._no_verify = not verify
    out = {"ok": False, "why": "error", "text": "", "steps": 0, "changed": [], "refused": [], "tools": [], "errors": [], "checked": None}
    t0, said = time.time(), ""

    async def ask(name, args, preview, why="", rule=""):
        if yes:
            return "yes"
        out["refused"].append(rule or name)
        return NOBODY

    async def live(ev):
        if on_event:
            on_event(ev)
    a.emit = live

    async def go(at: str) -> None:
        nonlocal said
        await prepare(a, at, model, quant)
        await mcp.start_all(cwd)
        async for ev in a.run(prompt, ask):
            if on_event:
                on_event(ev)
            if ev.kind == "text":
                said += ev.text
            elif ev.kind == "tool_call":
                said = ""
            elif ev.kind == "tool_result":
                ok = not ev.data["result"].startswith("ERROR") and not ev.data.get("denied")
                out["tools"].append({"name": ev.text, "ok": ok})
            elif ev.kind == "verify" and ev.data["state"] in ("done", "error"):
                out["checked"] = ev.data["state"] == "done"
            elif ev.kind == "error":
                out["errors"].append(ev.text)
            elif ev.kind == "done":
                out.update(why=ev.data["why"], steps=ev.data["steps"], changed=ev.data["changed"])
    try:
        if base:
            await go(base)
        else:
            async with engine(s) as at:
                await go(at)
    except (EngineError, httpx.HTTPError, OSError) as e:
        out["errors"].append(str(e) or type(e).__name__)
    finally:
        await a.end()
        await mcp.stop_all()
    out |= {"text": said.strip(), "ok": out["why"] == "done" and out["checked"] is not False, "seconds": round(time.time() - t0, 1),
            "tokens": a.total_generated, "model": a.model_name, "quant": a.quant, "log": str(a.log.path) if a.log.path.exists() else ""}
    return out


def _show(ev) -> None:
    """Progress, on stderr: what's said goes to stdout at the end."""
    d = ev.data
    if ev.kind == "tool_call":
        a = d["args"]
        what = a.get("command") or a.get("path") or a.get("pattern") or a.get("files") or a.get("query") or a.get("url") or a.get("task") or ""
        print(f"  {ev.text}  {str(what).splitlines()[0][:100] if what else ''}", file=sys.stderr, flush=True)
    elif ev.kind == "tool_result" and (d["result"].startswith("ERROR") or d.get("denied")):
        print(f"    ✗ {d['result'].splitlines()[0][:140]}", file=sys.stderr, flush=True)
    elif ev.kind == "verify" and d["state"] != "running":
        print(f"  check  {ev.text}  {'✓' if d['state'] == 'done' else '✗' if d['state'] == 'error' else 'skipped'}", file=sys.stderr, flush=True)
    elif ev.kind in ("info", "error"):
        print(f"  {'✗ ' if ev.kind == 'error' else ''}{ev.text}", file=sys.stderr, flush=True)


def main(a) -> int:
    ensure_dirs()
    s = Settings.load()
    if a.job:
        return _job(a.job, s)
    prompt = " ".join(a.prompt).strip()
    if not sys.stdin.isatty() and (not prompt or prompt == "-" or a.stdin):
        prompt = ("" if prompt == "-" else prompt + "\n\n" if prompt else "") + sys.stdin.read()
    if not prompt.strip():
        print("coral run: say what to do", file=sys.stderr)
        return 1
    cwd = Path(os.path.expanduser(a.cwd)).resolve()
    if not cwd.is_dir():
        print(f"coral run: {a.cwd} isn't a folder", file=sys.stderr)
        return 1
    try:
        r = asyncio.run(once(prompt, cwd, s=s, mode=a.mode, model=a.model, steps=a.steps, yes=a.yes, verify=False if a.no_verify else None,
                             on_event=None if a.quiet or a.json else _show))
    except KeyboardInterrupt:
        return 130
    if a.json:
        print(json.dumps(r, ensure_ascii=False, indent=1))
    else:
        print(r["text"])
        if a.quiet:
            for e in r["errors"]:
                print(e, file=sys.stderr)
    return 0 if r["ok"] else 2 if r["why"] in ("limit", "loop") else 1


def _job(jid: str, s: Settings) -> int:
    from . import schedule
    try:
        j = schedule.get(jid)
    except schedule.ScheduleError as e:
        print(e, file=sys.stderr)
        return 1
    r = asyncio.run(once(j["prompt"], Path(j["cwd"]), s=s, mode=j["mode"], model=j.get("model", ""), on_event=_show))
    schedule.keep(jid, r | {"time": int(time.time())})
    print(r["text"])
    first = next((x for x in (r["text"] or "; ".join(r["errors"])).splitlines() if x.strip()), "")
    try:
        subprocess.run(["notify-send", "-a", "Coral", "-i", "reef-coral", j["name"] if r["ok"] else f"{j['name']}: it didn't finish", first[:200]],
                       capture_output=True, timeout=5)
    except (OSError, subprocess.SubprocessError):
        pass
    return 0 if r["ok"] else 1
