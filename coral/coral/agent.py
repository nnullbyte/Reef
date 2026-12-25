"""The agent: a loop of asking a model (llama-server or any OpenAI-compatible provider) and
running the tools it calls, made to hold up with small local models.

    what a turn does        run(): the message in, steps until the model has nothing more to call
    what keeps it going     bad calls repaired or sent back (toolcall.py), the context kept under its
                            size (context.py), requests that fail tried again
    what stops it           no more calls; Settings.max_tool_rounds steps; the same call giving the
                            same answer (Loops) or the same words over and over (repeating());
                            stop() at any moment. Text sent meanwhile (steer()) goes in at the next step
    what guards it          permissions.py, sandbox.py, checkpoints.py, hooks.py
    what checks it          verify.py: the folder's tests or build after changes, failures sent back

The system prompt and the tools are fixed at a conversation's first message (freeze()) and
messages are only ever added at the end, so the server keeps what it has read; only compaction
starts the prompt over.
"""
from __future__ import annotations

import asyncio
import base64
import collections
import hashlib
import json
import mimetypes
import re
import time
from dataclasses import dataclass, field
from pathlib import Path
from typing import AsyncIterator, Awaitable, Callable

import httpx

from . import computer as computer_use
from . import context, extras, hooks, imgtools, memory, permissions, prompt, toolcall, verify, web
from .checkpoints import Checkpoints
from .config import DATA_DIR, HOME, Settings
from .mcp import MCPManager
from .runlog import RunLog
from .tools import EXTRA, SCHEMAS, WEB, Workspace, _fn

REPEAT_WARN, REPEAT_STOP = 3, 5      # the same call with the same answer, this many times
ERRORS_WARN = 5                      # failures in a row
IMAGES = {".png", ".jpg", ".jpeg", ".webp", ".gif"}
OVERFLOW = re.compile(r"context (size|length|window)|exceed(s|ed)? .{0,40}context|too many tokens|maximum context|n_ctx", re.I)
BLIND = re.compile(r"image.{0,60}(not support|unsupported|mmproj)|(not support|unsupported).{0,60}(image|vision)|mmproj", re.I)


@dataclass
class Event:
    kind: str            # text | think | tool_call | tool_result | output | sub | stats | context | verify | info | error | done
    text: str = ""
    data: dict = field(default_factory=dict)


# (tool, arguments, preview, why it's asked, the rule "always" stands for) → "yes" | "always" | "save" | "no" | "no: what instead"
Permission = Callable[..., Awaitable[str]]


class Loops:
    """Notices a turn going in circles."""

    def __init__(self):
        self.seen: collections.Counter = collections.Counter()
        self.errors = 0

    def after(self, name: str, args: dict, result: str, moved: bool) -> int:
        """0: fine, 1: say so to the model, 2: stop. `moved`: it changed something."""
        key = (name, json.dumps(args, sort_keys=True), hashlib.md5(result.encode()).hexdigest())
        if moved and not self.seen[key]:
            self.seen.clear()              # after a new change, looking again is right
        self.seen[key] += 1
        self.errors = self.errors + 1 if result.startswith("ERROR") else 0
        n = self.seen[key]
        return 2 if n >= REPEAT_STOP or self.errors >= ERRORS_WARN * 2 else 1 if n >= REPEAT_WARN or self.errors == ERRORS_WARN else 0


