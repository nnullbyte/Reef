"""Coral TUI — Dashboard · Chat · Models."""
from __future__ import annotations

import asyncio
import json
import time
from collections import deque
from dataclasses import replace
from pathlib import Path

from rich.console import Group
from rich.text import Text
from textual import on
from textual.app import App, ComposeResult
from textual.binding import Binding
from textual.containers import Grid, Horizontal, Vertical, VerticalScroll
from textual.screen import ModalScreen
from textual.suggester import SuggestFromList
from textual.widgets import (Button, Collapsible, DataTable, Footer, Input, Markdown, OptionList, Sparkline,
                             Static, TabbedContent, TabPane)
from textual.widgets.option_list import Option

from . import extras, hardware, memory, permissions, planner, providers
from .agent import Agent
from .catalog import BY_KEY, CATALOG, TIER_D, TIER_L, TIER_M, Model
from .config import DATA_DIR, HOME, MODELS_DIR, SESSIONS_DIR, Settings, ensure_dirs, model_settings
from . import download as dl
from .download import ACTIVE, delete, disk_usage_gb, installed_quants
from .mcp import MCPManager
from .client import DaemonServer, daemon_running
from .server import Server, find_binary
from .ui import (ACCENT, BRIGHT, DIM, FAINT, FIT_STYLE, LOGO, MUTED, SOFT, TEXT, THEME, bar, chip, fmt_ctx,
                 fmt_gb, heat, kv, score_bar, spaced)

MEASURED = DATA_DIR / "measured.json"
SLASH = ["/help", "/clear", "/cd ", "/model ", "/mode plan", "/mode build", "/mode auto", "/mode all", "/think on", "/think off",
         "/undo", "/redo", "/changes", "/skills", "/agents", "/memory", "/remember ", "/trust", "/compact", "/mcp", "/tools", "/ctx ", "/save", "/unload", "/quit"]
HELP = """### Coral chat — commands
| Command | What it does |
|---|---|
| `/model <key> [quant]` | load a local model (Tab-complete from the Models tab) |
| `/model <provider>/<model>` | chat with a model through a provider instead (`/providers` lists them) |
| `/unload` | stop the engine and free VRAM |
| `/cd <dir>` | change the agent's working folder |
| `/mode plan\\|build\\|auto\\|all` | read-only · edits and commands ask · nothing in the folder's sandbox asks · nothing asks at all |
| `/undo` · `/redo` · `/changes` | take back the last turn's changes · put them back · what changed since the start |
| `/review` `/test` `/commit` `/init` `/explain` | saved prompts; yours go in `~/.config/coral/commands` or the folder's `.coral/commands` |
| `/skills` · `/agents` · `/memory` · `/remember <fact>` | what it can load, hand work to, and remembers |
| `/trust` | let this folder's own hooks, MCP servers, check and rules run |
| `/think on\\|off` | toggle reasoning for hybrid-thinking models |
| `/ctx <tokens>` | context size for the next load (e.g. `/ctx 65536`) |
| `/compact` | summarise the conversation to free context |
| `/clear` | start a fresh conversation |
| `/mcp` · `/tools` | list MCP servers / all tools |
| `/save` | save transcript to `~/.local/share/coral/sessions` |

**Tips** — `@path/file.py` inlines a file · `Esc` stops generation · `↑/↓` prompt history · `F1 F2 F3` switch tabs.
Project instructions are read from `AGENTS.md` (or `CORAL.md`, `CLAUDE.md`). MCP servers come from `~/.config/coral/mcp.json` and `./.mcp.json`."""


def mono_diff(body: str) -> Text:
    """Diff/command preview in one hue: additions lit, removals faded."""
    t = Text()
    for line in body.splitlines():
        if line.startswith(("+++", "---")):
            t.append(line + "\n", style=DIM)
        elif line.startswith("@@"):
            t.append(line + "\n", style=FAINT)
        elif line.startswith("+"):
            t.append(line + "\n", style=ACCENT)
        elif line.startswith("-"):
            t.append(line + "\n", style=f"{DIM} strike")
        else:
            t.append(line + "\n", style=MUTED)
    return t


# ══ modal: tool permission ═══════════════════════════════════════════════════
class Permission(ModalScreen[str]):
    BINDINGS = [Binding("y", "pick('yes')", "Yes"), Binding("a", "pick('always')", "Always"),
                Binding("s", "pick('save')", "Always, everywhere"), Binding("n,escape", "pick('no')", "No")]

    def __init__(self, tool: str, args: dict, preview: str, why: str = "", rule: str = ""):
        super().__init__()
        self.tool, self.args, self.preview, self.why, self.rule = tool, args, preview, why, rule

    def compose(self) -> ComposeResult:
        with Vertical(id="perm"):
            title = Text("permission  ·  ", style=MUTED)
            title.append(self.tool, style=ACCENT)
            target = self.args.get("path") or self.args.get("url") or ""
            if target:
                title.append(f"  {target}", style=MUTED)
            if self.why:
                title.append(f"\n{self.why}", style=SOFT)
            yield Static(title, id="perm-title")
            lexer = "diff" if self.preview.startswith(("---", "@@")) else "bash" if self.tool == "shell" else "json"
            body = self.preview if lexer != "json" else json.dumps(self.args, indent=2)[:4000]
            with VerticalScroll(id="perm-body"):
                yield Static(mono_diff(body))
            with Horizontal(id="perm-btns"):
                yield Button("allow  y", id="yes", classes="primary")
                yield Button(f"always {self.rule[:36]}  a", id="always")
                yield Button("deny  n", id="no", classes="quiet")

    def action_pick(self, v: str) -> None:
        self.dismiss(v)

    @on(Button.Pressed)
    def _btn(self, e: Button.Pressed) -> None:
        self.dismiss(e.button.id)


# ══ chat message widgets ═════════════════════════════════════════════════════
class ToolBlock(Collapsible):
    def __init__(self, name: str, args: dict):
        self.tname = name
        self.body = Static("", classes="tool-body")
        super().__init__(self.body, title=self._label(name, args, "…"), collapsed=True, classes="tool")

    @staticmethod
    def _label(name: str, a: dict, mark: str) -> str:
        arg = a.get("command") or a.get("pattern") or a.get("path") or a.get("files") or a.get("query") or a.get("url") or a.get("task") or ""
        if name == "todo":
            arg = f"{len(a.get('todos', []))} items"
        if not arg and a:
            arg = json.dumps(a)[:60]
        arg = str(arg).replace("\n", " ")
        return f"{mark} {name}  {arg[:90]}"

    def finish(self, args: dict, result: str, denied: bool) -> None:
        ok = not denied and not result.startswith("ERROR")
        self.title = self._label(self.tname, args, "✓" if ok else "✗")
        self.add_class("ok" if ok else "bad")
        lines = result.splitlines()
        short = "\n".join(lines[:40]) + (f"\n… {len(lines) - 40} more lines" if len(lines) > 40 else "")
        self.body.update(Text(short, style=MUTED))


