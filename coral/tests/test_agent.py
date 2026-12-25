import asyncio
import base64
import json
import shutil
import unittest

from coral import extras, memory, sandbox, verify
from coral.agent import repeating

from .fake import Case, Fake, call

SANDBOX = sandbox.ok()[0]


class Loop(Case):
    async def test_a_turn(self):
        p = self.put("a.txt", "one\n")
        async with Fake([call("read", {"path": "a.txt"})], ["Now ", call("edit", {"path": "a.txt", "old": "one", "new": "two"})], "Changed it.") as f:
            a = self.agent(f)
            ev, said, why = await self.turn(a, "change it")
        self.assertEqual((said, why, p.read_text()), ("Now Changed it.", "done", "two\n"))
        self.assertEqual([m["role"] for m in a.messages], ["user", "assistant", "tool", "assistant", "tool", "assistant"])
        edit = [e for e in ev if e.kind == "tool_result"][1]
        self.assertEqual((edit.data["added"], edit.data["removed"]), (1, 1))
        self.assertEqual([t["function"]["name"] for t in f.requests[0]["tools"]][:4], ["read", "search", "edit", "shell"])

    async def test_the_prompt_only_grows(self):
        """What a server has read stays right: each request starts with all of the one before."""
        self.put("a.txt", "one\n")
        self.put("AGENTS.md", "Be nice.")
        async with Fake([call("read", {"path": "a.txt"})], [call("edit", {"path": "AGENTS.md", "old": "nice", "new": "kind"})], "Done.", "Hi.") as f:
            a = self.agent(f)
            await self.turn(a, "go")
            a.mode = "plan"
            await self.turn(a, "again")
        for was, now in zip(f.requests, f.requests[1:]):
            self.assertEqual(now["tools"], was["tools"])
            self.assertEqual(now["messages"][:len(was["messages"])], was["messages"])
        self.assertIn("Be nice.", f.requests[-1]["messages"][0]["content"])
        self.assertIn("Mode: plan", f.requests[-1]["messages"][-1]["content"])

    async def test_step_limit(self):
        n = iter(range(100))
        self.put("a.txt", "x\n" * 200)
        async with Fake(lambda b: "Out of steps." if b.get("tool_choice") == "none" else [call("read", {"path": "a.txt", "offset": next(n) + 1})]) as f:
            a = self.agent(f, max_tool_rounds=4)
            _, said, why = await self.turn(a, "go")
        self.assertEqual((why, said, len(f.requests)), ("limit", "Out of steps.", 5))
        self.assertEqual(f.requests[-1]["tools"], f.requests[0]["tools"])

    async def test_the_same_call_over_and_over(self):
        self.put("a.txt", "x")
        async with Fake(lambda b: "I was stuck." if b.get("tool_choice") == "none" else [call("read", {"path": "a.txt"})]) as f:
            a = self.agent(f)
            _, said, why = await self.turn(a, "go")
        self.assertEqual((why, said, len(f.requests)), ("loop", "I was stuck.", 6))
        self.assertIn("already made this exact call", self.results(a)[2])
        self.assertNotIn("already made", self.results(a)[1])

    async def test_the_same_words_over_and_over(self):
        async with Fake("I will now check the file. " * 200, "Fine.") as f:
            a = self.agent(f)
            _, _, why = await self.turn(a, "go")
        self.assertEqual(why, "done")
        self.assertLess(len(a.messages[1]["content"]), 200)

    def test_repeating(self):
        self.assertTrue(repeating("ok. " + "Let me look again. " * 12))
        for fine in ("- a\n- b\n- c\n" * 2, "|---|---|---|---|---|---|---|", "the quick brown fox " * 3, "=" * 100, ""):
            self.assertFalse(repeating(fine), fine)

    async def test_running_the_tests_again_after_a_change_isnt_a_loop(self):
        self.put("a.txt", "0")
        steps = []
        for i in range(7):
            steps += [[call("edit", {"path": "a.txt", "old": str(i), "new": str(i + 1)})], [call("shell", {"command": "echo failed"})]]
        async with Fake(*steps, "Done.") as f:
            _, _, why = await self.turn(self.agent(f), "go", "yes")
        self.assertEqual(why, "done")

    async def test_stopped_in_the_middle(self):
        async with Fake([call("shell", {"command": "sleep 30"}), call("read", {"path": "."})], "Hello again.") as f:
            a = self.agent(f)
            t = asyncio.create_task(self.turn(a, "go", "yes"))
            await asyncio.sleep(0.8)
            t.cancel()
            with self.assertRaises(asyncio.CancelledError):
                await t
            _, said, _ = await self.turn(a, "hi")
        self.assertEqual(said, "Hello again.")
        sent = f.requests[-1]["messages"]
        self.assertEqual([m["role"] for m in sent], ["system", "user", "assistant", "tool", "tool", "assistant", "user"])
        self.assertIn("Stopped by the user", sent[3]["content"])

    async def test_said_while_it_works(self):
        async with Fake([call("read", {"path": "."})], "Done.") as f:
            a = self.agent(f)
            a.inbox.append("in Spanish, please")
            await self.turn(a, "go")
        self.assertEqual(f.requests[0]["messages"][-1]["content"], "in Spanish, please")

    async def test_the_server_stumbles(self):
        async with Fake({"status": 503, "error": "loading"}, "Here.") as f:
            _, said, why = await self.turn(self.agent(f), "go")
        self.assertEqual((said, why), ("Here.", "done"))
        async with Fake({"status": 401, "error": "bad key"}) as f:
            ev, _, why = await self.turn(self.agent(f), "go")
        self.assertEqual((why, len(f.requests)), ("error", 1))
        self.assertIn("bad key", next(e.text for e in ev if e.kind == "error"))

    async def test_a_picture_for_a_model_that_cant_see(self):
        self.dir.joinpath("a b.png").write_bytes(base64.b64decode("iVBORw0KGgo="))
        async with Fake({"status": 500, "error": "image input is not supported - hint: you may need to provide the mmproj"}, "I can't see it.") as f:
            _, said, _ = await self.turn(self.agent(f), 'what is @"a b.png"')
        self.assertEqual(f.requests[0]["messages"][-1]["content"][1]["type"], "image_url")
        self.assertIsInstance(f.requests[1]["messages"][-1]["content"], str)
        self.assertEqual(said, "I can't see it.")


