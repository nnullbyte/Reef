import asyncio
import json
import os
import shutil
import tarfile
import unittest
from unittest import mock

import httpx

from coral import api, extras, memory, permissions, plugins, runlog, schedule, template
from coral.config import CONFIG_DIR, HOME, Settings, clean_model_settings, set_agent_settings
from coral.daemon import Daemon
from coral.headless import once
from coral.mcp import MCPManager

from .fake import Case, Fake, call

MCP_SERVER = r'''
import json, sys
for line in sys.stdin:
    m = json.loads(line)
    if "id" not in m:
        continue
    r = {"initialize": {}, "tools/list": {"tools": [
        {"name": "look", "description": "Looks.", "inputSchema": {"type": "object", "properties": {"q": {"type": "string"}}}, "annotations": {"readOnlyHint": True}},
        {"name": "send", "inputSchema": {"type": "object", "properties": {}}}]},
        "tools/call": {"content": [{"type": "text", "text": "saw " + str(m.get("params", {}).get("arguments", {}).get("q"))}]}}[m["method"]]
    print(json.dumps({"jsonrpc": "2.0", "id": m["id"], "result": r}), flush=True)
'''


class Up(Case):
    """A daemon on a port of its own, with a scripted provider called fake."""

    async def start(self, *script):
        self.fake = await Fake(*script).__aenter__()
        self.addAsyncCleanup(self.fake.__aexit__)
        self.s.providers = [{"name": "fake", "base_url": self.fake.base}]
        self.d = Daemon(self.s)
        srv = await asyncio.start_server(self.d.handle, "127.0.0.1", 0)
        self.addCleanup(srv.close)
        self.d.port = srv.sockets[0].getsockname()[1]
        self.base = f"http://127.0.0.1:{self.d.port}"
        k, _, v = api.token().partition(": ")
        self.http = httpx.AsyncClient(base_url=self.base, headers={k: v}, timeout=20)
        self.addAsyncCleanup(self.http.aclose)

    async def post(self, path, body=None, want=200):
        r = await self.http.post(path, json=body or {})
        self.assertEqual(r.status_code, want, r.text)
        return r.json()

    async def session(self, **more):
        return (await self.post("/coral/agent", {"cwd": str(self.dir), "model": "fake/m", "mode": "auto", **more}))["id"]

    async def send(self, sid, text, on=None):
        out = []
        async with self.http.stream("POST", f"/coral/agent/{sid}/send", json={"text": text}) as r:
            async for line in r.aiter_lines():
                if line.startswith("data:"):
                    out.append(json.loads(line[5:]))
                    if on:
                        await on(out[-1])
        return out