def repeating(text: str, times: int = 6, least: int = 160) -> int:
    """How long the piece a text ends in the repetition of is (0: it doesn't)."""
    tail = text[-2400:]
    for p in range(1, len(tail) // times + 1):
        n = max(times, -(-least // p))
        if p * n > len(tail):
            continue
        piece = tail[-p:]
        if tail.endswith(piece * n) and (len(set(piece)) > 2 or p * n >= 600):
            return p
    return 0


class Agent:
    def __init__(self, cwd: Path, mcp: MCPManager, s: Settings | None = None, key: str = "", work: bool = True):
        self.s = s or Settings.load()
        self.ws = Workspace(cwd)
        self.mcp = mcp
        self.key = key or hashlib.md5(f"{cwd}{time.time()}".encode()).hexdigest()[:12]
        self.work = work                   # in a folder the person chose (else a chat, from home)
        self.messages: list[dict] = []
        self.mode = permissions.mode(self.s.permission_mode)
        self.ask_edits: bool | None = None  # this conversation's, instead of Settings.ask_edits
        self.plain = False                  # without skills, subagents, memory and hooks (Reef's widget maker)
        self.api_base = "http://127.0.0.1:8099/v1"   # the provider's …/v1
        self.api_headers: dict = {}
        self.local = True                  # llama-server: its own fields (timings, thinking switch) are sent
        self.model_name = "local"
        self.quant = ""
        self.tool_style = "native"         # native | prompt (template.py)
        self.temperature = self.s.temperature
        self.max_rounds = self.s.max_tool_rounds
        self.budget = context.Budget(self.s.ctx)
        self.total_generated = 0
        self.think = True
        self.instructions = ""             # the person's own, from Settings
        self.computer: computer_use.Computer | None = None   # computer use, when the session allows it
        self.images: imgtools.ImageTools | None = None        # making pictures (ComfyUI), when allowed
        self.route: Callable[[str], tuple] | None = None      # a model's name → (base, headers, local, name)
        self.emit: Callable[[Event], Awaitable] | None = None  # events while a tool runs (its output, a subagent)
        self.role: extras.Item | None = None                  # a subagent's
        self.tool_names: list[str] | None = None              # a subagent's, instead of all of them
        self.inbox: list[str] = []         # said while it works
        self.rules = permissions.Rules()   # allowed for this conversation
        self.checkpoints = Checkpoints(cwd, self.key)
        self.log = RunLog(self.key, self.s.logs)
        self.last: dict = {}               # the last request's numbers
        self._stop = False
        self._frozen: tuple[str, list[dict]] | None = None
        self._skills: dict = {}
        self._given: set[str] = set()      # rules and skills already in the conversation
        self._told_mode = ""
        self._no_verify = False
        self._hooks: dict | None = None
        self._standing = permissions.Rules()
        self.configure()

    # ── settings ───────────────────────────────────────────────────────
    def configure(self) -> None:
        """Take the settings as they are now (the prompt keeps what it was started with)."""
        s, w = self.s, self.ws
        w.sandbox, w.network, w.writable, w.limit = s.sandbox, s.sandbox_network, s.sandbox_write, s.tool_output
        w.searxng = s.web_searxng
        w.outputs = DATA_DIR / "outputs" / self.key
        self.max_rounds = s.max_tool_rounds if not self.role else self.max_rounds

    @property
    def ctx(self) -> int:
        return self.budget.ctx

    @ctx.setter
    def ctx(self, n: int) -> None:
        self.budget.ctx = n

    @property
    def last_prompt_tokens(self) -> int:
        return self.budget.used

    def use(self, provider, model: str, ctx: int | None = None) -> None:
        """Talk to `model` on `provider` (providers.Provider) from the next turn on."""
        self.api_base, self.api_headers, self.local = provider.base_url, provider.headers(), provider.local
        self.model_name = model
        if ctx:
            self.ctx = ctx

    def thaw(self) -> None:
        """The prompt is put together again at the next request (its model or its tools changed)."""
        self._frozen = None

    def set_computer(self, c) -> None:
        if (c is None) != (self.computer is None):
            self.thaw()
        self.computer = c

    def set_images(self, i) -> None:
        if (i is None) != (self.images is None):
            self.thaw()
        self.images = i
        if i is not None:
            i.path = self.ws.path

    # ── the prompt ─────────────────────────────────────────────────────
    def tools(self) -> list[dict]:
        return self.freeze()[1]

    def system_prompt(self) -> str:
        return self.freeze()[0]

    def freeze(self) -> tuple[str, list[dict]]:
        if self._frozen:
            return self._frozen
        cwd, s = self.ws.cwd, self.s
        if self.system_text and not self.role:           # an eval's own prompt
            self._frozen = (self.system_text.replace("{cwd}", str(cwd)), list(SCHEMAS))
            return self._frozen
        if self.role:
            text = f"{self.role.body}\n\nYou work in {cwd}. What you say last is your report to the agent that asked: only that is kept, so put the findings in it, with path:line."
            self._frozen = (text, [t for t in SCHEMAS + (WEB if s.web else []) + list(EXTRA.values()) if t["function"]["name"] in (self.tool_names or ("read", "search"))])
            return self._frozen
        self._skills = {} if self.plain else extras.skills(cwd if self.work else None, s.skills_off)
        roles = extras.agents(cwd if self.work else None) if s.subagents and self.work and not self.plain else {}
        tools = SCHEMAS + (WEB if s.web else []) + [EXTRA[t] for t in EXTRA if t in s.extra_tools]
        S = {"type": "string"}
        if self._skills:
            tools = tools + [_fn("skill", "Load a skill's instructions before a task it fits.", {"name": S | {"enum": sorted(self._skills)}}, ["name"])]
        if roles:
            tools = tools + [_fn("agent", "Hand a self-contained task to another agent with a fresh context; you get its report. "
                                 + " ".join(f"{r.name}: {r.description}" for r in roles.values()),
                                 {"role": S | {"enum": sorted(roles)}, "task": S | {"description": "everything it needs to know"}}, ["role", "task"])]
        if s.memory and not self.plain:
            tools = tools + [_fn("remember", "Keep a fact or preference for later conversations, when the user asks or states a lasting one.",
                                 {"fact": S, "everywhere": {"type": "boolean", "description": "not only in this folder"}}, ["fact"])]
        tools = tools + (computer_use.SCHEMAS if self.computer else []) + (imgtools.SCHEMAS if self.images else [])
        room = int(self.ctx * self.budget.rate * 0.2)
        mcp = self.mcp.tool_schemas()
        if len(json.dumps(mcp)) > room:                 # many of them in a small context: shorter
            mcp = self.mcp.tool_schemas(brief=True)
        text = prompt.system(cwd, work=self.work, sandboxed=self.ws.sandboxed, network=self.ws.network, instructions=self.instructions,
                             extra=(computer_use.PROMPT if self.computer else "") + (imgtools.PROMPT if self.images else ""),
                             use_memory=s.memory and not self.plain, web=s.web, skills=self._skills, limit=max(1500, min(prompt.PROJECT_MAX, room)))
        self._frozen = (text, tools + mcp)
        self.log.write("start", model=self.model_name, quant=self.quant, ctx=self.ctx, mode=self.mode, folder=str(cwd), local=self.local,
                       tool_style=self.tool_style, prompt=hashlib.md5(text.encode()).hexdigest()[:8], prompt_chars=len(text),
                       tools=[t["function"]["name"] for t in self._frozen[1]])
        return self._frozen

    def clear(self) -> None:
        self.messages.clear()
        self.ws.todos = []
        self.budget.used = 0
        self._given.clear()
        self._told_mode = ""
        self.thaw()

    # ── from outside, while it works ───────────────────────────────────
    def stop(self) -> None:
        self._stop = True

    def steer(self, text: str) -> None:
        self.inbox.append(text)

    async def end(self) -> None:
        """The conversation closes."""
        if any(m["role"] == "user" for m in self.messages):
            await hooks.run(self.hooks, "session_end", self.ws.cwd, {"messages": len(self.messages)})

    async def _tell(self, ev: Event) -> None:
        if self.emit:
            await self.emit(ev)

    def settle(self) -> None:
        """Leave a turn that was cut short as a conversation any server takes: every call answered,
        and the last word the agent's."""
        self._answer_calls()
        if self.messages and self.messages[-1]["role"] != "assistant":
            self.messages.append({"role": "assistant", "content": self._partial.strip() or "(I was stopped here.)"})
        self._partial = ""
    _partial = ""                 # what it had said when it was stopped

    def _answer_calls(self) -> None:
        for i in range(len(self.messages) - 1, -1, -1):
            m = self.messages[i]
            if m["role"] == "user":
                return
            if m.get("tool_calls"):
                have = {x.get("tool_call_id") for x in self.messages[i + 1:]}
                self.messages[i + 1 + len(have):i + 1 + len(have)] = [
                    {"role": "tool", "tool_call_id": c["id"], "content": "Stopped by the user before it finished."}
                    for c in m["tool_calls"] if c["id"] not in have]
                return

    # ── the message ────────────────────────────────────────────────────
    def expand_mentions(self, text: str) -> tuple[str, list[str]]:
        """@path (or @"a path") → the file with the message, so the model needn't ask; pictures apart."""
        more, pics = [], []
        for m in re.finditer(r'(?<!\S)@(?:"([^"]+)"|(\S+))', text):
            p = self.ws.path(m[1] or m[2].rstrip(",.;:!?)"))
            d = permissions.decide("read", {"path": str(p)}, mode="all", cwd=self.ws.cwd, rules=self._rules(), sandboxed=False)
            if not p.is_file() or d.action == "deny":
                continue
            if p.suffix.lower() in IMAGES:
                if p.stat().st_size < 12 * 2**20:
                    pics.append(f"data:{mimetypes.guess_type(p.name)[0] or 'image/jpeg'};base64,{base64.b64encode(p.read_bytes()).decode()}")
                continue
            body = p.read_text(errors="replace")
            most = int(self.ctx * self.budget.rate * 0.25)
            if "\0" not in body[:4096]:
                more.append(f'\n\n<file path="{self.ws.short(p)}">\n{body if len(body) <= most else body[:most] + chr(10) + "… (cut: read it for the rest)"}\n</file>')
        return text + "".join(more), pics

    async def _incoming(self, text: str) -> dict:
        first = not any(m["role"] == "user" for m in self.messages)
        body, pics = self.expand_mentions(text)
        if not self.role:                  # a subagent's task is the model's words, not the person's
            self.ws.seen |= web.addresses(text)
        if self.work and not self.role and self.mode != self._told_mode:
            if self._told_mode or self.mode != "build":
                body = prompt.MODES[self.mode] + "\n\n" + body
            self._told_mode = self.mode
        if not self.role:
            if (sk := extras.match_skill(text, self._skills)) and sk.name not in self._given:
                self._given.add(sk.name)
                body += "\n\n" + extras.skill_text(sk)
            for event in (["session_start"] if first else []) + ["prompt"]:
                out = await hooks.run(self.hooks, event, self.ws.cwd, {"text": text})
                if out.text:
                    body += f"\n\n[From the user's {event} hook]\n{out.text}"
        if pics:
            return {"role": "user", "content": [{"type": "text", "text": body}, *({"type": "image_url", "image_url": {"url": p}} for p in pics)]}
        return {"role": "user", "content": body}

    @property
    def hooks(self) -> dict:
        if self._hooks is None:
            self._hooks = {} if self.plain else hooks.load(self.ws.cwd if self.work else HOME)
        return self._hooks

    # ── what may run ───────────────────────────────────────────────────
    def _rules(self) -> permissions.Rules:
        """The person's, the folder's, and what was allowed for this conversation."""
        r = permissions.Rules().add(self._standing)
        return r.add(self.rules)

    def _load_rules(self) -> None:
        self._standing = permissions.load()
        if self.work:
            self._standing.add(permissions.load(self.ws.cwd / ".coral/permissions.json"), allow=extras.trusted(self.ws.cwd))

    def decide(self, name: str, args: dict) -> permissions.Decision:
        at_computer = self.computer is not None and name in computer_use.NAMES
        at_images = self.images is not None and name in imgtools.NAMES
        if at_images and name not in imgtools.ASKS:
            if not args.get("image"):
                return permissions.Decision("allow")
            name, args, at_images = "read", {"path": str(args["image"])}, False      # it reads that file
        return permissions.decide(name, args, mode=self.mode, cwd=self.ws.cwd, rules=self._rules(), sandboxed=self.ws.sandboxed,
                                  ask_edits=self.s.ask_edits if self.ask_edits is None else self.ask_edits, readonly_mcp=self.mcp.readonly(name), computer=at_computer, asks=at_images, seen=self.ws.seen)

    def _preview(self, name: str, args: dict) -> str:
        if self.computer is not None and name in computer_use.NAMES:
            return self.computer.preview(name, args)
        if self.images is not None and name in imgtools.NAMES:
            return self.images.preview(name, args)
        return self.ws.preview(name, args)

    async def _may(self, name: str, args: dict, ask: Permission) -> str:
        """"" when it may run, else what the model is told."""
        d = self.decide(name, args)
        if d.action == "ask":
            tool = "outside" if name == "shell" and args.get("outside") else name
            rule = permissions.always_rule(tool, args, self.ws.cwd)
            ans = await ask(name, args, self._preview(name, args), d.why, rule)
            if ans in ("always", "save"):
                self.rules.allow.append(rule)
                if ans == "save":
                    await asyncio.to_thread(permissions.remember, rule)
            elif ans != "yes":
                more = ans[3:].strip() if ans.startswith("no:") else ""
                return "The user didn't allow this." + (f" They say: {more}" if more else " Try another way, or ask what they want instead.")
        elif d.action == "deny":
            return d.why
        out = await hooks.run(self.hooks, "before_tool", self.ws.cwd, {"mode": self.mode}, name, args)
        return f"The user's hook stopped this: {out.text}" if out.blocked else ""

    # ── running a tool ─────────────────────────────────────────────────
    async def _record(self, name: str, args: dict) -> None:
        """A checkpoint before the first change of a turn."""
        if not self.s.checkpoints or not self.work or not self.checkpoints.available:
            return
        try:
            if name == "edit":
                p = self.ws.path(args.get("path"))
                if self.ws.inside(p):
                    await asyncio.to_thread(self.checkpoints.touch, p)
            if not self._recorded:
                self._since = await asyncio.to_thread(self.checkpoints.take, self._asked)
                self._recorded = True
        except Exception as e:                # undo is a help, not a condition
            self.log.write("error", text=f"checkpoint: {e}")
    _recorded = False
    _asked = ""
    system_text = ""          # instead of Coral's system prompt (evals.py --system)

    async def _use(self, name: str, args: dict, ask: Permission) -> tuple[str, dict]:
        """(what the model gets, more for the client: images, diff, shot)."""
        data: dict = {}
        if self.images is not None and name in imgtools.NAMES:
            r = await self.images.run(name, args)
            return (r["text"], {"images": r["images"]}) if isinstance(r, dict) else (r, data)
        if self.computer is not None and name in computer_use.NAMES:
            r = await self.computer.run(name, args)
            return (r["text"], {"shot": r.get("images") or r["image"]}) if isinstance(r, dict) else (r, data)
        if name.startswith("mcp__"):
            r = await self.mcp.call(name, args)
            return context.clip(r, self.ws.limit, self.ws.outputs / f"mcp-{int(time.time() * 1000)}.txt"), data
        if name == "skill":
            sk = self._skills.get(args["name"])
            if not sk:
                return "ERROR: there's no such skill", data
            if sk.name in self._given:
                return "It's already in the conversation, above.", data
            self._given.add(sk.name)
            return extras.skill_text(sk), data
        if name == "remember":
            new = await asyncio.to_thread(memory.add, args["fact"], None if args.get("everywhere") or not self.work else self.ws.cwd)
            return "Remembered." if new else "That was already remembered.", data
        if name == "agent":
            return await self._delegate(args["role"], args["task"], ask), data
        looks = name == "shell" and not args.get("outside") and permissions.looks_only(str(args.get("command")))
        if name == "edit" or name == "shell" and not looks and self.mode != "plan":
            await self._record(name, args)
        if name == "edit":
            diff = self.ws.preview(name, args)
            result = await self.ws.run(name, args)
            if not result.startswith("ERROR"):
                rows = [x for x in diff.splitlines() if not x.startswith(("+++", "---"))]
                data = {"diff": diff, "added": sum(x.startswith("+") for x in rows), "removed": sum(x.startswith("-") for x in rows)}
        elif name == "shell":
            async def out(t: str) -> None:
                await self._tell(Event("output", t))
            self.ws.on_output = out
            try:
                result = await self.ws.run(name, args, readonly=self.mode == "plan")
            finally:
                self.ws.on_output = None
        else:
            result = await self.ws.run(name, args)
        if name in ("read", "edit") and self.work and not result.startswith("ERROR"):
            result += self._rules_for(self.ws.path(args.get("path")))
        return result, data

    def _rules_for(self, p: Path) -> str:
        """The rules for a file that aren't in the conversation yet."""
        out = ""
        for r in extras.rules(self.ws.cwd).values():
            globs = extras.as_list(r.head.get("paths") or r.head.get("globs"))
            if globs and r.name not in self._given and any(permissions.path_matches(g, p, self.ws.cwd) for g in globs):
                self._given.add(r.name)
                out += f"\n\n[Rule for {', '.join(globs)}: {r.name}]\n{r.body[:4000]}"
        return out

    async def _delegate(self, role: str, task: str, ask: Permission) -> str:
        """A subagent's report. It shares the folder, the permissions and undo; not the conversation."""
        it = extras.agents(self.ws.cwd).get(role)
        if not it:
            return "ERROR: there's no such role"
        a = Agent(self.ws.cwd, self.mcp, self.s, key=self.key, work=self.work)
        a.role = it
        a.tool_names = [toolcall.name(t, ["read", "search", "edit", "shell", "web_search", "fetch", "todo"]) or "" for t in extras.as_list(it.head.get("tools"))] or ["read", "search"]
        a.mode = "plan" if self.mode == "plan" or it.head.get("mode") == "plan" or "edit" not in a.tool_names else self.mode
        steps = it.head.get("steps")
        a.max_rounds = steps if isinstance(steps, int) and 0 < steps <= 100 else 15
        a.api_base, a.api_headers, a.local, a.model_name = self.api_base, self.api_headers, self.local, self.model_name
        a.tool_style, a.ctx, a.think, a.temperature, a.route = self.tool_style, self.ctx, self.think, self.temperature, self.route
        a.ask_edits, a.ws.seen = self.ask_edits, self.ws.seen
        a.rules, a._hooks, a.log, a.checkpoints, a._recorded, a._asked = self.rules, self.hooks, self.log, self.checkpoints, self._recorded, self._asked
        kind = {"explorer": "search", "reviewer": "review"}.get(role, "")
        a.switch(str(it.head.get("model") or "") or self.s.task_models.get(kind, ""))
        self.log.write("sub", role=role, task=task[:400])
        try:
            async for ev in a.run(task, ask):
                if ev.kind in ("tool_call", "tool_result", "error"):
                    await self._tell(Event("sub", role, {"kind": ev.kind, "tool": ev.text, "args": ev.data.get("args", {}),
                                                         "ok": not str(ev.data.get("result", "")).startswith("ERROR")}))
                if self._stop:
                    a.stop()
        finally:
            self._recorded, self._since = self._recorded or a._recorded, self._since or a._since
            self.ws.changed += [p for p in a.ws.changed if p not in self.ws.changed]
        said = next((m["content"] for m in reversed(a.messages) if m["role"] == "assistant" and m.get("content")), "")
        return context.clip(said, self.ws.limit) or "ERROR: it ended without a report"

    def switch(self, model: str) -> None:
        """Another model by name, when there's a way to find it."""
        if model and model != self.model_name and self.route:
            self.api_base, self.api_headers, self.local, self.model_name = self.route(model)
            if not self.local:
                self.tool_style = "native"

    # ── a turn ─────────────────────────────────────────────────────────
    async def run(self, user_text: str, ask: Permission) -> AsyncIterator[Event]:
        """One turn: a message, or a command (/review …) that stands for one."""
        m = re.match(r"/([\w.:-]+)(?:\s+(.*))?\Z", user_text.strip(), re.S) if not self.role else None
        cmd = extras.commands(self.ws.cwd if self.work else None).get(m[1]) if m else None
        if not cmd:
            async for ev in self._turn(user_text, ask):
                yield ev
            return
        text, was = extras.fill(cmd.body, (m[2] or "").strip()), self.mode
        want, role = str(cmd.head.get("mode") or ""), str(cmd.head.get("agent") or "")
        # A command may ask for less freedom than there is, never for more.
        if want in permissions.MODES and permissions.MODES.index(want) < permissions.MODES.index(self.mode):
            self.mode = want
        try:
            if role in extras.agents(self.ws.cwd if self.work else None):
                async for ev in self._as_role(role, user_text, text, ask):
                    yield ev
            else:
                async for ev in self._turn(text, ask):
                    yield ev
        finally:
            self.mode = was

    async def _as_role(self, role: str, said: str, task: str, ask: Permission) -> AsyncIterator[Event]:
        """A command a subagent does: its report is the answer."""
        self._stop, self._recorded, self._asked = False, False, said
        self.settle()
        self._load_rules()
        self._hooks = None
        self.freeze()
        self.log.write("turn", text=said, mode=self.mode)
        self.messages.append(await self._incoming(said))
        yield Event("tool_call", "agent", {"args": {"role": role, "task": said}, "id": "command"})
        report = await self._delegate(role, task, ask)
        yield Event("tool_result", "agent", {"args": {"role": role, "task": said}, "id": "command", "result": "" if not report.startswith("ERROR") else report})
        yield Event("text", report)
        self.messages.append({"role": "assistant", "content": report})
        yield self._context_event()
        self.log.write("end", why="done", steps=1, written=0)
        yield Event("done", data={"why": "stopped" if self._stop else "done", "steps": 1, "changed": []})

    async def _turn(self, user_text: str, ask: Permission) -> AsyncIterator[Event]:
        self._stop = False
        self.settle()
        for m in self.messages:                # thinking is only worth keeping within a turn
            m.pop("reasoning_content", None)
        self._load_rules()
        self._hooks = None if not self.role else self._hooks
        self.freeze()
        if not self.role:
            self._recorded = False
        self._asked = user_text
        self._passed, self._same, self._moved, self._since = None, False, False, None
        self.ws.changed.clear()
        sub = "sub_" if self.role else ""
        self.log.write(sub + "turn", text=user_text[:2000], mode=self.mode)
        self.messages.append(await self._incoming(user_text))
        loops, step, why, checks, stopped_once = Loops(), 0, "done", self.s.verify_rounds, False
        written = 0
        while True:
            if self._stop:
                why = "stopped"
                break
            if step >= self.max_rounds:
                why = "limit"
                yield Event("info", f"It used all {self.max_rounds} steps", {"why": "limit"})
                break
            step += 1
            while self.inbox:
                said = self.inbox.pop(0)
                self.ws.seen |= web.addresses(said)
                self.messages.append({"role": "user", "content": self.expand_mentions(said)[0]})
            async for ev in self._make_room():
                yield ev
            msg: dict = {"role": "assistant", "content": ""}
            calls: list[dict] = []
            async for ev in self._request(msg, calls):
                yield ev
            written += self.last.get("written", 0)
            if self.last.get("failed"):
                why = "error"
                if msg["content"]:
                    self.messages.append(msg)
                break
            if calls:
                msg["tool_calls"] = calls
                msg["content"] = msg["content"] or None
            self.messages.append(msg)
            self._partial = ""
            if self._stop:
                why = "stopped"
                break
            if self.last.get("looped"):
                yield Event("info", "It kept repeating itself", {"why": "loop"})
                self.log.write("loop", what="text")
                if loops.seen["text"]:
                    why = "loop"
                    break
                loops.seen["text"] += 1
                self.messages.append({"role": "user", "content": "[You were repeating the same words. Say it once, or take the next step.]"})
                continue
            if not calls:
                if self.inbox:
                    continue
                again = ""
                if self.s.verify_rounds and (checks > 0 or checks == 0 and not self._same) and not self.role:
                    async for ev in self._verify(ask):
                        if ev.kind == "again":
                            again = ev.text if checks else ""       # after the last round it's only told how it ended
                        else:
                            yield ev
                    checks -= 1
                if not again and not stopped_once and not self.role:
                    out = await hooks.run(self.hooks, "stop", self.ws.cwd, {"text": msg["content"] or ""})
                    if out.blocked:
                        stopped_once, again = True, f"[From the user's stop hook]\n{out.text}"
                if not again:
                    break
                self.messages.append({"role": "user", "content": again})
                continue
            level = 0
            shot = None
            for c in calls:
                name, raw = c["function"]["name"], c["function"]["arguments"]
                args, bad = self._arguments(name, raw)
                if bad and self._bad_calls >= 1:          # twice in a row: under the schema itself
                    if (fixed := await self._constrain(name, raw, bad)) is not None:
                        args, bad = fixed, ""
                        c["function"]["arguments"] = json.dumps(args)
                if bad:
                    self._bad_calls += 1
                    self.log.write("retry", tool=name, why=bad[:300])
                    c["function"]["arguments"] = c["function"]["arguments"] if toolcall.parse(raw)[1] == "" else "{}"
                    c["function"]["name"] = toolcall.name(name, self._names()) or name or "unknown"
                    self.messages.append({"role": "tool", "tool_call_id": c["id"], "content": bad})
                    yield Event("tool_call", c["function"]["name"], {"args": args or {}, "id": c["id"]})
                    yield Event("tool_result", c["function"]["name"], {"result": bad, "args": args or {}, "id": c["id"]})
                    level = max(level, loops.after(name, {"raw": str(raw)[:400]}, bad, False))
                    continue
                self._bad_calls = 0
                name = c["function"]["name"] = toolcall.name(name, self._names())
                yield Event("tool_call", name, {"args": args, "id": c["id"]})
                t0 = time.time()
                refused = await self._may(name, args, ask)
                data: dict = {}
                if refused:
                    result = refused
                else:
                    result, data = await self._use(name, args, ask)
                    ok = not result.startswith("ERROR")
                    more = await hooks.run(self.hooks, "after_tool", self.ws.cwd, {"result": result[:20000], "ok": ok}, name, args)
                    ran = str(args.get("command")) if name == "shell" else ""
                    if ran and re.search(r"\[exit 0(, no output)?\]$", result) and verify.counts(ran, await self._check(), self.ws.cwd):
                        self._checked = self._passed = True
                    elif name == "edit" and ok or name == "agent" or name.startswith("mcp__") or ran and not permissions.looks_only(ran):
                        self._checked, self._moved, self._same = False, True, False      # what was checked may have changed
                        self._passed = None if self._passed else self._passed
                    if name == "edit" and ok:
                        e = await hooks.run(self.hooks, "after_edit", self.ws.cwd, {"file": str(self.ws.path(args.get("path")))}, name, args)
                        more.text = "\n".join(x for x in (more.text, e.text) if x)
                    if more.text:
                        result += f"\n\n[From the user's hook]\n{more.text}"
                n = loops.after(name, args, result, moved=not refused and "diff" in data)
                level = max(level, n)
                if n == 1:
                    self.log.write("loop", what=name)
                    result += "\n\n[You already made this exact call and got this same answer. Use what you have, or try something else.]" \
                        if loops.errors < ERRORS_WARN else "\n\n[Several things in a row have failed. Stop and think about why before the next one.]"
                self.messages.append({"role": "tool", "tool_call_id": c["id"], "content": result})
                self.log.write("tool", name=name, args=json.dumps(args, ensure_ascii=False)[:400], ok=not refused and not result.startswith("ERROR"),
                               refused=bool(refused), s=round(time.time() - t0, 2), chars=len(result))
                shot = data.pop("shot", None) or shot
                yield Event("tool_result", name, {"result": result, "args": args, "id": c["id"], **({"denied": True} if refused else {}), **data})
                if self._stop:
                    break
            self._answer_calls()
            if shot:
                self._attach(shot)
            if level == 2:
                why = "loop"
                yield Event("info", "It kept making the same call, so it was stopped", {"why": "loop"})
                self.log.write("loop", what="stopped")
                break
        if why in ("limit", "loop") and not self._stop:
            async for ev in self._wrap_up(why):
                yield ev
        self.log.write(sub + "end", why=why, steps=step, written=written)
        yield Event("done", data={"why": why, "steps": step, "changed": [self.ws.short(p) for p in self.ws.changed], "checked": self._passed})

    _bad_calls = 0
    _checked = False                   # nothing changed since the folder's check passed
    _passed: bool | None = None        # how the check went this turn (None: it didn't run)
    _same = False                      # nothing changed since it failed
    _moved = False                     # something ran this turn that may have changed the folder
    _since: int | None = None          # the checkpoint from before this turn's first change
    _verify_command = ""

    async def _wrap_up(self, why: str) -> AsyncIterator[Event]:
        """The last word of a turn that was cut: what's done and what's left."""
        self.messages.append({"role": "user", "content": "[" + ("You've used all your steps" if why == "limit" else "You were going in circles, so you were stopped")
                              + ". Without any more tools, say in a few sentences what's done, what isn't, and what you would do next.]"})
        msg: dict = {"role": "assistant", "content": ""}
        async for ev in self._request(msg, [], tools=False):
            yield ev
        self.messages.append(msg if msg["content"] else {"role": "assistant", "content": "I stopped here."})

    def _names(self) -> list[str]:
        return [t["function"]["name"] for t in self.tools()]

    def _arguments(self, raw_name: str, raw) -> tuple[dict | None, str]:
        """(arguments, what the model has to put right)."""
        name = toolcall.name(raw_name, self._names())
        if not name:
            return None, f"ERROR: there's no tool called {raw_name or '(nothing)'}. The tools are: {', '.join(self._names())}."
        schema = next(t["function"]["parameters"] for t in self.tools() if t["function"]["name"] == name)
        args, how = toolcall.parse(raw)
        say = f"The arguments of {name} follow this JSON schema: {json.dumps(schema)}"
        if args is None:
            return None, f"ERROR: the arguments weren't valid JSON. {say}"
        if (how == "cut" or self.last.get("cut")) and name not in ("read", "search"):
            return None, "ERROR: the call was cut off before its end, so nothing was done. Make it again, in smaller pieces if it's long."
        # A file written whole, the way other agents' tools do it.
        if name == "edit" and "old" not in args and not any(toolcall.ARGS["edit"].get(k) == "old" for k in args) and any(toolcall.ARGS["edit"].get(k, k) == "new" for k in args):
            args = {**args, "old": ""}
        out, wrong = toolcall.check(name, args, schema)
        if how or name != raw_name or out != args:
            self.log.write("repair", tool=name, was=str(raw_name), how=how or "names")
        return out, f"ERROR: {'; '.join(wrong)}. {say}" if wrong else ""

    async def _constrain(self, raw_name: str, raw, bad: str) -> dict | None:
        """Ask again with the tool's schema as the shape of the answer: the server can't write
        anything else. The arguments, or None when that failed too."""
        name = toolcall.name(raw_name, self._names())
        if not name or "cut off" in bad:
            return None
        schema = next(t["function"]["parameters"] for t in self.tools() if t["function"]["name"] == name)
        ask = next((m["content"] for m in reversed(self.messages) if m["role"] == "user" and isinstance(m.get("content"), str)), "")
        text = await self._complete([{"role": "user", "content": f"The task: {ask[:2000]}\n\nThis call of the tool {name} was wrong: {str(raw)[:4000]}\n{bad[:1500]}\n"
                                      "Write its arguments again, right, as one JSON object."}],
                                    response_format={"type": "json_schema", "json_schema": {"name": name, "schema": schema}})
        args, how = toolcall.parse(text)
        if args is not None:
            args, wrong = toolcall.check(name, args, schema)
            args = None if wrong or how == "cut" else args
        self.log.write("repair", tool=name, how="schema", ok=args is not None)
        return args

    def _attach(self, image: str | list[str]) -> None:
        """A screenshot (or watch's few) goes to the model as the user's image (tool results are
        text); only the latest is kept, so the context doesn't fill with pictures."""
        for m in self.messages:
            if m.get("role") == "user" and isinstance(m.get("content"), list) and str(m["content"][0].get("text", "")).startswith("The screenshot"):
                m["content"] = "[an earlier screenshot, removed]"
        pics = image if isinstance(image, list) else [image]
        self.messages.append({"role": "user", "content": [
            {"type": "text", "text": "The screenshot:" if len(pics) == 1 else f"The screenshots ({len(pics)}), oldest first:"},
            *({"type": "image_url", "image_url": {"url": p}} for p in pics)]})

    # ── checking ───────────────────────────────────────────────────────
    async def _check(self) -> str:
        """The command that checks this folder, or ""."""
        own = extras.project_config(self.ws.cwd).get("verify")
        return own if isinstance(own, str) and own.strip() else await asyncio.to_thread(verify.detect, self.ws.cwd)

    async def _touched(self) -> bool:
        """Whether this turn changed the folder: by editing, or by what a command did (seen from the checkpoint)."""
        if self.ws.changed or not self._moved or self._since is None or self.checkpoints.partial:
            return bool(self.ws.changed)
        try:
            return bool(await asyncio.to_thread(self.checkpoints.changes, self._since))
        except Exception as e:
            self.log.write("error", text=f"checkpoint: {e}")
            return False

    async def _verify(self, ask: Permission) -> AsyncIterator[Event]:
        """Run the folder's check; an "again" event holds what to tell the model when it failed."""
        if self.s.verify == "off" or not self.work or self.mode == "plan" or self._no_verify or self._checked or not await self._touched():
            return
        own = extras.project_config(self.ws.cwd).get("verify")
        cmd = await self._check()
        self._verify_command = cmd
        if not cmd:
            return
        args = {"command": cmd}
        if not (own and self.ws.sandboxed):
            d = self.decide("shell", args)
            if d.action == "ask":
                rule = permissions.always_rule("shell", args, self.ws.cwd)
                ans = await ask("shell", args, "$ " + cmd, "To check the changes", rule)
                if ans in ("always", "save"):
                    self.rules.allow.append(rule)
                    if ans == "save":
                        permissions.remember(rule)
                elif ans != "yes":
                    d.action = "deny"
            if d.action == "deny":
                self._no_verify = True
                return
        yield Event("verify", cmd, {"state": "running"})

        async def out(t: str) -> None:
            await self._tell(Event("output", t))
        self.ws.on_output = out
        try:
            code, text = await self.ws.execute(cmd, 600, self.ws.sandboxed)
        finally:
            self.ws.on_output = None
        text = context.clip(text.strip(), self.ws.limit // 2)
        self.log.write("verify", command=cmd, ok=code == 0, code=code)
        if code in (126, 127) or code == 5 and "pytest" in cmd:      # it isn't there, or there are no tests
            self._no_verify = True
            yield Event("verify", cmd, {"state": "skipped", "result": text})
            return
        yield Event("verify", cmd, {"state": "done" if code == 0 else "error", "result": text, "code": code})
        self._passed = code == 0
        if code == 0:
            self._checked = True
        else:
            self._same = True
            yield Event("again", verify.failed(cmd, code, text))

    # ── room in the context ────────────────────────────────────────────
    def _chars(self) -> int:
        text, tools = self.freeze()
        return len(text) + len(json.dumps(tools)) + sum(context.size(m) for m in self.messages)

    async def _make_room(self) -> AsyncIterator[Event]:
        if self.budget.tokens(self._chars()) > self.ctx * self.s.compact_at:
            yield Event("info", "Summing up the earlier part to make room", {"why": "compact"})
            await self.compact()
            yield self._context_event()

    def _context_event(self) -> Event:
        used = self.budget.tokens(self._chars())
        return Event("context", data={"used": used, "ctx": self.ctx, "cached": self.last.get("cached", 0), "read": self.last.get("read", 0)})

    async def compact(self, force: bool = False) -> str:
        """Make room (`force`: even when there is some): old tool results shortened first, and if that isn't enough the older turns
        become one summary. The prompt starts over, so what it holds is brought up to date too."""
        before = self._chars()
        room = int(self.ctx * self.budget.rate * 0.35)
        if force:
            room = min(room, sum(context.size(m) for m in self.messages) // 3)
        context.shed(self.messages, 6)
        self.thaw()
        summary = ""
        if self._chars() > self.ctx * self.budget.rate * 0.5 or force:
            at = context.cut(self.messages, room)
            old, keep = self.messages[:at], self.messages[at:]
            if len(old) > 1:
                text = context.transcript(old, int(self.ctx * self.budget.rate * 0.6))
                summary = await self._complete([{"role": "user", "content":
                    "Sum up this work so that it can go on without it: what the user wants, what was decided and found out (with paths), which files "
                    "changed and how, what's left. Be specific and short.\n\n" + text}], task="summary", max_tokens=1200)
                summary = summary or context.digest(old)
                head = f"[A summary of the conversation so far]\n{summary}"
                if keep and keep[0]["role"] != "user":        # the cut is inside a turn: keep what was asked
                    asked = next((m["content"] for m in reversed(old) if m["role"] == "user" and isinstance(m.get("content"), str)), "")
                    self.messages = [{"role": "user", "content": f"{head}\n\n[What you're working on]\n{asked[:6000]}"}, *keep]
                else:
                    self.messages = [{"role": "user", "content": head}, {"role": "assistant", "content": "I'll go on from there."}, *keep]
                self._given.clear()
        # Still too much: a single huge result.
        most = int(self.ctx * self.budget.rate * 0.25)
        if self._chars() > self.ctx * self.budget.rate * self.s.compact_at:
            for m in self.messages:
                if isinstance(m.get("content"), str) and len(m["content"]) > most:
                    m["content"] = context.clip(m["content"], most)
        self.log.write("compact", before=before, after=self._chars(), summed=bool(summary))
        self.budget.used = self.budget.tokens(self._chars())
        return summary or "Shortened the older tool results."

    # ── the model ──────────────────────────────────────────────────────
    async def _complete(self, messages: list[dict], task: str = "", **more) -> str:
        """One short answer apart from the conversation ("" when it fails)."""
        base, headers, local, model = self.api_base, self.api_headers, self.local, self.model_name
        if (m := self.s.task_models.get(task, "")) and self.route:
            base, headers, local, model = self.route(m)
        body = {"model": model, "stream": False, "temperature": 0.2, "messages": messages, **more,
                **({"chat_template_kwargs": {"enable_thinking": False}} if local else {})}
        try:
            async with httpx.AsyncClient(timeout=httpx.Timeout(10, read=600)) as c:
                r = await c.post(f"{base}/chat/completions", json=body, headers=headers)
            text = r.json()["choices"][0]["message"]["content"] or ""
            return re.sub(r"(?s)<think>.*?</think>", "", text).strip()
        except (httpx.HTTPError, ValueError, KeyError, IndexError, TypeError):
            return ""

    def _body(self, tools: bool = True) -> dict:
        text, schemas = self.freeze()
        messages = [{"role": "system", "content": text}, *self.messages]
        if self.tool_style == "prompt" and schemas:
            messages = toolcall.prompted(messages, schemas)
        body = {"model": self.model_name, "messages": messages, "stream": True, "temperature": self.temperature,
                "stream_options": {"include_usage": True}}
        if self.tool_style != "prompt" and schemas:
            body["tools"] = schemas              # the same ones even when they may not be used: the prompt stays the same
            if not tools:
                body["tool_choice"] = "none"
        if self.local:
            body["cache_prompt"] = True
            body["max_tokens"] = max(512, self.ctx - self.budget.tokens(self._chars()) - 64)
            if not self.think:
                body["chat_template_kwargs"] = {"enable_thinking": False}
        return body

    async def _request(self, msg: dict, calls: list[dict], tools: bool = True) -> AsyncIterator[Event]:
        """One answer into `msg` and `calls`; self.last says how it went."""
        for attempt in range(4):
            self.last = {}
            self.budget.sent(self._chars())
            error = ""
            async for ev in self._stream(msg, calls, tools):
                if ev.kind == "failed":
                    error = ev.text
                else:
                    yield ev
            if not error:
                break
            self.log.write("error", text=error[:500])
            if self._stop:
                break
            if OVERFLOW.search(error) and attempt < 2 and not msg["content"]:
                yield Event("info", "Summing up the earlier part to make room", {"why": "compact"})
                self.budget.rate *= 0.85              # it counted more than we thought
                await self.compact()
                continue
            if BLIND.search(error) and self._no_pictures():
                yield Event("info", "This model can't see pictures", {"why": "blind"})
                continue
            if self.last.get("again") and attempt < 3 and not msg["content"] and not calls:
                await asyncio.sleep(1.5 * 2 ** attempt)
                continue
            self.last["failed"] = True
            yield Event("error", error)
            return
        if tools:
            msg["content"], found = toolcall.calls_in_text(msg["content"], self._names()) if not calls else (msg["content"], [])
            if found:
                self.log.write("repair", tool=found[0]["name"], how="text")
                for f in found:
                    calls.append({"id": f"text_{time.time_ns():x}_{len(calls)}", "type": "function", "function": f})
        if self.last.get("held") and not calls and tools:
            yield Event("text", self.last["held"])
        yield self._context_event()

    def _no_pictures(self) -> bool:
        had = False
        for m in self.messages:
            if isinstance(m.get("content"), list):
                m["content"] = " ".join(p.get("text", "") for p in m["content"] if p.get("type") == "text") + "\n[A picture was here, but this model can't see pictures.]"
                had = True
        return had

    async def _stream(self, msg: dict, calls: list[dict], tools: bool) -> AsyncIterator[Event]:
        slots: dict[int, dict] = {}
        shown = checked = 0
        thought, t0, first = "", time.time(), 0.0
        finish, usage, timings = "", {}, {}
        msg["content"] = ""
        try:
            async with httpx.AsyncClient(timeout=httpx.Timeout(10, read=900)) as c:
                async with c.stream("POST", f"{self.api_base}/chat/completions", json=self._body(tools), headers=self.api_headers) as r:
                    if r.status_code != 200:
                        err = (await r.aread()).decode(errors="replace")
                        try:
                            e = json.loads(err).get("error")
                            err = str(e.get("message") if isinstance(e, dict) else e or err)
                        except (ValueError, AttributeError):
                            pass
                        self.last["again"] = r.status_code in (408, 425, 429, 500, 502, 503, 504, 529) and not BLIND.search(err)
                        yield Event("failed", f"The model's server said {r.status_code}: {err[:600]}")
                        return
                    async for line in r.aiter_lines():
                        if self._stop:
                            break
                        if not line.startswith("data:") or line[5:].strip() in ("", "[DONE]"):
                            continue
                        try:
                            d = json.loads(line[5:])
                        except ValueError:
                            continue
                        if d.get("error"):
                            e = d["error"]
                            self.last["again"] = True
                            yield Event("failed", str(e.get("message") if isinstance(e, dict) else e)[:600])
                            return
                        timings = d.get("timings") or timings
                        usage = d.get("usage") or usage
                        for ch in d.get("choices") or []:
                            delta = ch.get("delta") or {}
                            finish = ch.get("finish_reason") or finish
                            if t := delta.get("reasoning_content") or delta.get("reasoning"):
                                first = first or time.time()
                                thought += t
                                yield Event("think", t)
                            if t := delta.get("content"):
                                first = first or time.time()
                                msg["content"] += t
                                self._partial = msg["content"]
                                # A call written as text isn't shown: hold back from where one may start.
                                at = self._shows_to(msg["content"]) if tools else len(msg["content"])
                                if at > shown:
                                    yield Event("text", msg["content"][shown:at])
                                    shown = at
                            for tc in delta.get("tool_calls") or []:
                                first = first or time.time()
                                i = tc.get("index", len(slots) - 1 if slots and not tc.get("id") else len(slots))
                                slot = slots.setdefault(i, {"id": "", "type": "function", "function": {"name": "", "arguments": ""}})
                                slot["id"] = slot["id"] or tc.get("id") or f"call_{time.time_ns():x}_{i}"
                                f = tc.get("function") or {}
                                slot["function"]["name"] += f.get("name") or ""
                                a = f.get("arguments")
                                slot["function"]["arguments"] += a if isinstance(a, str) else json.dumps(a) if a else ""
                        n = len(msg["content"]) + len(thought) + sum(len(x["function"]["arguments"]) for x in slots.values())
                        if n - checked > 200:
                            checked = n
                            if repeating(msg["content"]) or repeating(thought, 8, 300) or any(repeating(x["function"]["arguments"], 20, 1500) for x in slots.values()):
                                self.last["looped"] = True
                                break
        except httpx.HTTPError as e:
            self.last["again"] = not msg["content"] and not slots
            yield Event("failed", f"The model's server can't be reached ({type(e).__name__})." + (" Load a model first." if self.local else ""))
            return
        if self.last.get("looped"):
            p = repeating(msg["content"])
            if p:                                         # once is enough
                t = msg["content"]
                while t.endswith(t[-p:] * 2):
                    t = t[:-p]
                msg["content"] = t
            slots.clear()
        self.last["held"] = msg["content"][shown:]
        self.last["cut"] = finish == "length"
        if thought and self.local:
            msg["reasoning_content"] = thought
        if tools:
            calls.extend(slots[i] for i in sorted(slots) if slots[i]["function"]["name"])
        self._count(usage, timings, t0, first)
        if timings:
            yield Event("stats", data=timings)

    @staticmethod
    def _shows_to(text: str) -> int:
        m = re.search(r"<tool_call|<function=|\[TOOL_CALLS\]", text)
        if m:
            return m.start()
        if text.lstrip().startswith("{") or re.match(r"\s*```(?:json|tool_call)\s*\{", text):
            return 0 if len(text) < 4000 else len(text)      # a call, or an answer that is JSON: shown when it ends
        tail = re.search(r"[<\[`][\w=`]{0,12}$", text)
        return tail.start() if tail else len(text)

    def _count(self, usage: dict, t: dict, t0: float, first: float) -> None:
        cached = t.get("cache_n") or (usage.get("prompt_tokens_details") or {}).get("cached_tokens") or 0
        total = usage.get("prompt_tokens") or t.get("prompt_n", 0) + t.get("cache_n", 0)
        out = usage.get("completion_tokens") or t.get("predicted_n", 0)
        if total:
            self.budget.measured(total, out)
        self.total_generated += out
        now = time.time()
        self.last |= {"read": max(0, total - cached), "cached": cached, "written": out,
                      "tps": round(t.get("predicted_per_second") or (out / (now - first) if first and now > first else 0), 1)}
        self.log.write("request", read=self.last["read"], cached=cached, written=out, tps=self.last["tps"],
                       wait=round((first or now) - t0, 2), s=round(now - t0, 2), cut=self.last.get("cut", False))