class Calls(Case):
    async def test_repaired(self):
        self.put("a.txt", "one\n")
        async with Fake([call("read_file", "{'file_path': 'a.txt',}")], "Done.") as f:
            a = self.agent(f)
            await self.turn(a, "go")
        self.assertEqual(self.results(a), ["    1\tone"])
        self.assertEqual(a.messages[1]["tool_calls"][0]["function"]["name"], "read")

    async def test_written_as_text(self):
        self.put("a.txt", "one\n")
        async with Fake('Looking.\n<tool_call>{"name": "read", "arguments": {"path": "a.txt"}}</tool_call>', "Done.") as f:
            a = self.agent(f)
            _, said, _ = await self.turn(a, "go")
        self.assertEqual(said, "Looking.\nDone.")
        self.assertEqual(self.results(a), ["    1\tone"])

    async def test_an_answer_that_looks_like_one_is_shown(self):
        async with Fake('{"answer": 42}') as f:
            _, said, _ = await self.turn(self.agent(f), "go")
        self.assertEqual(said, '{"answer": 42}')

    async def test_sent_back_and_then_held_to_the_schema(self):
        self.put("a.txt", "one\n")

        def third(body):
            self.assertEqual(body["response_format"]["json_schema"]["schema"]["required"], ["path"])
            return '{"path": "a.txt"}'
        async with Fake([call("read", {"offset": 1})], [call("read", {"offset": 1})], third, "Done.") as f:
            a = self.agent(f)
            _, _, why = await self.turn(a, "go")
        self.assertEqual(why, "done")
        r = self.results(a)
        self.assertIn("path is missing", r[0])
        self.assertIn('"required": ["path"]', r[0])
        self.assertEqual(r[1], "    1\tone")

    async def test_a_call_cut_off_never_writes(self):
        p = self.put("a.txt", "one\n")
        async with Fake([call("edit", '{"path": "a.txt", "old": "one", "new": "half of i'), "CUT"], "Done.") as f:
            a = self.agent(f)
            await self.turn(a, "go")
        self.assertEqual(p.read_text(), "one\n")
        self.assertIn("cut off", self.results(a)[0])

    async def test_an_unknown_tool(self):
        async with Fake([call("teleport", {})], "Sorry.") as f:
            a = self.agent(f)
            await self.turn(a, "go")
        self.assertIn("The tools are: read, search", self.results(a)[0])

    async def test_through_the_prompt(self):
        self.put("a.txt", "one\n")
        async with Fake('<tool_call>{"name": "read", "arguments": {"path": "a.txt"}}</tool_call>', "Done.") as f:
            a = self.agent(f)
            a.tool_style = "prompt"
            await self.turn(a, "go")
        self.assertNotIn("tools", f.requests[1])
        self.assertIn("# Tools", f.requests[1]["messages"][0]["content"])
        self.assertIn("one", f.requests[1]["messages"][-1]["content"])
        self.assertEqual({m["role"] for m in f.requests[1]["messages"]}, {"system", "user", "assistant"})


