"""`coral` command line: TUI by default; setup / ls / pull / serve (the daemon) / listen / say / image;
and the agent's: run (headless), schedule, eval, runs, plugin, mcp, memory, extras, trust, template."""
from __future__ import annotations

import argparse
import asyncio
import os
import shutil
import subprocess
import sys
from pathlib import Path

from . import hardware, planner
from .catalog import BY_KEY, CATALOG
from .config import LLAMA_DIR, Settings, ensure_dirs


def setup(update: bool, kind: str | None = None) -> int:
    """Clone + build llama.cpp for this machine: CUDA (NVIDIA), Vulkan (AMD, Intel) or CPU."""
    ensure_dirs()
    s = Settings.load()
    kind = kind or s.engine()
    if not LLAMA_DIR.exists():
        subprocess.check_call(["git", "clone", "--depth", "1", "https://github.com/ggml-org/llama.cpp", str(LLAMA_DIR)])
    elif update:
        subprocess.check_call(["git", "-C", str(LLAMA_DIR), "pull", "--ff-only"])
    from .essentials import build_env
    env = build_env(print)            # cmake from a venv when the system has none, and CUDA's nvcc
    print(f"building llama.cpp for {kind} ({hardware.gpu().name})")
    subprocess.check_call(["cmake", "-B", "build", *hardware.cmake_flags(kind),
                           "-DGGML_NATIVE=ON", "-DLLAMA_CURL=OFF", "-DCMAKE_BUILD_TYPE=Release",
                           "-DCMAKE_BUILD_RPATH_USE_ORIGIN=ON"], cwd=LLAMA_DIR, env=env)
    subprocess.check_call(["cmake", "--build", "build", f"-j{os.cpu_count()}", "--target", "llama-server", "llama-bench"],
                          cwd=LLAMA_DIR, env=env)
    if s.backend != kind:
        s.backend = kind
        s.save()
    print(f"\n✔ llama-server ({kind}) built at {LLAMA_DIR / 'build/bin/llama-server'}")
    return 0


def ls() -> int:
    s = Settings.load()
    snap = hardware.snapshot()
    v, r = planner.budgets(s, snap.gpu.mem_total, snap.ram_total)
    from .download import installed_quants
    print(f"{'key':<28}{'params':<14}{'quant':<12}{'size':>8}  {'fit':<7}{'tok/s':>6}  {'IQ':>3} {'code':>4}  installed")
    for m in CATALOG:
        p = planner.best(m, s, v, r)
        if not p:
            continue
        print(f"{m.key:<28}{m.params_label:<14}{p.quant:<12}{p.size_gb:>6.1f}GB  {p.fit:<7}{p.tps:>6.0f}  {m.iq:>3} {m.code:>4}  {','.join(installed_quants(m))}")
    return 0


async def _pull(key: str, quant: str | None) -> int:
    """Queue a background download and follow it. Ctrl+C stops watching, not downloading."""
    from . import download as dl
    s = Settings.load()
    m = BY_KEY[key]
    snap = hardware.snapshot()
    v, r = planner.budgets(s, snap.gpu.mem_total, snap.ram_total)
    quant = quant or planner.best(m, s, v, r).quant
    j = dl.enqueue(m, quant, vision=s.sees())
    try:
        while True:
            await asyncio.sleep(1)
            j = dl.load(j.id) or j
            print(f"\r{m.name} {quant}: {j.state:<8} {j.pct:5.1f}%  {j.done / 1e9:.1f}/{j.total / 1e9:.1f} GB  "
                  f"{j.speed / 1e6:.1f} MB/s  eta {j.eta}   ", end="", flush=True)
            if j.state not in dl.ACTIVE:
                break
    except (KeyboardInterrupt, asyncio.CancelledError):
        print("\nstill downloading in the background — `coral` → f4 to watch")
        return 0
    print(f"\n{j.state} {j.error}")
    return 0 if j.state == "done" else 1


async def _listen(path: str, language: str) -> int:
    from . import voice
    try:
        r = await voice.transcribe(Settings.load(), path, language)
    except voice.VoiceError as e:
        print(e, file=sys.stderr)
        return 1
    print(r["text"])
    return 0