class Sessions(Up):
    async def test_the_token(self):
        await self.start("Hi.")
        async with httpx.AsyncClient(base_url=self.base) as c:
            for path in ("/coral/agent", "/coral/run", "/coral/extras", "/coral/trust", "/coral/agent-settings", "/coral/jobs"):
                self.assertEqual((await c.post(path, json={})).status_code, 403, path)
            self.assertEqual((await c.get("/coral/runs")).status_code, 403)
            for path in ("/coral/status", "/coral/mcp", "/coral/agent-settings", "/v1/models"):
                self.assertEqual((await c.get(path)).status_code, 200, path)
        self.assertEqual(api.TOKEN_FILE.stat().st_mode & 0o777, 0o600)
        self.assertEqual((await self.http.post("/coral/agent", json={}, headers={"Origin": "http://evil"})).status_code, 403)

    @unittest.skipUnless(shutil.which("git"), "no git")
    async def test_a_turn_and_undo(self):
        self.put("a.txt", "one\n")
        await self.start([call("edit", {"path": "a.txt", "old": "one", "new": "two"})], "Done.")
        sid = await self.session(chat="c1", mode="build")

        async def yes(ev):
            if ev["kind"] == "ask":
                self.assertEqual(ev["data"]["rule"], "edit(**)")
                await self.post(f"/coral/agent/{sid}/answer", {"ask": ev["data"]["ask"], "answer": "yes"})
        ev = await self.send(sid, "go", yes)
        kinds = [e["kind"] for e in ev]
        self.assertEqual(kinds[-1], "done")
        self.assertEqual(next(e for e in ev if e["kind"] == "changes")["data"], {"files": 1, "added": 1, "removed": 1})
        c = (await self.http.get(f"/coral/agent/{sid}/changes")).json()
        self.assertEqual((c["files"][0]["path"], c["checkpoints"][0]["label"]), ("a.txt", "go"))
        self.assertIn("+two", (await self.post(f"/coral/agent/{sid}/diff", {"path": "a.txt"}))["diff"])
        self.assertEqual((await self.post(f"/coral/agent/{sid}/undo"))["undone"], ["a.txt"])
        self.assertEqual((self.dir / "a.txt").read_text(), "one\n")
        self.assertTrue((await self.post(f"/coral/agent/{sid}/redo"))["files"])
        await self.send(sid, "more")
        self.assertIn("put back files", json.dumps(self.fake.requests[-1]["messages"]))

    async def test_output_comes_as_it_runs_and_stop_stops(self):
        await self.start([call("shell", {"command": "echo here; sleep 30"})], "Fine.")
        sid = await self.session(mode="all")

        async def stop(ev):
            if ev["kind"] == "output":
                self.assertEqual(ev["text"], "here\n")
                await self.post(f"/coral/agent/{sid}/stop")
        await asyncio.wait_for(self.send(sid, "go", stop), 15)
        self.assertEqual((await self.send(sid, "hi"))[-1]["kind"], "done")

    async def test_said_meanwhile(self):
        await self.start([call("shell", {"command": "echo a; sleep 0.5"})], "Done.")
        sid = await self.session(mode="all")
        await self.post(f"/coral/agent/{sid}/steer", {"text": "x"}, want=409)

        async def more(ev):
            if ev["kind"] == "output":
                await self.post(f"/coral/agent/{sid}/steer", {"text": "and in Spanish"})
        await self.send(sid, "go", more)
        self.assertEqual(self.fake.requests[-1]["messages"][-1]["content"], "and in Spanish")

    async def test_names_of_before(self):
        await self.start("Hi.")
        for mode, now, asks in (("edits", "build", False), ("ask", "build", True), ("yolo", "auto", None)):
            sid = await self.session(mode=mode)
            a = self.d.sessions[sid].agent
            self.assertEqual((a.mode, a.ask_edits), (now, asks))

    async def test_no_model(self):
        await self.start("Hi.")
        sid = await self.session(model="")
        ev = await self.send(sid, "hi")
        self.assertIn("no model is loaded", ev[0]["text"])
        self.assertEqual(ev[-1]["kind"], "done")

    async def test_compact(self):
        await self.start("Hi.", "SUMMARY")
        sid = await self.session()
        await self.send(sid, "hello " * 3000)
        self.d.sessions[sid].agent.messages *= 4
        self.assertEqual((await self.post(f"/coral/agent/{sid}/compact"))["summary"], "SUMMARY")