class Allowed(Case):
    async def test_asked_and_refused(self):
        self.put("a.txt", "one\n")
        async with Fake([call("edit", {"path": "a.txt", "old": "one", "new": "two"})], "All right.") as f:
            a = self.agent(f, "build")
            await self.turn(a, "go", "no: use three")
        self.assertIn("They say: use three", self.results(a)[0])
        self.assertEqual((self.dir / "a.txt").read_text(), "one\n")
        self.assertIn("+two", self.asked[0]["preview"])

    async def test_always_is_a_rule(self):
        edit = lambda a, b: [call("edit", {"path": "a.txt", "old": a, "new": b})]
        self.put("a.txt", "1")
        async with Fake(edit("1", "2"), edit("2", "3"), "Done.") as f:
            a = self.agent(f, "build")
            await self.turn(a, "go", "always")
        self.assertEqual((len(self.asked), self.asked[0]["rule"], (self.dir / "a.txt").read_text()), (1, "edit(**)", "3"))

    async def test_plan_changes_nothing(self):
        self.put("a.txt", "one\n")
        async with Fake([call("edit", {"path": "a.txt", "old": "one", "new": "two"}), call("shell", {"command": "touch b"})], "The plan.") as f:
            a = self.agent(f, "plan")
            await self.turn(a, "go", "yes")
        self.assertEqual((self.asked, sorted(p.name for p in self.dir.iterdir())), ([], ["a.txt"]))
        self.assertIn("read-only", self.results(a)[0])