async def _say(text: str, language: str, out: str) -> int:
    from . import voice
    try:
        path = await voice.speak(Settings.load(), text, language)
    except voice.VoiceError as e:
        print(e, file=sys.stderr)
        return 1
    if out:
        shutil.move(path, out)
        return 0
    try:
        subprocess.run(["ffplay", "-nodisp", "-autoexit", "-loglevel", "error", path], check=False)
    finally:
        os.unlink(path)
    return 0


def _image(a) -> int:
    from . import images
    if a.icmd == "setup":
        try:
            images.setup(images.torch_backend(hardware.gpu().vendor))
        except images.ImageError as e:
            print(f"couldn't set up ComfyUI: {e}", file=sys.stderr)
            return 1
        return 0
    if a.icmd == "import":
        from .imgimport import import_comfy
        try:
            for line in import_comfy(Path(os.path.expanduser(a.folder))):
                print(line, flush=True)
        except images.ImageError as e:
            print(f"couldn't import: {e}", file=sys.stderr)
            return 1
        return 0
    if a.icmd == "run":
        from .imgrun import run
        return asyncio.run(run(Settings.load(), a.port, not a.no_browser, [x for x in a.args if x != "--"]))
    for w in images.workflows():
        miss = images.missing(w)
        print(f"{w['id']:<40} {w['source']:<6} " + (f"missing {', '.join(m['file'] for m in miss)}" if miss else "ready")
              + (f"  ({w['note']})" if w.get("note") else ""))
    return 0


def _table(rows: list[list], empty: str) -> int:
    if not rows:
        print(empty)
        return 0
    w = [max(len(str(r[i])) for r in rows) for i in range(len(rows[0]) - 1)]
    for r in rows:
        print("  ".join(str(c).ljust(n) for c, n in zip(r, w)) + "  " + str(r[-1]))
    return 0


def _schedule(a) -> int:
    from . import schedule
    try:
        if a.scmd == "add":
            j = schedule.add(" ".join(a.prompt), a.at, a.cwd, a.name, a.mode, a.model)
            print(f"{j['id']}  {j['name']}  ({j['calendar']})")
        elif a.scmd == "rm":
            schedule.remove(a.id)
        elif a.scmd in ("on", "off"):
            schedule.turn(a.id, a.scmd == "on")
        elif a.scmd == "run":
            schedule.start(a.id)
            print(f"started: journalctl --user -fu coral-job-{a.id}")
        elif a.scmd == "log":
            import time
            for r in schedule.results(a.id, a.n):
                print(f"{time.strftime('%Y-%m-%d %H:%M', time.localtime(r['time']))}  {'done' if r['ok'] else r['why']}\n{r['text'] or '; '.join(r['errors'])}\n")
        else:
            return _table([[j["id"], "on" if j["on"] else "off", j["when"], j["mode"], j["cwd"], j["name"]] for j in schedule.public()],
                          'nothing scheduled: coral schedule add --at "daily 03:00" --cwd ~/project "…"')
    except (schedule.ScheduleError, OSError) as e:
        print(f"coral schedule: {e}", file=sys.stderr)
        return 1
    return 0


def _plugin(a) -> int:
    from . import plugins
    try:
        if a.pcmd == "add":
            p = plugins.look(a.source)
            print(f"{p['name']} {p['version']}  {p['description']}")
            for k, v in p["has"].items():
                print(f"  {k}: {', '.join(v)}")
            if not a.yes and (p["has"].get("hooks") or p["has"].get("mcp")):
                print("Its hooks and MCP servers run on this computer as you.")
                if input("Install it? [y/N] ").strip().lower() not in ("y", "yes", "s", "si", "sí"):
                    return 1
            print(f"installed in {plugins.add(a.source).path}")
        elif a.pcmd == "rm":
            plugins.remove(a.name)
        elif a.pcmd in ("on", "off"):
            plugins.turn(plugins.get(a.name).name, a.pcmd == "on")
        else:
            return _table([[p.name, "on" if p.on else "off", p.version, p.description] for p in plugins.installed()], "no plugins: coral plugin add <folder, archive or git address>")
    except (plugins.PluginError, OSError, EOFError) as e:
        print(f"coral plugin: {e}", file=sys.stderr)
        return 1
    return 0