class DownloadRow(Horizontal):
    """One line in the downloads dropdown: name, hairline progress, and actions."""

    def __init__(self, jid: str):
        super().__init__(classes="dl-row")
        self.jid = jid
        self.info = Static(classes="dl-info")
        self.b1 = Button("", classes="dl-act")
        self.b2 = Button("", classes="dl-act quiet")

    def compose(self) -> ComposeResult:
        yield self.info
        yield self.b1
        yield self.b2

    def show(self, j) -> None:
        t = Text(f"{j.model.name}", style=TEXT if j.state in ACTIVE else MUTED)
        t.append(f"  {j.quant}\n", style=DIM)
        t.append_text(bar(j.pct / 100, 34, color=ACCENT if j.state == "running" else FAINT))
        t.append(f"  {j.pct:4.1f}%\n", style=ACCENT if j.state == "running" else MUTED)
        gb = f"{j.done / 1e9:.1f} / {j.total / 1e9:.1f} GB"
        info = {"running": f"{gb}  ·  {j.speed / 1e6:.1f} MB/s  ·  {j.eta} left",
                "queued": f"{gb}  ·  waiting", "paused": f"{gb}  ·  paused",
                "done": f"{j.total / 1e9:.1f} GB  ·  done", "cancelled": "cancelled",
                "error": f"failed: {j.error[:56]}"}[j.state]
        t.append(info, style=BRIGHT if j.state == "error" else DIM)
        self.info.update(t)
        a1, a2 = {"running": ("pause", "cancel"), "queued": ("pause", "cancel"), "paused": ("resume", "cancel"),
                  "error": ("retry", "clear"), "cancelled": ("retry", "clear"), "done": ("", "clear")}[j.state]
        for b, a in ((self.b1, a1), (self.b2, a2)):
            b.label = a
            b.cmd = f"{'resume' if a == 'retry' else a}:{self.jid}"
            b.display = bool(a)


