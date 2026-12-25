import asyncio
import os
import time
import unittest
from unittest import mock

from coral import context, sandbox, tools, verify
from coral.config import CONFIG_DIR, HOME
from coral.tools import Workspace

from .fake import Case

SANDBOX = sandbox.ok()[0]


class Files(Case):
    def setUp(self):
        super().setUp()
        self.w = Workspace(self.dir)

    async def edit(self, old, new, **kw):
        return await self.w.run("edit", {"path": "a.py", "old": old, "new": new, **kw})

    async def test_read(self):
        self.put("a.py", "one\ntwo\nthree\n")
        self.assertEqual(await self.w.run("read", {"path": "a.py"}), "    1\tone\n    2\ttwo\n    3\tthree")
        self.assertIn("lines 2–2 of 3. Go on with offset 3", await self.w.run("read", {"path": "a.py", "offset": 2, "limit": 1}))
        self.assertIn("a.py", await self.w.run("read", {"path": "."}))
        self.assertIn("Close to it: a.py", await self.w.run("read", {"path": "aa.py"}))
        (self.dir / "b").write_bytes(b"\0\1")
        self.assertTrue((await self.w.run("read", {"path": "b"})).startswith("ERROR"))

    async def test_search(self):
        self.put("src/a.py", "def hello(): pass\n")
        self.put("node_modules/x.py", "def hello(): pass\n")
        self.assertEqual(await self.w.run("search", {"pattern": "hel+o", "files": "*.py", "path": "src"}), "src/a.py:1:def hello(): pass")
        self.assertEqual(await self.w.run("search", {"files": "*.py"}), "src/a.py")
        self.assertEqual(await self.w.run("search", {"pattern": "nope"}), "Nothing found.")
        self.assertTrue((await self.w.run("search", {"pattern": "("})).startswith("ERROR"))

    async def test_exact_replacement(self):
        p = self.put("a.py", "x = 1\ny = 1\n")
        p.chmod(0o755)
        self.assertEqual(await self.edit("x = 1", "x = 2"), "Changed a.py.")
        self.assertEqual(p.read_text(), "x = 2\ny = 1\n")
        self.assertEqual(p.stat().st_mode & 0o777, 0o755)
        self.assertIn("2 times (lines 1, 2)", await self.edit(" = ", " == "))
        await self.edit(" = ", " += ", all=True)
        self.assertEqual(p.read_text(), "x += 2\ny += 1\n")

    async def test_what_goes_wrong_is_said(self):
        self.put("a.py", "def area(self):\n    return self.w * self.h\n")
        r = await self.edit("return self.w*self.h", "return 0")
        self.assertIn("line 2", r)
        self.assertIn("    return self.w * self.h", r)
        self.assertIn("already exists", await self.edit("", "all new"))
        self.assertIn("same", await self.edit("def", "def"))
        self.assertIn("doesn't parse now: line 1", await self.edit("def area(self):", "def area(self:"))

    async def test_line_numbers_copied_from_read(self):
        p = self.put("a.py", "a = 1\nb = 2\n")
        self.assertEqual(await self.edit("    1\ta = 1\n    2\tb = 2", "    1\ta = 3\n    2\tb = 2"), "Changed a.py.")
        self.assertEqual(p.read_text(), "a = 3\nb = 2\n")

    async def test_windows_line_ends_stay(self):
        p = self.dir / "a.py"
        p.write_bytes(b"a = 1\r\nb = 2\r\n")
        await self.edit("a = 1\nb = 2", "a = 1\nb = 3")
        self.assertEqual(p.read_bytes(), b"a = 1\r\nb = 3\r\n")

    async def test_a_new_file(self):
        self.assertEqual(await self.w.run("edit", {"path": "new/dir/a.txt", "old": "", "new": "hi"}), "Made new/dir/a.txt.")
        self.assertEqual((self.dir / "new/dir/a.txt").read_text(), "hi")


class Shell(Case):
    def setUp(self):
        super().setUp()
        self.w = Workspace(self.dir)

    async def sh(self, command, **kw):
        return await self.w.run("shell", {"command": command, **kw})

    async def test_result(self):
        self.assertEqual(await self.sh("echo hi; exit 3"), "hi\n[exit 3]")
        self.assertEqual(await self.sh("true"), "[exit 0, no output]")
        self.assertEqual(await self.sh("printf '\\033[31mred\\033[0m 1%%\\r99%%\\n'"), "99%\n[exit 0]")

    async def test_long_output_is_cut_and_kept(self):
        self.w.outputs = self.dir / "out"
        r = await self.sh("echo first; seq 100000; echo last")
        self.assertLess(len(r), 9000)
        self.assertTrue(r.startswith("first\n1\n") and "99999\n100000\nlast\n[exit 0]" in r)
        self.assertIn("50000", next((self.dir / "out").iterdir()).read_text())

    async def test_time_runs_out_and_nothing_stays(self):
        t = time.time()
        self.assertIn("more than 1 s", await self.sh("sleep 60 & sleep 60", timeout=1))
        self.assertLess(time.time() - t, 5)

    async def test_stopping_kills_it(self):
        mark = f"6{os.getpid()}"
        t = asyncio.create_task(self.sh(f"sleep {mark}"))
        await asyncio.sleep(0.6)
        t.cancel()
        with self.assertRaises(asyncio.CancelledError):
            await t
        await asyncio.sleep(0.3)
        p = await asyncio.create_subprocess_exec("pgrep", "-f", f"^sleep {mark}", stdout=asyncio.subprocess.DEVNULL)
        self.assertEqual(await p.wait(), 1)