class Around(Up):
    async def test_files(self):
        self.put("src/a.py", "x = 1\n")
        await self.start("")
        r = await self.post("/coral/files", {"cwd": str(self.dir)})
        self.assertEqual([(e["path"], e["dir"]) for e in r["entries"]], [("src", True)])
        self.assertEqual((await self.post("/coral/file", {"cwd": str(self.dir), "path": "src/a.py"}))["text"], "x = 1\n")
        await self.post("/coral/file", {"cwd": str(self.dir), "path": "../../etc/passwd"}, want=403)
        self.put("src/deep/a_test.py", "")
        self.assertEqual((await self.post("/coral/find", {"cwd": str(self.dir), "q": "a"}))["paths"], ["src/a.py", "src/deep/a_test.py"])

    async def test_a_command_of_the_persons(self):
        await self.start("")
        out = []
        async with self.http.stream("POST", "/coral/run", json={"cwd": str(self.dir), "command": "echo a; exit 2"}) as r:
            async for line in r.aiter_lines():
                if line:
                    out.append(json.loads(line[5:]))
        self.assertEqual(out, [{"kind": "output", "text": "a\n"}, {"kind": "exit", "code": 2}])

    async def test_extras_memory_and_rules(self):
        self.put(".coral/commands/hi.md", "Say hi.")
        self.put(".coral/hooks.json", '{"stop": [{"command": "true"}]}')
        await self.start("")
        at = {"cwd": str(self.dir)}
        e = await self.post("/coral/extras", at)
        self.assertIn("hi", [c["name"] for c in e["commands"]])
        self.assertEqual((e["hooks"], e["trust"]), ([], {"files": [".coral/hooks.json"], "trusted": False}))
        await self.post("/coral/trust", at)
        self.assertEqual(len((await self.post("/coral/extras", at))["hooks"]), 1)
        self.assertEqual((await self.post("/coral/memory", {"add": "uses pnpm", **at}))["here"], ["uses pnpm"])
        self.assertEqual((await self.post("/coral/memory", {"forget": "uses pnpm", **at}))["here"], [])
        await self.post("/coral/permissions", {"deny": ["shell(git push*)"], "what": 1})
        self.addCleanup(permissions.FILE.unlink)
        self.assertEqual(permissions.load().deny, ["shell(git push*)"])

    async def test_agent_settings(self):
        await self.start("")
        r = await self.post("/coral/agent-settings", {"max_tool_rounds": 12, "verify": "off", "extra_tools": ["todo", "x"], "web": False, "web_searxng": "nope", "mode": "chaos", "compact_at": 9})
        self.assertEqual((r["max_tool_rounds"], r["verify"], r["extra_tools"], r["web"], r["refused"]), (12, "off", ["todo"], False, ["web_searxng", "mode", "compact_at"]))
        self.assertEqual(Settings.load().max_tool_rounds, 12)
        (CONFIG_DIR / "config.json").unlink()

    async def test_providers_keep_their_key_to_themselves(self):
        await self.start("")
        await self.post("/coral/providers", {"action": "add", "name": "lab", "base_url": "http://x/v1", "key": "sk-1", "ctx": 9000})
        r = await self.post("/coral/providers", {"action": "add", "name": "lab", "base_url": "http://y/v1"})
        self.assertNotIn("sk-1", json.dumps(r))
        self.assertEqual(next(p for p in self.s.providers if p["name"] == "lab"), {"name": "lab", "base_url": "http://y/v1", "key": "sk-1"})
        await self.post("/coral/providers", {"action": "add", "name": "a/b", "base_url": "http://y/v1"}, want=400)
        self.assertEqual((CONFIG_DIR / "config.json").stat().st_mode & 0o777, 0o600)
        (CONFIG_DIR / "config.json").unlink()

    async def test_mcp(self):
        srv = self.put("srv.py", MCP_SERVER)
        self.put(".mcp.json", json.dumps({"mcpServers": {"my.eyes": {"command": "python3", "args": [str(srv)]}}}))
        m = MCPManager()
        await m.start_all(self.dir)
        self.assertEqual(m.tool_schemas(), [])                 # the folder isn't trusted
        extras.trust(self.dir)
        await m.start_all(self.dir)
        self.addAsyncCleanup(m.stop_all)
        self.assertEqual([t["function"]["name"] for t in m.tool_schemas()], ["mcp__my_eyes__look", "mcp__my_eyes__send"])
        self.assertEqual((m.readonly("mcp__my_eyes__look"), m.readonly("mcp__my_eyes__send")), (True, False))
        self.assertEqual(await m.call("mcp__my_eyes__look", {"q": "it"}), "saw it")

    async def test_the_template_check(self):
        good = "zq_system_13 zq_description_9 zq_lookup zq_place_41 zq_result_77"
        self.assertEqual(template.judge(good), [])
        self.assertEqual(template.judge("zq_system_13 zq_place_41"), ["the tools", "the tools' results"])


class Plugins(Case):
    def make(self):
        self.put("p/plugin.json", '{"name": "tidy", "description": "Tidies", "version": "1.2"}')
        self.put("p/commands/tidy.md", "Tidy up.")
        self.put("p/skills/sweep/SKILL.md", "---\nname: sweep\ndescription: d\n---\nSweep.")
        self.put("p/hooks/hooks.json", '{"hooks": {"PostToolUse": [{"matcher": "Edit|Write", "hooks": [{"type": "command", "command": "${CLAUDE_PLUGIN_ROOT}/x.sh"}]}]}}')
        self.put("p/.mcp.json", '{"mcpServers": {"s": {"command": "${CLAUDE_PLUGIN_ROOT}/s"}}}')
        return self.dir / "p"

    def tearDown(self):
        shutil.rmtree(plugins.DIR, ignore_errors=True)

    def test_a_life(self):
        src = self.make()
        self.assertEqual(plugins.look(str(src))["has"], {"skills": ["sweep"], "commands": ["tidy"], "hooks": ["after_tool: ${CLAUDE_PLUGIN_ROOT}/x.sh"], "mcp": ["s"]})
        self.assertEqual(plugins.installed(), [])
        with tarfile.open(self.dir / "p.tar.gz", "w:gz") as t:
            t.add(src, "tidy-1.2")
        p = plugins.add(str(self.dir / "p.tar.gz"))
        self.assertIn("tidy", extras.commands(None))
        self.assertEqual(plugins.servers(p)["s"]["command"], f"{p.path}/s")
        plugins.turn("tidy", False)
        self.assertNotIn("tidy", extras.commands(None))
        plugins.add(str(src))                                  # an update keeps it off
        self.assertFalse(plugins.get("tidy").on)
        plugins.remove("tidy")
        self.assertEqual(plugins.installed(), [])

    def test_not_one(self):
        with self.assertRaises(plugins.PluginError):
            plugins.add(str(self.dir))
        src = self.make()
        (src / "link").symlink_to("/etc")
        with self.assertRaises(plugins.PluginError):
            plugins.add(str(src))