# ══ the app ══════════════════════════════════════════════════════════════════
class Coral(App):
    CSS_PATH = "app.tcss"
    TITLE = "Coral"
    BINDINGS = [
        Binding("f1", "tab('dash')", "dashboard", priority=True), Binding("f2", "tab('chat')", "chat", priority=True),
        Binding("f3", "tab('models')", "models", priority=True),
        Binding("f4", "downloads", "downloads", priority=True), Binding("escape", "stop", "Stop", show=False),
        Binding("ctrl+l", "clear_chat", "Clear chat", show=False), Binding("ctrl+q", "quit", "quit"),
    ]

    def get_css_variables(self) -> dict[str, str]:
        # app.tcss uses the palette's own names ($ink-dim, $line…), which are needed before
        # the theme is switched to Coral's.
        return {**super().get_css_variables(), **THEME.variables}

    def __init__(self):
        super().__init__()
        ensure_dirs()
        self.s = Settings.load()
        # With Coral's daemon running, it owns the engine (Reef may be using the same model).
        self.server = DaemonServer(self.s) if daemon_running(self.s) else Server()
        self.remote = ""          # "provider/model" while chatting through a provider
        self.jobs: list[dl.Job] = []
        self._jstate: dict[str, str] = {}
        self.drop_open = False
        self.mcp = MCPManager()
        self.agent = Agent(Path.cwd(), self.mcp, self.s, work=Path.cwd().resolve() != HOME)
        self.agent.route = self.route
        self.agent.emit = self.live
        self.h = {k: deque([0.0] * 60, maxlen=60) for k in ("gpu", "vram", "cpu", "ram", "tps")}
        self.snap = hardware.snapshot(str(MODELS_DIR))
        self.vram_gb, self.ram_gb = planner.budgets(self.s, self.snap.gpu.mem_total or 0, self.snap.ram_total)
        self.sel: dict[str, str] = {}
        self.plans: dict[str, planner.Plan | None] = {}
        self.tier = "All"
        self.sort = "iq"
        self.query_text = ""
        self.cur_key: str | None = None
        self.measured = self._load_measured()
        self.last_stats: dict = {}
        self.session_tokens = 0
        self.history: list[str] = []
        self.hist_i = 0
        self.busy = False
        self.disk_used = disk_usage_gb()
        self._replan()

    # ── the agent's side ───────────────────────────────────────────────
    def route(self, model: str) -> tuple:
        """A model's name → where to ask: a provider's, or the one that's loaded here."""
        p, name = providers.resolve(self.s, model)
        if not p.local:
            return p.base_url, p.headers(), False, name
        return f"{self.server.url}/v1", {}, True, name if getattr(self.server, "remote", False) else self.agent.model_name

    def use_local(self, m: Model, ctx: int) -> None:
        self.agent.use(providers.Provider("local", f"{self.server.url}/v1", local=True), m.key, ctx)
        self.agent.quant = self.server.quant
        self.agent.tool_style = model_settings(self.s, m.key).get("tool_format") or ("native" if self.server.template["tools"] else "prompt")
        self.agent.thaw()

    async def live(self, ev) -> None:
        """What happens inside a tool: a command's last line, a subagent's step."""
        tb = getattr(self, "_last_tool", None)
        if tb and ev.kind == "output":
            tb.body.update(Text(ev.text[-2000:], style=DIM))
        elif tb and ev.kind == "sub" and ev.data.get("kind") == "tool_call":
            tb.title = ToolBlock._label(f"{ev.text} · {ev.data['tool']}", ev.data.get("args") or {}, "…")

    # ── data helpers ───────────────────────────────────────────────────
    def _load_measured(self) -> dict:
        try:
            return json.loads(MEASURED.read_text())
        except Exception:
            return {}

    def _replan(self) -> None:
        for m in CATALOG:
            best = planner.best(m, self.s, self.vram_gb, self.ram_gb)
            q = self.s.last_quant.get(m.key) or (installed_quants(m) or [None])[0] or (best.quant if best else None)
            if q and q in m.sizes:
                self.sel[m.key] = q
                self.plans[m.key] = best if best and best.quant == q else planner.plan(m, q, self.s, self.vram_gb, self.ram_gb)
            else:
                self.plans[m.key] = best
                if best:
                    self.sel[m.key] = best.quant

    def tps_for(self, m: Model) -> tuple[float, bool]:
        q = self.sel.get(m.key, "")
        if f"{m.key}:{q}" in self.measured:
            return self.measured[f"{m.key}:{q}"], True
        p = self.plans.get(m.key)
        return (p.tps if p else 0.0), False

    # ── layout ─────────────────────────────────────────────────────────
    def compose(self) -> ComposeResult:
        with Horizontal(id="topbar"):
            yield Static(id="topinfo")
            yield Button("↓  downloads", id="dl-btn")
        with Vertical(id="dl-drop"):
            yield Static(id="dl-head")
            yield VerticalScroll(id="dl-rows")
            yield Static(id="dl-foot")
        with TabbedContent(initial="dash"):
            with TabPane("dashboard", id="dash"):
                with VerticalScroll(id="dash-scroll"):
                    with Grid(id="dash-grid"):
                        with Vertical(classes="card", id="c-gpu"):
                            yield Static(id="gpu-info")
                            yield Sparkline(list(self.h["gpu"]), id="sp-gpu", summary_function=max)
                        with Vertical(classes="card", id="c-cpu"):
                            yield Static(id="cpu-info")
                            yield Sparkline(list(self.h["cpu"]), id="sp-cpu", summary_function=max)
                        with Vertical(classes="card", id="c-mem"):
                            yield Static(id="mem-info")
                            yield Sparkline(list(self.h["ram"]), id="sp-ram", summary_function=max)
                        with Vertical(classes="card", id="c-engine"):
                            yield Static(id="engine-info")
                        with Vertical(classes="card", id="c-perf"):
                            yield Static(id="perf-info")
                            yield Sparkline(list(self.h["tps"]), id="sp-tps", summary_function=max)
                        with Vertical(classes="card", id="c-lib"):
                            yield Static(id="lib-info")
                    with Horizontal(id="dash-bottom"):
                        with Vertical(classes="card", id="c-picks"):
                            yield Static(id="picks")
                        with Vertical(classes="card", id="c-log"):
                            yield Static(id="srv-log")
            with TabPane("chat", id="chat"):
                with Horizontal():
                    with Vertical(id="chat-main"):
                        yield VerticalScroll(id="log")
                        yield Static(id="status-line")
                        yield Input(placeholder="Ask anything, or /help …   (@file to attach)", id="prompt",
                                    suggester=SuggestFromList(SLASH + [f"/model {m.key}" for m in CATALOG], case_sensitive=False))
                    with VerticalScroll(id="chat-side"):
                        yield Static(id="side-session", classes="side")
                        yield Static(id="side-todos", classes="side")
                        yield Static(id="side-mcp", classes="side")
            with TabPane("models", id="models"):
                with Horizontal():
                    with Vertical(id="models-left"):
                        with Horizontal(id="filters"):
                            yield Input(placeholder="⌕ search name, maker, tag…", id="search")
                            for t, label in (("All", "all"), ("MoEL", "moe 70b+"), ("MoEM", "moe 15–40b"), ("Dense", "dense"), ("Installed", "installed")):
                                yield Button(label, id=f"t-{t}", classes="tier" + (" on" if t == "All" else ""))
                        yield Static(id="sort-line")
                        yield DataTable(id="table", cursor_type="row", zebra_stripes=True)
                    with VerticalScroll(id="detail"):
                        yield Static(id="d-head")
                        yield Static(id="d-scores")
                        yield Static(spaced("quantization") + "     ↵ select", classes="d-label")
                        yield OptionList(id="d-quants")
                        with Horizontal(id="d-btns"):
                            yield Button("download", id="b-dl", classes="primary")
                            yield Button("load", id="b-load")
                            yield Button("delete", id="b-del", classes="quiet")
                        yield Static(id="d-dl")
        yield Footer()

    async def on_mount(self) -> None:
        self.register_theme(THEME)
        self.theme = "coral"
        for cid, title in (("c-gpu", "gpu"), ("c-cpu", "cpu"), ("c-mem", "memory"), ("c-engine", "engine"),
                           ("c-perf", "performance"), ("c-lib", "library"), ("c-picks", "for this machine"),
                           ("c-log", "engine log")):
            self.query_one(f"#{cid}").border_title = spaced(title)
        t = self.query_one("#table", DataTable)
        for col, w in (("", 1), ("model", 23), ("maker", 9), ("params", 11), ("quant", 11), ("size", 7),
                       ("fit", 8), ("tok/s", 5), ("intel.", 10), ("code", 10), ("ctx", 4), ("date", 5)):
            t.add_column(col, width=w, key=col or "inst")
        self.fill_table()
        self.welcome()
        self.tick()
        self.set_interval(1.0, self.tick)
        self.set_interval(0.5, self.tick_downloads)
        resumed = dl.recover()
        if resumed:
            names = ", ".join(f"{j.model.name} {j.quant}" for j in resumed)
            self.notify(f"Resuming interrupted download: {names}", title="download", timeout=8)
        self.tick_downloads()
        self._jstate = {j.id: j.state for j in self.jobs}
        self.run_worker(self.start_mcp(), exclusive=False)
        if getattr(self.server, "remote", False):
            await self.server.sync()
            if self.server.state == "ready" and self.server.model:
                m = self.server.model
                self.use_local(m, self.server.ctx)
                self.notify(f"Using Coral's daemon: {m.name} is loaded.", title="engine")
            else:
                self.notify("Using Coral's daemon (127.0.0.1:%d)." % self.s.daemon_port, title="engine")
        elif not find_binary(self.s):
            self.notify("llama-server not found. Run `coral setup` to build llama.cpp for this machine.", severity="error", timeout=15)
        elif self.s.last_model in BY_KEY and installed_quants(BY_KEY[self.s.last_model]):
            m = BY_KEY[self.s.last_model]
            self.run_worker(self.load_model(m, self.sel.get(m.key) or installed_quants(m)[0]), group="load")

    async def start_mcp(self) -> None:
        await self.mcp.start_all(self.agent.ws.cwd)
        self.refresh_side()

    # ── periodic refresh ───────────────────────────────────────────────
    def tick(self) -> None:
        if not self.query("#dl-btn"):
            return
        if getattr(self.server, "remote", False):
            self.run_worker(self.server.sync(), group="sync", exclusive=True)
        s = self.snap = hardware.snapshot(str(MODELS_DIR))
        g = s.gpu
        vfrac = g.mem_used / g.mem_total if g.mem_total else 0
        for k, v in (("gpu", g.util), ("vram", vfrac * 100), ("cpu", s.cpu), ("ram", s.ram_used / s.ram_total * 100)):
            self.h[k].append(v)
        self.update_topbar()
        if self.query_one(TabbedContent).active == "dash":
            self.render_dash()
        self.refresh_side()

    def update_topbar(self) -> None:
        g, s = self.snap.gpu, self.snap
        t = Text()
        t.append(" ◌ coral", style=ACCENT)
        t.append("    ", style=MUTED)
        st = "ready" if self.remote else self.server.state
        dot = {"ready": ACCENT, "loading": SOFT, "error": BRIGHT}.get(st, DIM)
        t.append("● ", style=dot)
        if self.remote:
            t.append(self.remote, style=TEXT)
            t.append("  via api", style=DIM)
        elif self.server.model:
            t.append(f"{self.server.model.name}", style=TEXT)
            t.append(f"  {self.server.quant}", style=DIM)
            if st == "loading":
                t.append("  loading…", style=SOFT)
        else:
            t.append("no model loaded", style=MUTED)
        if g.mem_total:
            t.append("      vram ", style=DIM)
            t.append_text(bar(g.mem_used / max(g.mem_total, 1), 8))
            t.append(f" {g.mem_used / 1024:.1f}/{g.mem_total / 1024:.0f}G", style=TEXT)
        t.append("      ram ", style=DIM)
        t.append_text(bar(s.ram_used / s.ram_total, 8))
        t.append(f" {s.ram_used:.0f}/{s.ram_total:.0f}G", style=TEXT)
        if self.last_stats:
            t.append(f"    {self.last_stats.get('predicted_per_second', 0):.1f} tok/s", style=ACCENT)
        self.query_one("#topinfo", Static).update(t)

    def render_dash(self) -> None:
        s, g = self.snap, self.snap.gpu
        W = 24
        vfrac = g.mem_used / g.mem_total if g.mem_total else 0
        gpu = Group(
            Text(g.name, style=TEXT),
            kv("Util", bar(g.util / 100, W) + Text(f" {g.util:>3.0f}%")),
            kv("VRAM", bar(vfrac, W) + Text(f" {g.mem_used / 1024:.1f}/{g.mem_total / 1024:.0f} GB")),
            kv("Power", bar(g.power / max(g.power_limit, 1), W, color=SOFT) + Text(f" {g.power:.0f}/{g.power_limit:.0f} W")),
            kv("Temp", Text(f"{g.temp:.0f}°C", style=heat(g.temp / 90)) + Text(f"   fan {g.fan}%   core {g.clock_sm} MHz   mem {g.clock_mem} MHz", style=MUTED)),
        )
        self.query_one("#gpu-info", Static).update(gpu)
        self.query_one("#sp-gpu", Sparkline).data = list(self.h["gpu"])

        cores = Text()
        for c in s.per_core:
            cores.append("▁▂▃▄▅▆▇█"[min(7, int(c / 12.5))], style=heat(c / 100))
        cpu = Group(
            Text(hardware.cpu_name(), style=TEXT),
            kv("Load", bar(s.cpu / 100, W) + Text(f" {s.cpu:>3.0f}%")),
            kv("Threads", cores + Text(f"  {len(s.per_core)} threads", style=MUTED)),
            kv("Clock", f"{s.cpu_freq / 1000:.2f} GHz"),
            kv("Engine", f"{self.s.engine()} · {self.s.gen_threads()} gen / {self.s.all_threads()} batch threads", MUTED),
        )
        self.query_one("#cpu-info", Static).update(cpu)
        self.query_one("#sp-cpu", Sparkline).data = list(self.h["cpu"])

        p = self.plans.get(self.server.model.key) if self.server.model else None
        split = Text()
        if p:
            gw = max(1, round(16 * p.gpu_gb / p.size_gb))
            split.append("━" * gw, style=ACCENT).append("━" * (16 - gw), style=FAINT)
            split.append(f" {p.gpu_gb:.1f}g gpu · {p.cpu_gb:.1f}g ram", style=MUTED)
        else:
            split.append("load a model to see its split", style=DIM)
        mem = Group(
            Text("system memory", style=TEXT),
            kv("RAM", bar(s.ram_used / s.ram_total, W) + Text(f" {s.ram_used:.1f}/{s.ram_total:.0f} GB")),
            kv("Swap", Text(f"{s.swap_used:.1f} GB", style=SOFT if s.swap_used > 1 else MUTED)),
            kv("Weights", split),
            kv("Budget", Text(f"{self.vram_gb:.1f} GB VRAM + {self.ram_gb:.0f} GB RAM for models", style=MUTED)),
        )
        self.query_one("#mem-info", Static).update(mem)
        self.query_one("#sp-ram", Sparkline).data = list(self.h["ram"])

        sv = self.server
        stc = {"ready": ACCENT, "loading": SOFT, "error": BRIGHT}.get(sv.state, MUTED)
        eng = [kv("State", Text(f"● {sv.state}", style=stc))]
        if sv.model:
            fit_c, fit_l = FIT_STYLE.get(p.fit if p else "", (MUTED, "?"))
            eng += [kv("Model", Text(sv.model.name, style=ACCENT)),
                    kv("Quant", f"{sv.quant}  ·  {fmt_gb(p.size_gb) if p else ''}"),
                    kv("Context", f"{fmt_ctx(sv.ctx)} tokens  ·  KV {self.s.kv_quant}"),
                    kv("Fit", Text(fit_l, style=fit_c)),
                    kv("Offload", Text((sv.offload or "auto-fit (llama.cpp --fit)")[:70], style=MUTED)),
                    kv("Endpoint", f"{sv.url}/v1  ·  up {sv.uptime}", MUTED)]
        else:
            eng += [Text(""), Text("No model loaded.", style=MUTED),
                    Text("Press F3 → pick a model → Download → Load.", style=DIM)]
        if not find_binary(self.s):
            eng.append(Text("llama-server missing — run `coral setup`", style=BRIGHT))
        self.query_one("#engine-info", Static).update(Group(*eng))

        st = self.last_stats
        ctx_used = self.agent.last_prompt_tokens
        perf = Group(
            kv("Decode", Text(f"{st.get('predicted_per_second', 0):.1f} tok/s", style=SOFT)),
            kv("Prefill", f"{st.get('prompt_per_second', 0):.0f} tok/s"),
            kv("Context", bar(ctx_used / max(sv.ctx or self.s.ctx, 1), W, gradient=(FAINT, ACCENT))
               + Text(f" {ctx_used:,}/{(sv.ctx or self.s.ctx):,}")),
            kv("Session", f"{self.session_tokens:,} tokens generated"),
            kv("Estimate", Text(f"{p.tps:.0f} tok/s predicted for this rig" if p else "—", style=MUTED)),
        )
        self.query_one("#perf-info", Static).update(perf)
        self.query_one("#sp-tps", Sparkline).data = list(self.h["tps"])

        inst = [(m, q) for m in CATALOG for q in installed_quants(m)]
        lib = [kv("Installed", Text(f"{len(inst)} models  ·  {self.disk_used:.0f} GB", style=TEXT)),
               kv("Disk free", Text(f"{s.disk_free:.0f} GB", style=BRIGHT if s.disk_free < 30 else TEXT))]
        for m, q in inst[:5]:
            lib.append(Text(f"  ▪ {m.name}", style=TEXT) + Text(f"  {q}", style=MUTED))
        for j in self.jobs:
            if j.state in ACTIVE:
                lib.append(Text(f"↓ {j.model.name} ", style=TEXT) + bar(j.pct / 100, 14, color=ACCENT)
                           + Text(f" {j.pct:4.1f}%  {j.speed / 1e6:.0f} MB/s  eta {j.eta}", style=MUTED))
        self.query_one("#lib-info", Static).update(Group(*lib))

        self.query_one("#picks", Static).update(self.render_picks())
        logt = Text()
        for line in list(sv.log)[-9:]:
            logt.append(line[:160] + "\n", style=DIM if not line.startswith("$") else SOFT)
        self.query_one("#srv-log", Static).update(logt or Text("engine idle", style=DIM))

    def render_picks(self) -> Group:
        def ok(m):
            p = self.plans.get(m.key)
            return p and p.fit in ("GPU", "Hybrid")
        good = [m for m in CATALOG if ok(m)]
        rows = []
        picks = [
            ("smartest", max(good, key=lambda m: planner.effective_iq(m, self.plans[m.key]) + min(self.tps_for(m)[0], 20) / 10, default=None)),
            ("best coder", max(good, key=lambda m: m.code * planner.QUANT_QUALITY.get(self.sel[m.key], .9) + min(self.tps_for(m)[0], 20) / 8, default=None)),
            ("fastest", max([m for m in good if m.iq >= 58], key=lambda m: self.tps_for(m)[0], default=None)),
            ("all in vram", max([m for m in good if self.plans[m.key].fit == "GPU"], key=lambda m: m.iq, default=None)),
        ]
        for label, m in picks:
            if not m:
                continue
            p = self.plans[m.key]
            t = Text(f"{label:<16}", style=SOFT)
            t.append(f"{m.name:<26}", style=TEXT)
            t.append(f"{self.sel[m.key]:<12}", style=MUTED)
            t.append(f"~{self.tps_for(m)[0]:>4.0f} tok/s  ", style=ACCENT)
            t.append_text(score_bar(planner.effective_iq(m, p), 8))
            rows.append(t)
        rows.append(Text("\nSpeeds are estimates until you run a model; measured numbers replace them.", style=DIM))
        return Group(*rows)

    def tick_downloads(self) -> None:
        if not self.query("#dl-btn"):      # closing: the timer can outlive the widgets
            return
        self.jobs = dl.jobs()
        for j in self.jobs:
            prev = self._jstate.get(j.id)
            if prev and prev != j.state and j.state in ("done", "error"):
                self._job_finished(j)
            self._jstate[j.id] = j.state
        active = [j for j in self.jobs if j.state in ACTIVE]
        btn = self.query_one("#dl-btn", Button)
        run = next((j for j in active if j.state == "running"), None)
        label = f"↓  {run.pct:.0f}%  ·  {len(active)}" if run else f"↓  {len(active)} queued" if active else "↓  downloads"
        if str(btn.label) != label:
            btn.label = label
        btn.set_class(bool(active), "busy")
        if self.drop_open:
            self.render_drop()
        if self.cur_key and any(j.key == self.cur_key for j in self.jobs):
            self.render_detail(self.cur_key, quants=False)

    # ── downloads dropdown ─────────────────────────────────────────────
    def action_downloads(self) -> None:
        self.drop_open = not self.drop_open
        self.query_one("#dl-drop").set_class(self.drop_open, "open")
        if self.drop_open:
            self.render_drop()

    @on(Button.Pressed, "#dl-btn")
    def _dl_btn(self) -> None:
        self.action_downloads()

    def render_drop(self) -> None:
        rows = self.query_one("#dl-rows", VerticalScroll)
        have = {r.jid: r for r in rows.query(DownloadRow)}
        ids = [j.id for j in reversed(self.jobs)]
        for jid, row in have.items():
            if jid not in ids:
                row.remove()
        for j in reversed(self.jobs):
            if j.id in have:
                have[j.id].show(j)
            else:
                r = DownloadRow(j.id)
                rows.mount(r)
                r.show(j)
        active = [j for j in self.jobs if j.state in ACTIVE]
        speed = sum(j.speed for j in active)
        head = Text(spaced("downloads"), style=MUTED)
        if active:
            head.append(f"      {len(active)} active  ·  {speed / 1e6:.1f} MB/s", style=DIM)
        self.query_one("#dl-head", Static).update(head)
        foot = Text("nothing here yet — pick a model in models (f3) and press d" if not self.jobs else
                    "downloads keep running after coral closes  ·  f4 / esc to close", style=DIM)
        self.query_one("#dl-foot", Static).update(foot)

    @on(Button.Pressed, ".dl-act")
    def _dl_action(self, e: Button.Pressed) -> None:
        cmd, jid = e.button.cmd.split(":", 1)
        dl.control(jid, cmd)
        self.tick_downloads()

    def _job_finished(self, j: dl.Job) -> None:
        self.disk_used = disk_usage_gb()
        if j.state == "done":
            self.notify(f"{j.model.name} {j.quant} is ready — press l in models to load.", title="downloaded", timeout=8)
        else:
            self.notify(f"{j.model.name}: {j.error}", title="download failed", severity="error", timeout=12)
        self.fill_table()
        if self.cur_key:
            self.render_detail(self.cur_key)

    # ── models tab ─────────────────────────────────────────────────────
    def visible_models(self) -> list[Model]:
        tiers = {"MoEL": TIER_L, "MoEM": TIER_M, "Dense": TIER_D}
        out = []
        q = self.query_text.lower()
        for m in CATALOG:
            if self.tier in tiers and m.tier != tiers[self.tier]:
                continue
            if self.tier == "Installed" and not installed_quants(m):
                continue
            if q and q not in f"{m.name} {m.maker} {m.key} {' '.join(m.tags)} {m.tier}".lower():
                continue
            out.append(m)
        keyf = {"iq": lambda m: -m.iq, "code": lambda m: -m.code, "speed": lambda m: -self.tps_for(m)[0],
                "size": lambda m: (self.plans[m.key].size_gb if self.plans.get(m.key) else 999),
                "new": lambda m: m.released, "fit": lambda m: (planner.FIT_ORDER.get(self.plans[m.key].fit, 9) if self.plans.get(m.key) else 9, -m.iq)}
        out.sort(key=keyf[self.sort], reverse=self.sort == "new")
        return out

    def fill_table(self) -> None:
        t = self.query_one("#table", DataTable)
        keep = self.cur_key
        t.clear()
        models = self.visible_models()
        for m in models:
            p = self.plans.get(m.key)
            inst = installed_quants(m)
            loaded = self.server.model is m
            mark = Text("◉", style=ACCENT) if loaded else Text("●", style=SOFT) if inst else Text("·", style=DIM)
            name = Text(m.name, style=TEXT)
            if "new" in m.tags:
                name.append("  new", style=ACCENT)
            fit_c, fit_l = FIT_STYLE.get(p.fit, (MUTED, "?")) if p else (MUTED, "?")
            tps, real = self.tps_for(m)
            t.add_row(mark, name, Text(m.maker, style=MUTED), Text(m.params_label, style=SOFT if m.moe else MUTED),
                      Text(self.sel.get(m.key, "—"), style=MUTED), Text(fmt_gb(p.size_gb) if p else "—"),
                      Text(fit_l, style=fit_c), Text(f"{'' if real else '~'}{tps:.0f}", style=ACCENT if real else TEXT),
                      score_bar(planner.effective_iq(m, p), 6), score_bar(m.code, 6, lo=FAINT, hi=SOFT),
                      Text(fmt_ctx(m.ctx), style=MUTED), Text(m.released[2:], style=MUTED), key=m.key)
        labels = {"iq": "intelligence", "code": "coding", "speed": "speed", "size": "size", "new": "newest", "fit": "fit"}
        sl = Text(f" {len(models)} models  ·  sort: ", style=MUTED)
        sl.append(labels[self.sort], style=SOFT)
        sl.append("   [s] sort  [d] download  [l] load  [x] delete   ", style=DIM)
        sl.append(f"budget {self.vram_gb:.1f}G VRAM + {self.ram_gb:.0f}G RAM  ·  ● GPU ◐ Hybrid ◔ Tight ○ Disk", style=DIM)
        self.query_one("#sort-line", Static).update(sl)
        if keep and keep in [m.key for m in models]:
            t.move_cursor(row=t.get_row_index(keep))
        elif models:
            self.render_detail(models[0].key)

    def render_detail(self, key: str, quants: bool = True) -> None:
        self.cur_key = key
        m = BY_KEY[key]
        p = self.plans.get(key)
        head = Text()
        head.append(f"{m.name}\n", style=ACCENT)
        head.append(f"{m.maker}  ·  {m.tier}  ·  released {m.released}  ·  {fmt_ctx(m.ctx)} context\n", style=MUTED)
        head.append(f"{m.repo}\n\n", style=DIM)
        head.append(m.blurb + "\n\n", style=TEXT)
        for tg in m.tags:
            head.append_text(chip(tg))
            head.append("   ")
        self.query_one("#d-head", Static).update(head)
        tps, real = self.tps_for(m)
        sc = [kv("Intelligence", score_bar(planner.effective_iq(m, p), 18), lw=14),
              kv("Coding", score_bar(m.code, 18, lo=FAINT, hi=SOFT), lw=14),
              kv("Speed", bar(min(tps, 80) / 80, 18, gradient=(FAINT, ACCENT)) + Text(f" {tps:.0f} tok/s {'measured' if real else 'est.'}"), lw=14)]
        if p:
            fit_c, fit_l = FIT_STYLE[p.fit]
            sc += [kv("Fit", Text(fit_l, style=fit_c) + Text(f"   {p.gpu_gb:.1f}g gpu · {p.cpu_gb:.1f}g ram · {p.kv_gb:.1f}g kv", style=MUTED), lw=14),
                   kv("Prefill", Text(f"~{p.pp_tps:,} tok/s", style=MUTED), lw=14),
                   kv("Params", Text(f"{m.total_b:g}B total · {m.active_b:g}B active per token", style=MUTED), lw=14)]
            if p.fit == "Disk":
                sc.append(Text("\nThis model is larger than VRAM+RAM; it will page weights from the NVMe (well under 1 tok/s).", style=BRIGHT))
            elif p.fit == "Tight":
                sc.append(Text("\nSlightly over budget: works via mmap paging; close other apps for best speed.", style=SOFT))
        sc.append(Text("\nScores are Coral estimates from model cards; quality shown at the selected quant.", style=DIM))
        self.query_one("#d-scores", Static).update(Group(*sc))
        if quants:
            ol = self.query_one("#d-quants", OptionList)
            ol.clear_options()
            inst = installed_quants(m)
            best = planner.best(m, self.s, self.vram_gb, self.ram_gb)
            for q, size in m.quants():
                qp = planner.plan(m, q, self.s, self.vram_gb, self.ram_gb)
                fc, fl = FIT_STYLE[qp.fit]
                on_ = q == self.sel.get(key)
                t = Text("◉ " if on_ else "○ ", style=ACCENT if on_ else DIM)
                t.append(f"{q:<12}", style=BRIGHT if on_ else TEXT)
                t.append(f"{size:>5.1f}g  ", style=MUTED)
                t.append(f"{fl:<9}", style=fc)
                t.append(f"{qp.tps:>3.0f} t/s  q{qp.quality * 100:.0f}", style=MUTED)
                if q in inst:
                    t.append("  ✓", style=ACCENT)
                if best and q == best.quant:
                    t.append(" ★", style=SOFT)
                ol.add_option(Option(t, id=q))
        jobs = [j for j in self.jobs if j.key == m.key and j.state != "done"]
        dl = Text()
        for j in jobs:
            c = {"running": ACCENT, "queued": SOFT, "error": BRIGHT}.get(j.state, MUTED)
            dl.append(f"{j.quant}  {j.state}  ", style=c)
            if j.state == "running":
                dl.append_text(bar(j.pct / 100, 22, color=SOFT))
                dl.append(f" {j.pct:.1f}%  {j.done / 1e9:.1f}/{j.total / 1e9:.1f} GB  {j.speed / 1e6:.0f} MB/s  eta {j.eta}", style=MUTED)
            if j.error:
                dl.append(f"\n{j.error}", style=BRIGHT)
            dl.append("\n")
        self.query_one("#d-dl", Static).update(dl)

    @on(DataTable.RowHighlighted, "#table")
    def _row(self, e: DataTable.RowHighlighted) -> None:
        if e.row_key and e.row_key.value:
            self.render_detail(e.row_key.value)

    @on(OptionList.OptionSelected, "#d-quants")
    def _quant(self, e: OptionList.OptionSelected) -> None:
        if not self.cur_key:
            return
        m = BY_KEY[self.cur_key]
        q = e.option.id
        self.sel[m.key] = q
        self.plans[m.key] = planner.plan(m, q, self.s, self.vram_gb, self.ram_gb)
        self.s.last_quant[m.key] = q
        self.s.save()
        idx = e.option_index
        self.render_detail(m.key)
        self.query_one("#d-quants", OptionList).highlighted = idx
        self.fill_table()

    @on(Input.Changed, "#search")
    def _search(self, e: Input.Changed) -> None:
        self.query_text = e.value
        self.fill_table()

    @on(Button.Pressed, ".tier")
    def _tier(self, e: Button.Pressed) -> None:
        for b in self.query(".tier"):
            b.set_class(b is e.button, "on")
        self.tier = e.button.id[2:]
        self.fill_table()

    @on(Button.Pressed, "#b-dl")
    def action_download(self) -> None:
        if not self.cur_key:
            return
        m = BY_KEY[self.cur_key]
        q = self.sel.get(m.key)
        if not q:
            return
        if q in installed_quants(m):
            self.notify(f"{m.name} {q} is already installed.")
            return
        size = m.sizes.get(q, 0)
        if size > self.snap.disk_free - 5:
            self.notify(f"Not enough disk: needs {size:.0f} GB, {self.snap.disk_free:.0f} GB free.", severity="error")
            return
        dl.enqueue(m, q, vision=self.s.vision)
        self.notify(f"{m.name} · {q} ({fmt_gb(size)}) queued. It keeps downloading even if you close coral — f4 to watch.",
                    title="download")
        self.tick_downloads()

    @on(Button.Pressed, "#b-load")
    def action_load(self) -> None:
        if not self.cur_key:
            return
        m = BY_KEY[self.cur_key]
        inst = installed_quants(m)
        q = self.sel.get(m.key)
        if q not in inst:
            if not inst:
                self.notify("Download it first ([d]).", severity="warning")
                return
            q = inst[0]
        self.run_worker(self.load_model(m, q), group="load", exclusive=True)

    @on(Button.Pressed, "#b-del")
    def action_delete(self) -> None:
        if not self.cur_key:
            return
        m = BY_KEY[self.cur_key]
        q = self.sel.get(m.key)
        if q not in installed_quants(m):
            self.notify("That quant isn't installed.", severity="warning")
            return
        if self.server.model is m and self.server.quant == q:
            self.notify("Unload it first (/unload).", severity="warning")
            return
        delete(m, q)
        self.disk_used = disk_usage_gb()
        self.notify(f"Deleted {m.name} {q}")
        self.fill_table()
        self.render_detail(m.key)

    def key_s(self) -> None:
        if self.query_one(TabbedContent).active == "models" and not isinstance(self.focused, Input):
            order = ["iq", "code", "speed", "fit", "size", "new"]
            self.sort = order[(order.index(self.sort) + 1) % len(order)]
            self.fill_table()

    def key_d(self) -> None:
        if self.query_one(TabbedContent).active == "models" and not isinstance(self.focused, Input):
            self.action_download()

    def key_l(self) -> None:
        if self.query_one(TabbedContent).active == "models" and not isinstance(self.focused, Input):
            self.action_load()

    def key_x(self) -> None:
        if self.query_one(TabbedContent).active == "models" and not isinstance(self.focused, Input):
            self.action_delete()

    # ── engine ─────────────────────────────────────────────────────────
    async def load_model(self, m: Model, q: str) -> None:
        prev = self.plans.get(m.key)
        own = model_settings(self.s, m.key)      # the model's own settings (the Coral app's)
        ctx = prev.ctx if prev and prev.quant == q and prev.ctx else min(own.get("ctx") or self.s.ctx, m.ctx)
        self.sel[m.key] = q
        self.plans[m.key] = planner.plan(m, q, self.s, self.vram_gb, self.ram_gb, ctx)
        self.notify(f"Loading {m.name} {q} · {fmt_ctx(ctx)} ctx…", title="engine")
        self.server.model, self.server.quant = m, q
        self.update_topbar()
        try:
            await self.server.start(m, q, replace(self.s, kv_quant=own.get("kv_quant", self.s.kv_quant), extra_args=own.get("extra_args", self.s.extra_args),
                                                      chat_template=own.get("chat_template", self.s.chat_template)), ctx)
        except Exception as e:
            self.server.state = "error"
            self.server.log.append(str(e))
        if self.server.state == "ready":
            self.use_local(m, self.server.ctx or ctx)
            self.remote = ""
            self.s.last_model = m.key
            self.s.save()
            self.notify(f"{m.name} is ready.", title="● Engine ready")
            self.sys_note(f"Loaded **{m.name}** `{q}` · {fmt_ctx(ctx)} context · {self.plans[m.key].fit} fit")
        else:
            tail = "\n".join(list(self.server.log)[-6:])
            self.notify(f"Failed to load {m.name}. See the engine log on the Dashboard.\n{tail[-300:]}",
                        severity="error", timeout=15)
        self.fill_table()

    # ── chat ───────────────────────────────────────────────────────────
    def welcome(self) -> None:
        logo = Text()
        for line in LOGO.splitlines():
            for i, ch in enumerate(line):
                if ch in "·˚✧":
                    logo.append(ch, style=DIM)
                else:   # the "o" glyph (columns 7-9) carries the accent
                    logo.append(ch, style=ACCENT if 7 <= i <= 9 else BRIGHT)
            logo.append("\n")
        logo.append("\n\n   a quiet local intelligence  ·  ", style=MUTED)
        logo.append(f"{self.snap.gpu.name} · {self.snap.ram_total:.0f} GB · {hardware.cpu_name()}\n", style=SOFT)
        logo.append("\n   /help  ·  f3 models  ·  @file attach  ·  esc stop\n", style=DIM)
        self.query_one("#log").mount(Static(logo, classes="welcome"))

    def sys_note(self, md: str) -> None:
        log = self.query_one("#log", VerticalScroll)
        log.mount(Markdown(md, classes="msg sys"))
        log.scroll_end(animate=False)

    def refresh_side(self) -> None:
        a, sv = self.agent, self.server
        mode_c = {"plan": SOFT, "build": ACCENT, "auto": BRIGHT, "all": BRIGHT}.get(a.mode, ACCENT)
        ses = Text(spaced("session") + "\n\n", style=MUTED)
        ses.append_text(kv("Folder", Text(str(a.ws.cwd).replace(str(Path.home()), "~")[-28:], style=TEXT), lw=8) + "\n")
        ses.append_text(kv("Model", Text(sv.model.name if sv.model else "—", style=TEXT), lw=8) + "\n")
        ses.append_text(kv("Mode", Text(a.mode, style=mode_c), lw=8) + "\n")
        ses.append_text(kv("Think", Text("on" if a.think else "off"), lw=8) + "\n")
        used = a.last_prompt_tokens / max(sv.ctx or self.s.ctx, 1)
        ses.append_text(kv("Context", bar(used, 12, gradient=(FAINT, ACCENT)) + Text(f" {used * 100:.0f}%"), lw=8))
        self.query_one("#side-session", Static).update(ses)
        td = Text(spaced("tasks") + "\n\n", style=MUTED)
        if not a.ws.todos:
            td.append("no tasks yet", style=DIM)
        for t in a.ws.todos:
            st = t.get("status")
            icon, c = {"completed": ("✓", DIM), "in_progress": ("◌", ACCENT)}.get(st, ("○", MUTED))
            td.append(f"{icon} ", style=c)
            td.append(t.get("content", "")[:60] + "\n", style=f"{DIM} strike" if st == "completed" else TEXT)
        self.query_one("#side-todos", Static).update(td)
        mc = Text(spaced("mcp") + "\n\n", style=MUTED)
        if not self.mcp.servers:
            mc.append("none configured\n", style=DIM)
            mc.append("~/.config/coral/mcp.json", style=DIM)
        for s in self.mcp.servers.values():
            c = {"ready": ACCENT, "error": BRIGHT, "starting": SOFT}.get(s.status, MUTED)
            mc.append("● ", style=c)
            mc.append(f"{s.name}", style=TEXT)
            mc.append(f"  {len(s.tools)} tools\n" if s.status == "ready" else f"  {s.status}\n", style=MUTED)
        if a._frozen:                  # once a conversation has begun
            mc.append(f"\n{len(a.tools())} tools available", style=DIM)
        self.query_one("#side-mcp", Static).update(mc)
        st = Text()
        st.append(f"◌ {a.mode}", style=mode_c)
        st.append(f"   {str(a.ws.cwd).replace(str(Path.home()), '~')[-60:]}", style=DIM)
        if self.busy:
            st.append("    ◌ thinking…  esc to stop", style=ACCENT)
        elif self.last_stats:
            st.append(f"    {self.last_stats.get('predicted_per_second', 0):.1f} tok/s  ·  prefill {self.last_stats.get('prompt_per_second', 0):.0f} tok/s", style=DIM)
        self.query_one("#status-line", Static).update(st)

    def on_key(self, event) -> None:
        if isinstance(self.focused, Input) and self.focused.id == "prompt" and event.key in ("up", "down") and self.history:
            self.hist_i = max(0, min(len(self.history), self.hist_i + (-1 if event.key == "up" else 1)))
            self.focused.value = self.history[self.hist_i] if self.hist_i < len(self.history) else ""
            self.focused.cursor_position = len(self.focused.value)
            event.stop()

    @on(Input.Submitted, "#prompt")
    async def _submit(self, e: Input.Submitted) -> None:
        text = e.value.strip()
        if not text:
            return
        e.input.value = ""
        self.history.append(text)
        self.hist_i = len(self.history)
        if text.startswith("/"):
            await self.slash(text)
            return
        await self.say(text)

    async def say(self, text: str) -> None:
        if self.busy:
            self.agent.steer(text)
            self.sys_note(f"*It reads this at its next step:* {text}")
            return
        if self.server.state != "ready" and not self.remote:
            self.sys_note("No model is running. Open **Models** (F3), download one and press **Load** — or `/model qwen4-35b-a3b`.")
            return
        log = self.query_one("#log", VerticalScroll)
        await log.mount(Static(Text(text, style=TEXT), classes="msg user"))
        log.scroll_end(animate=False)
        self.run_worker(self.turn(text), group="turn", exclusive=True)

    async def ask_permission(self, tool: str, args: dict, preview: str, why: str = "", rule: str = "") -> str:
        fut: asyncio.Future = asyncio.get_running_loop().create_future()
        self.push_screen(Permission(tool, args, preview, why, rule), callback=lambda v: fut.set_result(v or "no"))
        return await fut

    async def turn(self, text: str) -> None:
        self.busy = True
        self.refresh_side()
        log = self.query_one("#log", VerticalScroll)
        md = stream = think = None
        think_buf = ""
        tools: dict[str, ToolBlock] = {}
        t0 = time.time()
        try:
            async for ev in self.agent.run(text, self.ask_permission):
                if ev.kind == "think":
                    if think is None:
                        think_body = Static("", classes="think-body")
                        think = Collapsible(think_body, title="∴ thinking", collapsed=True, classes="think")
                        await log.mount(think)
                        think_buf = ""
                    think_buf += ev.text
                    if len(think_buf) % 40 < len(ev.text) + 1:
                        think_body.update(Text(think_buf[-6000:], style=DIM))
                        think.title = f"∴ thinking · {len(think_buf.split())} words"
                elif ev.kind == "text":
                    if think is not None:
                        think_body.update(Text(think_buf[-6000:], style=DIM))
                        think.title = f"∴ thought for {time.time() - t0:.0f}s"
                        think = None
                    if md is None:
                        md = Markdown("", classes="msg bot")
                        await log.mount(md)
                        stream = Markdown.get_stream(md)
                    await stream.write(ev.text)
                elif ev.kind == "tool_call":
                    if stream:
                        await stream.stop()
                    md = stream = None
                    if think is not None:
                        think.title = f"∴ thought for {time.time() - t0:.0f}s"
                        think = None
                    tb = ToolBlock(ev.text, ev.data["args"])
                    tools[ev.data["id"]] = tb
                    await log.mount(tb)
                    self._last_tool = tb
                elif ev.kind == "tool_result":
                    tb = getattr(self, "_last_tool", None)
                    if tb:
                        tb.finish(ev.data.get("args", {}), ev.data["result"], ev.data.get("denied", False))
                    if ev.text == "todo":
                        self.refresh_side()
                    t0 = time.time()
                elif ev.kind == "stats":
                    self.last_stats = ev.data
                    tps = ev.data.get("predicted_per_second", 0)
                    self.session_tokens += ev.data.get("predicted_n", 0)
                    if tps and ev.data.get("predicted_n", 0) > 16 and self.server.model:
                        self.h["tps"].append(tps)
                        k = f"{self.server.model.key}:{self.server.quant}"
                        self.measured[k] = round(tps if k not in self.measured else self.measured[k] * 0.7 + tps * 0.3, 1)
                        MEASURED.write_text(json.dumps(self.measured, indent=1))
                elif ev.kind == "error":
                    self.sys_note(f"✕ {ev.text}")
                elif ev.kind == "info":
                    self.sys_note(f"*{ev.text}*")
                elif ev.kind == "verify" and ev.data["state"] != "running":
                    mark = {"done": "✓", "error": "✗"}.get(ev.data["state"], "·")
                    self.sys_note(f"{mark} checked with `{ev.text}`" + (f"\n```\n{ev.data['result'][-1500:]}\n```" if ev.data["state"] == "error" else ""))
                log.scroll_end(animate=False)
        finally:
            if stream:
                await stream.stop()
            self.agent.settle()
            self.busy = False
            self.refresh_side()
            log.scroll_end(animate=False)

    def action_stop(self) -> None:
        if self.drop_open:
            self.action_downloads()
            return
        if self.busy:
            self.agent.stop()
            self.workers.cancel_group(self, "turn")      # what's running ends with it
            self.notify("Stopped.")

    def action_clear_chat(self) -> None:
        self.agent.clear()
        self.query_one("#log").remove_children()
        self.welcome()

    def action_tab(self, tab: str) -> None:
        self.set_focus(None)   # a focused widget on the old pane would pull the tab back
        self.query_one(TabbedContent).active = tab
        if tab == "chat":
            self.query_one("#prompt").focus()
        elif tab == "models":
            self.query_one("#table").focus()
        else:
            self.render_dash()

    @on(TabbedContent.TabActivated)
    def _tab(self, e) -> None:
        if e.pane.id == "chat":
            self.query_one("#prompt").focus()
        elif e.pane.id == "dash":
            self.render_dash()

    async def slash(self, text: str) -> None:
        cmd, _, arg = text.partition(" ")
        arg = arg.strip()
        a = self.agent
        if cmd == "/help":
            self.sys_note(HELP)
        elif cmd == "/clear":
            self.action_clear_chat()
        elif cmd == "/cd":
            p = a.ws.path(arg or "~")
            if p.is_dir():
                self.agent = Agent(p, self.mcp, self.s, work=p != HOME)      # another folder, another conversation
                self.agent.route, self.agent.emit, self.agent.mode, self.agent.think = self.route, self.live, a.mode, a.think
                self.agent.api_base, self.agent.api_headers, self.agent.local, self.agent.model_name = a.api_base, a.api_headers, a.local, a.model_name
                self.agent.ctx, self.agent.quant, self.agent.tool_style = a.ctx, a.quant, a.tool_style
                self.sys_note(f"Working folder → `{p}`")
                self.run_worker(self.start_mcp())
            else:
                self.sys_note(f"Not a directory: `{p}`")
        elif cmd == "/mode":
            if permissions.OLD_MODES.get(arg, arg) in permissions.MODES:
                if arg in ("ask", "edits"):
                    a.ask_edits = arg == "ask"
                arg = permissions.mode(arg)
                a.mode = self.s.permission_mode = arg
                self.s.save()
                self.sys_note({"plan": "**plan** — it looks and plans, and changes nothing.",
                               "build": "**build** — edits and commands ask first; `/mode edits` lets edits in the folder through.",
                               "auto": "**auto** — nothing in the folder's sandbox asks; leaving it does. `/undo` takes a turn back.",
                               "all": "**all** — nothing asks, not even the screen, pointer and keyboard or image workflows."}[arg])
            else:
                self.sys_note("Usage: `/mode plan|build|auto|all`")
        elif cmd == "/think":
            a.think = arg != "off"
            self.sys_note(f"Reasoning **{'on' if a.think else 'off'}**.")
        elif cmd == "/providers":
            rows = []
            for p in providers.all_providers(self.s):
                if p.local:
                    rows.append(f"- `local` — llama.cpp on this machine ({self.server.state})")
                else:
                    names = await p.list_models()
                    rows.append(f"- `{p.name}` — {p.base_url}" + ("" if p.key or "127.0.0.1" in p.base_url else " · **no key**")
                                + (f"\n  {', '.join(names[:12])}{' …' if len(names) > 12 else ''}" if names else " · no models listed"))
            self.sys_note("### Providers\n" + "\n".join(rows) + "\n\nAdd more under `providers` in `~/.config/coral/config.json`.")
        elif cmd == "/model" and "/" in (arg.split() or [""])[0]:
            p, name = providers.resolve(self.s, arg.split()[0])
            if p.local:
                self.sys_note(f"No provider called `{arg.split()[0].split('/')[0]}`. `/providers` lists them.")
                return
            self.agent.use(p, name)
            self.remote = f"{p.name}/{name}"
            self.sys_note(f"Chatting with **{name}** through **{p.name}**. `/model <key>` goes back to a local model.")
            self.update_topbar()
        elif cmd == "/model":
            parts = arg.split()
            m = BY_KEY.get(parts[0]) if parts else None
            if not m:
                inst = [f"`{m.key}` ({', '.join(installed_quants(m))})" for m in CATALOG if installed_quants(m)]
                self.sys_note("Usage: `/model <key> [quant]`\n\nInstalled: " + (", ".join(inst) or "none — use the Models tab (F3)."))
                return
            inst = installed_quants(m)
            q = parts[1] if len(parts) > 1 else (self.sel.get(m.key) if self.sel.get(m.key) in inst else (inst or [None])[0])
            if not q or q not in inst:
                self.sys_note(f"**{m.name}** isn't downloaded yet. F3 → select it → **Download** (recommended `{self.sel.get(m.key)}`).")
                return
            self.run_worker(self.load_model(m, q), group="load", exclusive=True)
        elif cmd == "/unload":
            await self.server.stop()
            self.server.model = None
            self.sys_note("Engine stopped; VRAM freed.")
            self.fill_table()
        elif cmd == "/ctx":
            try:
                self.s.ctx = max(2048, int(arg.lower().replace("k", "000")))
                self.s.save()
                self._replan()
                self.sys_note(f"Context for next load: **{self.s.ctx:,}** tokens.")
            except ValueError:
                self.sys_note("Usage: `/ctx 65536`")
        elif cmd == "/compact":
            self.sys_note("*Compacting…*")
            summary = await a.compact(force=True)
            self.sys_note(f"**Compacted.**\n\n{summary[:1500]}")
        elif cmd == "/mcp":
            rows = [f"- **{s.name}** · {s.status} · {len(s.tools)} tools {s.error}" for s in self.mcp.servers.values()]
            self.sys_note("### MCP servers\n" + ("\n".join(rows) or "None. Add servers to `~/.config/coral/mcp.json`:\n```json\n{\"mcpServers\": {\"fs\": {\"command\": \"npx\", \"args\": [\"-y\", \"@modelcontextprotocol/server-filesystem\", \"~\"]}}}\n```"))
        elif cmd == "/tools":
            self.sys_note("### Tools\n" + "\n".join(f"- `{t['function']['name']}` — {t['function']['description'][:90]}" for t in a.tools()))
        elif cmd == "/save":
            f = SESSIONS_DIR / f"{time.strftime('%Y%m%d-%H%M%S')}.json"
            f.write_text(json.dumps({"model": a.model_name, "cwd": str(a.ws.cwd), "messages": a.messages}, indent=1))
            self.sys_note(f"Saved → `{f}`")
        elif cmd in ("/quit", "/exit"):
            self.exit()
        elif cmd in ("/undo", "/redo"):
            if self.busy:
                self.notify("Still working — Esc to stop first.", severity="warning")
                return
            r = await asyncio.to_thread(a.checkpoints.undo if cmd == "/undo" else a.checkpoints.redo)
            if r["files"]:
                a.messages += [{"role": "user", "content": f"[The user put back files as they were: {', '.join(r['files'][:20])}. Read them again before changing them.]"},
                               {"role": "assistant", "content": "I'll read them again first."}]
            self.sys_note(("Taken back" if cmd == "/undo" else "Put back") + f": {', '.join(f'`{x}`' for x in r['files'][:20])}" if r["files"] else "There's nothing to " + cmd[1:] + ".")
        elif cmd == "/changes":
            rows = await asyncio.to_thread(a.checkpoints.changes)
            self.sys_note("### Changes\n" + ("\n".join(f"- `{c['path']}` {c['status']} +{c['added']} −{c['removed']}" for c in rows) or "None."))
        elif cmd in ("/skills", "/agents"):
            have = (extras.skills if cmd == "/skills" else extras.agents)(a.ws.cwd)
            self.sys_note(f"### {cmd[1:].capitalize()}\n" + "\n".join(f"- **{i.name}** ({i.source}) — {i.description}" for i in have.values()))
        elif cmd == "/memory":
            self.sys_note("### Memory\n" + ("\n".join(f"- {f}" for f in memory.facts() + memory.facts(a.ws.cwd)) or "Nothing yet. `/remember <fact>`"))
        elif cmd == "/remember":
            self.sys_note("Remembered, from the next conversation on." if arg and memory.add(arg, a.ws.cwd if a.work else None) else "Usage: `/remember <fact>` (or it was already there)")
        elif cmd == "/trust":
            extras.trust(a.ws.cwd)
            t = extras.trust_state(a.ws.cwd)
            self.sys_note("Trusted: " + ", ".join(t["files"]) if t["files"] else "This folder has nothing of its own that runs.")
            self.run_worker(self.start_mcp())
            a.thaw()
        elif cmd[1:] in extras.commands(a.ws.cwd if a.work else None):
            await self.say(text)
            return
        else:
            self.sys_note(f"Unknown command `{cmd}` — try `/help`.")
        self.refresh_side()

    async def on_unmount(self) -> None:
        self.server.stop_sync()
        await self.mcp.stop_all()


def run() -> None:
    Coral().run()