class Checked(Case):
    def setUp(self):
        super().setUp()
        self.put("calc.py", "def add(a, b):\n    return a - b\n")
        self.put("test_calc.py", "import unittest\nfrom calc import add\nclass T(unittest.TestCase):\n    def test(self):\n        self.assertEqual(add(1, 2), 3)\n")

    fix = staticmethod(lambda a, b: [call("edit", {"path": "calc.py", "old": a, "new": b})])

    @unittest.skipUnless(SANDBOX, "no sandbox")
    async def test_what_fails_goes_back(self):
        async with Fake(self.fix("a - b", "a * b"), "Fixed.", self.fix("a * b", "a + b"), "Now it is.") as f:
            a = self.agent(f)
            ev, _, why = await self.turn(a, "fix it")
        self.assertEqual([e.data["state"] for e in ev if e.kind == "verify"], ["running", "error", "running", "done"])
        self.assertIn("[Automatic check]", a.messages[4]["content"])
        self.assertEqual(why, "done")

    async def test_it_doesnt_run_what_the_agent_just_ran(self):
        ran = lambda b: [call("shell", {"command": f"cd {self.dir} && " + verify.detect(self.dir)})]
        async with Fake(self.fix("a - b", "a + b"), ran, "Fixed.") as f:
            ev, _, _ = await self.turn(self.agent(f), "fix it", "yes")
        self.assertEqual([e for e in ev if e.kind == "verify"], [])
        self.assertIs(ev[-1].data["checked"], True)

    @unittest.skipUnless(SANDBOX, "no sandbox")
    async def test_what_only_looks_like_the_check_isnt_it(self):
        check = verify.detect(self.dir)
        for command in ("cat test_calc.py", f"{check} 2>&1 | tail -3", f"{check}; echo", f"{check} || true", "python3 -m unittest -q test_calc.T.none; true"):
            self.put("calc.py", "def add(a, b):\n    return a - b\n")
            async with Fake(self.fix("a - b", "a * b"), [call("shell", {"command": command})], "Done.") as f:
                ev, _, _ = await self.turn(self.agent(f, verify_rounds=1), "fix it")
            self.assertIn("error", [e.data["state"] for e in ev if e.kind == "verify"], command)
            self.assertIs(ev[-1].data["checked"], False, command)

    @unittest.skipUnless(SANDBOX and shutil.which("git"), "no sandbox or no git")
    async def test_what_a_command_changes_is_checked(self):
        sed = [call("shell", {"command": "sed -i 's/a - b/a * b/' calc.py"})]
        async with Fake(sed, "Done.") as f:
            ev, _, _ = await self.turn(self.agent(f, verify_rounds=1), "fix it")
        self.assertIs(ev[-1].data["checked"], False)
        # After it passed, too.
        self.put("calc.py", "def add(a, b):\n    return a + b\n")
        async with Fake([call("edit", {"path": "calc.py", "old": "a + b", "new": "b + a"})], lambda b: [call("shell", {"command": verify.detect(self.dir)})],
                        [call("shell", {"command": "sed -i 's/b + a/b - a/' calc.py"})], "Done.") as f:
            ev, _, _ = await self.turn(self.agent(f, verify_rounds=1), "fix it")
        self.assertIs(ev[-1].data["checked"], False)
        # A command that changes nothing isn't a reason to.
        async with Fake([call("shell", {"command": "python3 -c 'print(1)'"})], "One.") as f:
            ev, _, _ = await self.turn(self.agent(f), "what's 1")
        self.assertEqual(([e for e in ev if e.kind == "verify"], ev[-1].data["checked"]), ([], None))

    @unittest.skipUnless(SANDBOX, "no sandbox")
    async def test_the_last_fix_is_checked_too(self):
        async with Fake(self.fix("a - b", "a * b"), "Fixed.", self.fix("a * b", "a + b"), "Now it is.") as f:
            ev, _, _ = await self.turn(self.agent(f, verify_rounds=1), "fix it")
        self.assertEqual([e.data["state"] for e in ev if e.kind == "verify"], ["running", "error", "running", "done"])
        self.assertIs(ev[-1].data["checked"], True)

    @unittest.skipUnless(SANDBOX, "no sandbox")
    async def test_it_gives_up_at_some_point(self):
        n = iter(range(100))
        async with Fake(self.fix("a - b", "a * 0"), *([lambda b: self.fix(f"a * {(i := next(n))}", f"a * {i + 1}"), "Fixed."] * 9)) as f:
            a = self.agent(f, verify_rounds=2)
            f.script.insert(1, "Fixed.")
            ev, _, _ = await self.turn(a, "fix it")
        self.assertEqual(sum("[Automatic check]" in str(m["content"]) for m in a.messages if m["role"] == "user"), 2)
        self.assertEqual(sum(e.kind == "verify" and e.data["state"] == "error" for e in ev), 3)      # the last fix is checked, not sent back

    async def test_it_asks_where_commands_ask_and_only_after_changes(self):
        async with Fake("Nothing to do.") as f:
            await self.turn(self.agent(f, "build"), "look")
        self.assertEqual(self.asked, [])
        async with Fake(self.fix("a - b", "a + b"), "Fixed.") as f:
            ev, _, _ = await self.turn(self.agent(f, "build", ask_edits=False), "fix it", "no")
        self.assertEqual(self.asked[0]["why"], "To check the changes")
        self.assertEqual([e for e in ev if e.kind == "verify"], [])

    @unittest.skipUnless(shutil.which("git"), "no git")
    async def test_undo(self):
        async with Fake(self.fix("a - b", "a + b"), "Fixed.") as f:
            a = self.agent(f, verify="off")
            await self.turn(a, "fix it")
        self.assertEqual([c["path"] for c in a.checkpoints.changes()], ["calc.py"])
        self.assertEqual(a.checkpoints.undo()["label"], "fix it")
        self.assertIn("a - b", (self.dir / "calc.py").read_text())