def _mcp(a) -> int:
    from .mcp import MCPManager, load_config, save_server
    here = Path.cwd()
    if a.mcmd == "add":
        cfg = {"url": a.target[0]} if a.target[0].startswith(("http://", "https://")) else {"command": a.target[0], "args": a.target[1:]}
        save_server(a.name, cfg)
        return 0
    if a.mcmd == "rm":
        save_server(a.name, None)
        return 0

    async def look() -> int:
        m = MCPManager()
        await m.start_all(here)
        rows = [[n, x.status, f"{len(x.tools)} tools", x.error or ", ".join(t["name"] for t in x.tools)[:120]] for n, x in m.servers.items()]
        await m.stop_all()
        off = [[n, "off", "", ""] for n, c in load_config(here).items() if c.get("disabled")]
        return _table(rows + off, "no MCP servers: coral mcp add <name> <command or address> …")
    return asyncio.run(look())


def _memory(a) -> int:
    from . import memory
    cwd = Path.cwd() if getattr(a, "here", False) else None
    if a.memcmd == "add":
        print("remembered" if memory.add(" ".join(a.fact), cwd) else "that was already there")
        return 0
    if a.memcmd == "rm":
        ok = memory.forget(" ".join(a.fact), None) or memory.forget(" ".join(a.fact), Path.cwd())
        print("forgotten" if ok else "there's no such fact")
        return 0 if ok else 1
    for title, have in (("Everywhere", memory.facts()), (str(Path.cwd()), memory.facts(Path.cwd()))):
        print(title + "\n" + ("\n".join("  - " + f for f in have) or "  nothing"))
    return 0


def _extras() -> int:
    from .api import everything
    d = everything(str(Path.cwd()), Settings.load())
    for k in ("commands", "skills", "agents", "rules"):
        print(k.capitalize())
        for i in d[k]:
            print(f"  {'/' if k == 'commands' else ''}{i['name']:<22}{i['source']:<10}{i['description'][:90]}")
    print("Hooks")
    for h in d["hooks"]:
        print(f"  {h['event']:<15}{h['match'] or 'always':<24}{h['command'][:70]}  ({h['source']})")
    print(f"Check\n  {d['verify'] or 'none found'}")
    if d["trust"]["files"]:
        print(f"This folder's own {', '.join(d['trust']['files'])}: {'trusted' if d['trust']['trusted'] else 'not trusted yet (coral trust)'}")
    return 0


def _runs(a) -> int:
    import json
    import time
    from . import runlog
    if a.id:
        p = runlog.find(a.id)
        if not p:
            print(f"no run {a.id}", file=sys.stderr)
            return 1
        for e in runlog.read(p):
            t, k = time.strftime("%H:%M:%S", time.localtime(e.pop("t"))), e.pop("kind")
            print(f"{t}  {k:<9}" + "  ".join(f"{x}={v if isinstance(v, str) else json.dumps(v)}" for x, v in e.items())[:400])
        return 0
    return _table([[r["id"], r["day"], (r["model"] + " " + r["quant"]).strip()[:32], r["end"], f"{r['requests']} req", f"{r['tools']} tools ({r['failed']} failed)",
                    f"cache {r['cache']:.0%}", r["asked"].replace("\n", " ")[:60]] for r in runlog.runs(a.n)], "no runs yet")


def _template() -> int:
    import httpx
    s = Settings.load()
    try:
        e = httpx.get(f"http://127.0.0.1:{s.daemon_port}/coral/status", timeout=5).json()["engine"]
    except (httpx.HTTPError, ValueError, KeyError):
        print("Coral's daemon isn't running (systemctl --user start coral)", file=sys.stderr)
        return 1
    t = e["template"]
    if e["state"] != "ready":
        print("no model is loaded")
        return 1
    print(f"{e['name']} {e['quant']}: " + ("this llama-server can't say (it has no /apply-template)" if not t["checked"] else "its chat template carries tools"
          if t["tools"] else f"its chat template leaves out {', '.join(t['lost'])}, so Coral writes the tools into the prompt"))
    return 0 if t["tools"] else 1