class Small(Case):
    def test_front(self):
        h, b = extras.front('---\nname: "a b"\npaths: ["*.py", docs/**]\ntools:\n  - read\n  - search\non: true\ndescription: >\n  two\n  lines\n---\n\nBody\n---\nmore')
        self.assertEqual((h, b), ({"name": "a b", "paths": ["*.py", "docs/**"], "tools": ["read", "search"], "on": True, "description": "two lines"}, "Body\n---\nmore"))
        self.assertEqual(extras.front("no header"), ({}, "no header"))

    def test_when(self):
        for w, want in {"daily 3:00": "03:00", "weekdays at 9:30": "Mon..Fri 09:30", "mon,thursday 18:05": "Mon,Thu 18:05", "every 30min": "*:0/30", "every 2h": "0/2:00", "hourly": "hourly"}.items():
            self.assertEqual(schedule.calendar(w), want)
        with mock.patch.object(schedule.shutil, "which", return_value=None):
            for w in ("whenever", "daily 25:00", "every 2min", "someday 9:00"):
                with self.assertRaises(schedule.ScheduleError):
                    schedule.calendar(w)

    def test_a_scheduled_run(self):
        done = []
        with mock.patch.object(schedule, "_systemctl", lambda *a: done.append(a)):
            j = schedule.add('Say "50%"\nand $HOME', "daily 03:00", str(self.dir))
            unit = (schedule.UNITS / f"coral-job-{j['id']}.service").read_text()
            self.assertIn("Description=Coral: Say \"50 \"\n", unit)
            self.assertNotIn("and $HOME", unit)
            schedule.keep(j["id"], {"ok": True, "text": "hi"})
            self.assertEqual(schedule.results(j["id"])[0]["text"], "hi")
            schedule.remove(j["id"])
        self.assertEqual((schedule.jobs(), list(schedule.UNITS.iterdir())), ([], []))
        self.assertIn(("enable", "--now", f"coral-job-{j['id']}.timer"), done)

    def test_settings_are_checked(self):
        s = Settings()
        self.assertEqual(set_agent_settings(s, {"sandbox": "no", "task_models": {"search": " a ", "x": "b"}, "max_tool_rounds": True}), ["sandbox", "max_tool_rounds"])
        self.assertEqual(s.task_models, {"search": "a"})
        self.assertEqual(clean_model_settings({"tool_format": "prompt", "chat_template": " x ", "effort": "huge"}), {"tool_format": "prompt", "chat_template": "x"})


class Headless(Up):
    async def test_once(self):
        self.put("a.txt", "one\n")
        await self.start([call("edit", {"path": "a.txt", "old": "one", "new": "two"}), call("shell", {"command": "curl x", "outside": True})], "All done.")
        r = await once("go", self.dir, s=self.s, base=self.base, model="fake/m")
        self.assertEqual((r["ok"], r["text"], r["changed"], r["refused"]), (True, "All done.", ["a.txt"], ["outside(curl x)"]))
        log = runlog.summary(__import__("pathlib").Path(r["log"]))
        self.assertEqual((log["turns"], log["tools"], log["failed"], log["end"]), (1, 2, 1, "done"))

    async def test_a_model_that_isnt_there(self):
        await self.start("x")
        r = await once("go", self.dir, s=self.s, base=self.base, model="nothing")
        self.assertFalse(r["ok"])
        self.assertIn("nothing", r["errors"][0])


if __name__ == "__main__":
    unittest.main()