class Room(Case):
    async def test_old_turns_are_summed_up(self):
        for i in range(12):
            self.put(f"f{i}.txt", f"file {i}\n" + "some words\n" * 700)

        def model(body):
            if not body.get("stream"):
                self.assertIn("read", body["messages"][0]["content"])
                return "SUMMARY: read many files"
            n = sum(m["role"] == "assistant" for m in body["messages"])
            model.n += 1
            return [call("read", {"path": f"f{model.n - 1}.txt"})] if model.n <= 12 else f"Done after {n}."
        model.n = 0
        async with Fake(model) as f:
            a = self.agent(f, tool_output=6000)
            a.ctx = 8000
            ev, said, why = await self.turn(a, "THE REQUEST: read them all")
        self.assertEqual(why, "done")
        self.assertTrue(any(e.data.get("why") == "compact" for e in ev if e.kind == "info"))
        sent = f.requests[-1]["messages"]
        self.assertTrue(any("THE REQUEST" in str(m["content"]) for m in sent))
        for r in (r for r in f.requests if r.get("stream")):
            self.assertLess(len(json.dumps(r["messages"])) / 4, 8000)
            roles = [m["role"] for m in r["messages"]]
            self.assertEqual(roles[:2], ["system", "user"])
            ids = [c["id"] for m in r["messages"] for c in m.get("tool_calls") or []]
            self.assertEqual(ids, [m["tool_call_id"] for m in r["messages"] if m["role"] == "tool"])

    async def test_the_server_says_its_too_long(self):
        async with Fake({"status": 400, "error": "the request exceeds the available context size, try increasing it"}, "ok", "Fits now.") as f:
            a = self.agent(f)
            a.messages = [{"role": r, "content": f"{i} " + "x" * 9000} for i in range(4) for r in ("user", "assistant")]
            _, said, why = await self.turn(a, "go")
        self.assertEqual((said, why), ("Fits now.", "done"))
        self.assertLess(len(json.dumps(f.requests[-1])), len(json.dumps(f.requests[0])))