def main() -> None:
    ap = argparse.ArgumentParser(prog="coral", description="Coral — local AI forge")
    sub = ap.add_subparsers(dest="cmd")
    sp = sub.add_parser("setup", help="build llama.cpp for this machine (CUDA, Vulkan or CPU)")
    sp.add_argument("--update", action="store_true")
    sp.add_argument("--backend", choices=["cuda", "vulkan", "cpu"], help="default: what this machine has")
    sp.add_argument("piece", nargs="?", choices=["llama", "voice", "whisper", "piper", "models"], default="llama",
                    help="llama (llama.cpp, the default), voice (whisper.cpp, piper and their models), or one of those")
    sub.add_parser("ls", help="list catalog with fit/speed for this machine")
    pp = sub.add_parser("pull", help="download a model")
    pp.add_argument("key", choices=list(BY_KEY))
    pp.add_argument("quant", nargs="?")
    sv = sub.add_parser("serve", help="run the Coral daemon (OpenAI-compatible API on 127.0.0.1:8098)")
    sv.add_argument("key", nargs="?", choices=list(BY_KEY), help="a model to load at once")
    sv.add_argument("quant", nargs="?")
    sv.add_argument("--ctx", type=int)
    sv.add_argument("--port", type=int)
    lp = sub.add_parser("listen", help="write down a recording (whisper.cpp or a provider)")
    lp.add_argument("file")
    lp.add_argument("--language", default="auto")
    yp = sub.add_parser("say", help="say something (piper or a provider); --out keeps the WAV")
    yp.add_argument("text")
    yp.add_argument("--language", default="")
    yp.add_argument("--out", default="")
    ip = sub.add_parser("image", help="image generation (ComfyUI): setup, run, import, ls")
    isub = ip.add_subparsers(dest="icmd", required=True)
    isub.add_parser("setup", help="install ComfyUI, its Python and custom nodes into Coral's data folder")
    ir = isub.add_parser("run", help="ComfyUI by itself, with its editor and Coral's workflows, until Ctrl+C")
    ir.add_argument("--port", type=int, default=0, help="another port than Coral's")
    ir.add_argument("--no-browser", action="store_true", help="don't open the editor")
    ir.add_argument("args", nargs=argparse.REMAINDER, metavar="-- …", help="ComfyUI's own options, such as -- --lowvram")
    im = isub.add_parser("import", help="move the models and workflows of another ComfyUI into Coral's")
    im.add_argument("folder", help="that ComfyUI's folder (the one with models/ and user/)")
    isub.add_parser("ls", help="workflows, and the models each is missing")
    rp = sub.add_parser("run", help="work on something with nobody there (scripts, CI): exits with 0 when it's done")
    rp.add_argument("prompt", nargs="*", help="what to do, or /command; - reads it from stdin")
    rp.add_argument("--cwd", default=".", help="the folder to work in (here)")
    rp.add_argument("--mode", choices=["plan", "build", "auto", "all"], default="auto")
    rp.add_argument("--model", default="", help="a local model or provider/model")
    rp.add_argument("--steps", type=int, default=0, help="at most this many")
    rp.add_argument("--yes", action="store_true", help="allow what would ask (leaving the sandbox included)")
    rp.add_argument("--no-verify", action="store_true", help="don't run the folder's tests or build after changes")
    rp.add_argument("--stdin", action="store_true", help="add what comes on stdin to the prompt")
    rp.add_argument("--json", action="store_true", help="everything about the run, as JSON")
    rp.add_argument("--quiet", "-q", action="store_true", help="only the answer")
    rp.add_argument("--job", default="", help=argparse.SUPPRESS)
    cp = sub.add_parser("schedule", help="runs at a time: add, ls, rm, on, off, run, log")
    csub = cp.add_subparsers(dest="scmd")
    ca = csub.add_parser("add")
    ca.add_argument("prompt", nargs="+")
    ca.add_argument("--at", required=True, help='"daily 03:00", "weekdays 9:00", "mon,thu 18:30", "every 30min", or systemd\'s OnCalendar')
    ca.add_argument("--cwd", default=".")
    ca.add_argument("--name", default="")
    ca.add_argument("--mode", choices=["plan", "auto"], default="auto")
    ca.add_argument("--model", default="")
    csub.add_parser("ls")
    for n in ("rm", "on", "off", "run", "log"):
        c = csub.add_parser(n)
        c.add_argument("id")
        if n == "log":
            c.add_argument("-n", type=int, default=3)
    ep = sub.add_parser("eval", help="a small set of tasks, to compare models, quants and prompts")
    ep.add_argument("--model", action="append", help="model, model@quant or provider/model; more than once to compare")
    ep.add_argument("--system", default="", help="a file with another system prompt to try")
    ep.add_argument("--only", action="append", help="a task (more than once for several)")
    ep.add_argument("--repeat", type=int, default=1)
    ep.add_argument("--json", action="store_true")
    ep.add_argument("--results", action="store_true", help="the results kept so far")
    ep.add_argument("--tasks", action="store_true", help="what the tasks are")
    np = sub.add_parser("runs", help="what past runs did")
    np.add_argument("id", nargs="?")
    np.add_argument("-n", type=int, default=20)
    gp = sub.add_parser("plugin", help="plugins: add, ls, rm, on, off")
    gsub = gp.add_subparsers(dest="pcmd")
    ga = gsub.add_parser("add")
    ga.add_argument("source", help="a folder, an archive or a git address")
    ga.add_argument("--yes", action="store_true")
    gsub.add_parser("ls")
    for n in ("rm", "on", "off"):
        gsub.add_parser(n).add_argument("name")
    mp = sub.add_parser("mcp", help="MCP servers: add, ls (starts them and lists their tools), rm")
    msub = mp.add_subparsers(dest="mcmd")
    ma = msub.add_parser("add")
    ma.add_argument("name")
    ma.add_argument("target", nargs=argparse.REMAINDER, help="its address, or its command and arguments")
    msub.add_parser("ls")
    msub.add_parser("rm").add_argument("name")
    yy = sub.add_parser("memory", help="what Coral remembers: ls, add, rm")
    ysub = yy.add_subparsers(dest="memcmd")
    ysub.add_parser("ls")
    ya = ysub.add_parser("add")
    ya.add_argument("fact", nargs="+")
    ya.add_argument("--here", action="store_true", help="only for this folder")
    ysub.add_parser("rm").add_argument("fact", nargs="+")
    sub.add_parser("extras", help="the commands, skills, subagents, rules, hooks and check of this folder")
    tp = sub.add_parser("trust", help="let this folder's hooks, MCP servers, check and allow rules run")
    tp.add_argument("--no", action="store_true", help="stop trusting it")
    sub.add_parser("template", help="whether the loaded model's chat template carries tools")
    a = ap.parse_args()
    if a.cmd == "run":
        from . import headless
        sys.exit(headless.main(a))
    if a.cmd == "eval":
        from . import evals
        sys.exit(evals.main(a))
    if a.cmd == "mcp" and a.mcmd == "add" and not a.target:
        ap.error("mcp add: its address, or its command")
    more = {"schedule": _schedule, "plugin": _plugin, "mcp": _mcp, "memory": _memory, "runs": _runs, "extras": lambda _: _extras(), "template": lambda _: _template()}
    if a.cmd in more:
        sys.exit(more[a.cmd](a))
    if a.cmd == "trust":
        from . import extras
        extras.trust(Path.cwd(), not a.no)
        t = extras.trust_state(Path.cwd())
        print(f"{', '.join(t['files']) or 'this folder has nothing that runs'}{': trusted' if t['files'] and t['trusted'] else ': not trusted' if t['files'] else ''}")
        sys.exit(0)
    if a.cmd == "image":
        sys.exit(_image(a))
    if a.cmd == "listen":
        sys.exit(asyncio.run(_listen(a.file, a.language)))
    if a.cmd == "say":
        sys.exit(asyncio.run(_say(a.text, a.language, a.out)))
    if a.cmd == "setup":
        if a.piece != "llama":
            from . import essentials
            try:
                st = essentials.setup(Settings.load(), only="" if a.piece == "voice" else a.piece)
            except essentials.SetupError as e:
                print(f"couldn't set up: {e}", file=sys.stderr)
                sys.exit(1)
            sys.exit(0 if all(st.values()) else 1)
        sys.exit(setup(a.update, a.backend))
    if a.cmd == "ls":
        sys.exit(ls())
    if a.cmd == "pull":
        sys.exit(asyncio.run(_pull(a.key, a.quant)))
    if a.cmd == "serve":
        from .daemon import serve
        try:
            sys.exit(asyncio.run(serve(a.key, a.quant, a.ctx, a.port)))
        except KeyboardInterrupt:
            sys.exit(0)
    from .app import run
    run()


if __name__ == "__main__":
    main()