@unittest.skipUnless(SANDBOX, sandbox.ok()[1])
class Sandboxed(Case):
    def setUp(self):
        super().setUp()
        self.w = Workspace(self.dir)

    async def sh(self, command, **kw):
        return await self.w.run("shell", {"command": command}, **kw)

    async def test_only_the_folder_can_change(self):
        self.assertIn("[exit 0", await self.sh("echo a > here && cat here"))
        self.assertTrue((self.dir / "here").exists())
        out = HOME / "escaped"
        r = await self.sh(f"echo a > {out}")
        self.assertIn("outside set to true", r)
        self.assertFalse(out.exists())

    async def test_plan_cant_change_it(self):
        self.assertNotIn("[exit 0", await self.sh("touch here", readonly=True))
        self.assertFalse((self.dir / "here").exists())

    async def test_no_network_no_keys_no_desktop(self):
        (HOME / ".ssh").mkdir(exist_ok=True)
        (HOME / ".ssh/id").write_text("private")
        os.environ["MY_API_KEY"] = "private"
        self.addCleanup(os.environ.pop, "MY_API_KEY")
        self.assertNotIn("private", await self.sh(f"cat {HOME}/.ssh/id; env"))
        self.assertNotIn("[exit 0", await self.sh("exec 3<>/dev/tcp/1.1.1.1/53"))
        self.assertIn("0\n", await self.sh("find /run -type s 2>/dev/null | wc -l"))

    async def test_writing_to_what_is_hidden_fails(self):
        for d in (HOME / ".ssh", CONFIG_DIR):
            d.mkdir(parents=True, exist_ok=True)
            (d / "there").write_text("private")
            self.assertNotIn("there", await self.sh(f"ls -A {d}"))
            for command in (f"echo a > {d}/new && cat {d}/new", f"mkdir -p {d}/skills/x && echo a > {d}/skills/x/SKILL.md"):
                r = await self.sh(command)
                self.assertNotIn("[exit 0", r)
                self.assertIn("outside set to true", r)
            self.assertEqual([p.name for p in d.iterdir() if p.name in ("new", "skills")], [])
            self.assertEqual((d / "there").read_text(), "private")

    async def test_git_hooks_cant_be_planted(self):
        self.put(".git/hooks/x", "")
        self.assertNotIn("[exit 0", await self.sh("echo evil > .git/hooks/pre-commit"))
        self.assertIn("[exit 0", await self.sh("echo ok > .git/fine"))

    async def test_home_itself_is_read_only(self):
        w = Workspace(HOME)
        self.assertNotIn("[exit 0", await w.run("shell", {"command": "touch from-home"}))
        self.assertFalse((HOME / "from-home").exists())


class Context(unittest.TestCase):
    def test_clip_keeps_both_ends(self):
        t = "\n".join(str(i) for i in range(5000))
        c = context.clip(t, 1000)
        self.assertLess(len(c), 1100)
        self.assertTrue(c.startswith("0\n1\n") and c.endswith("4998\n4999"))
        self.assertEqual(context.clip("short", 1000), "short")

    def test_cut_never_starts_with_a_result(self):
        m = [{"role": "user", "content": "u"}, {"role": "assistant", "content": "", "tool_calls": [{"function": {"name": "a", "arguments": "{}"}}]},
             {"role": "tool", "content": "x" * 500}, {"role": "tool", "content": "y" * 10}, {"role": "assistant", "content": "z"}]
        for room in (1, 40, 200, 700, 5000):
            self.assertNotEqual(m[context.cut(m, room)]["role"], "tool", room)
        self.assertEqual(context.cut(m, 5000), 0)

    def test_shed(self):
        m = [{"role": "tool", "content": "x" * 5000}, {"role": "tool", "content": "y" * 5000}]
        self.assertGreater(context.shed(m, 1), 4000)
        self.assertEqual(len(m[1]["content"]), 5000)


class Verify(Case):
    @mock.patch.object(verify.shutil, "which", lambda tool: f"/usr/bin/{tool}")      # make and npm, installed or not
    def test_detect(self):
        self.assertEqual(verify.detect(self.dir), "")
        self.put("Makefile", "all:\n\ntest:\n\ttrue\n")
        self.assertEqual(verify.detect(self.dir), "make test")
        self.put("test_a.py", "")
        self.assertIn("python3 -m", verify.detect(self.dir))
        self.put("package.json", '{"scripts": {"test": "echo \\"Error: no test specified\\" && exit 1", "build": "tsc"}}')
        self.assertEqual(verify.detect(self.dir), "npm run build")

    def test_what_counts_as_the_check(self):
        py, npm = "python3 -m pytest -q -x", "npm run test"
        for command, check in (("pytest", py), ("python -m pytest -v 2>&1", py), (f"cd {self.dir} && pytest -q", py), ("npm test", npm),
                               ("go build ./... && go test ./...", "go build ./... && go test ./..."), ("cargo test", "cargo test --quiet --offline")):
            self.assertTrue(verify.counts(command, check, self.dir), command)
        for command, check in (("ls tests", py), ("cat tests/test_a.py", py), ("pytest | tail -3", py), ("pytest; git status", py), ("pytest || true", py), ("pytest &", py),
                               ("pytest\ntrue", py), ("! pytest", py), ("pytest tests/test_a.py", py), ("cd / && pytest", py), ("git stash && pytest && git stash pop", py),
                               ("pytest --co", py), ("echo $(pytest)", py), ("pytest > out", py), ("npm run build", npm), ("make test", ""), ("", "")):
            self.assertFalse(verify.counts(command, check, self.dir), command)


if __name__ == "__main__":
    unittest.main()