class Added(Case):
    def project(self, name, text):
        return self.put(f".coral/{name}", text)

    async def test_skill_on_demand(self):
        self.project("skills/release/SKILL.md", "---\nname: release\ndescription: Publish a new version of the package\n---\nSECRET STEPS")
        self.project("skills/other/SKILL.md", "---\nname: other\ndescription: Water the plants\n---\nHOSE")
        async with Fake([call("skill", {"name": "other"})], "Done.") as f:
            a = self.agent(f)
            await self.turn(a, "hello")
            await self.turn(a, "please publish a new version of the package")
        first = f.requests[0]["messages"]
        self.assertIn("- release: Publish", first[0]["content"])
        self.assertNotIn("SECRET STEPS", json.dumps(first))
        self.assertIn("HOSE", self.results(a)[0])
        self.assertIn("SECRET STEPS", f.requests[-1]["messages"][-1]["content"])

    async def test_rule_for_some_files(self):
        self.project("rules/py.md", '---\npaths: ["*.py"]\n---\nUSE TABS')
        self.project("rules/all.md", "ALWAYS THIS")
        self.put("a.py", "x")
        self.put("a.txt", "x")
        async with Fake([call("read", {"path": "a.txt"})], [call("read", {"path": "a.py"})], [call("read", {"path": "a.py", "limit": 1})], "Done.") as f:
            a = self.agent(f)
            await self.turn(a, "go")
        self.assertEqual(["USE TABS" in r for r in self.results(a)], [False, True, False])
        self.assertIn("ALWAYS THIS", f.requests[0]["messages"][0]["content"])
        self.assertNotIn("USE TABS", f.requests[0]["messages"][0]["content"])

    async def test_command_and_its_mode(self):
        self.project("commands/look.md", "---\nmode: plan\n---\nLook at $1 and $ARGUMENTS.")
        async with Fake("Looked.") as f:
            a = self.agent(f)
            await self.turn(a, "/look a b")
            await self.turn(a, "/nothing here")
        self.assertIn("Look at a and a b.", f.requests[0]["messages"][-1]["content"])
        self.assertIn("Mode: plan", f.requests[0]["messages"][-1]["content"])
        self.assertEqual(a.mode, "auto")
        self.assertIn("/nothing here", f.requests[1]["messages"][-1]["content"])

    async def test_subagent(self):
        self.put("a.txt", "one\n")
        async with Fake([call("agent", {"role": "explorer", "task": "find one"})], [call("read", {"path": "a.txt"})], [call("edit", {"path": "a.txt", "old": "one", "new": "x"})],
                        "It's in a.txt:1", "Found.") as f:
            a = self.agent(f, task_models={"search": "small"})
            a.route = lambda m: (f.base, {}, False, m)
            seen = []

            async def live(e):
                seen.append(e)
            a.emit = live
            await self.turn(a, "go")
        self.assertEqual(self.results(a), ["It's in a.txt:1"])
        self.assertEqual([r["model"] for r in f.requests], ["fake", "small", "small", "small", "fake"])
        self.assertEqual([t["function"]["name"] for t in f.requests[1]["tools"]], ["read", "search"])
        self.assertEqual((self.dir / "a.txt").read_text(), "one\n")
        self.assertEqual([(e.data["kind"], e.data["tool"]) for e in seen if e.kind == "sub"][:2], [("tool_call", "read"), ("tool_result", "read")])

    async def test_hooks(self):
        log = self.dir / "log"
        self.project("hooks.json", json.dumps({
            "before_tool": [{"match": "shell(rm *)", "command": "echo not that >&2; exit 2"}], "prompt": [{"command": "echo EXTRA"}],
            "after_edit": [{"match": "edit(*.txt)", "command": f"echo formatted $CORAL_FILE; echo x >> {log}"}], "session_end": [{"command": f"echo end >> {log}"}]}))
        script = ([call("shell", {"command": "rm a"})], [call("edit", {"path": "a.txt", "old": "", "new": "x"})], "Done.")
        async with Fake(*script) as f:
            a = self.agent(f)
            await self.turn(a, "go", "yes")
            self.assertNotIn("formatted", self.results(a)[1])          # the folder isn't trusted yet
        extras.trust(self.dir)
        (self.dir / "a.txt").unlink()
        async with Fake(*script) as f:
            a = self.agent(f)
            await self.turn(a, "go", "yes")
            await a.end()
        self.assertIn("not that", self.results(a)[0])
        self.assertIn(f"formatted {self.dir}/a.txt", self.results(a)[1])
        self.assertIn("EXTRA", f.requests[0]["messages"][-1]["content"])
        self.assertEqual(log.read_text(), "x\nend\n")
        self.project("hooks.json", "{}")
        self.assertFalse(extras.trusted(self.dir))                    # changed: asked again

    async def test_memory(self):
        async with Fake([call("remember", {"fact": "The user likes tabs", "everywhere": True})], "Noted.", "Hi.") as f:
            await self.turn(self.agent(f), "remember I like tabs")
            await self.turn(self.agent(f), "hello")
        self.addCleanup(memory.forget, "The user likes tabs")
        self.assertIn("- The user likes tabs", f.requests[-1]["messages"][0]["content"])
        self.assertFalse(memory.add("the user likes  tabs."))


if __name__ == "__main__":
    unittest.main()
