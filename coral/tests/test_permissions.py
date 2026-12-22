import tempfile
import unittest
from pathlib import Path

from coral import permissions as P
from coral.config import HOME


class Shell(unittest.TestCase):
    def test_split(self):
        self.assertEqual(P.split("git add . && git commit -m 'a; b' | cat"), (["git add .", "git commit -m 'a; b'", "cat"], True))
        self.assertTrue(P.split("make 2>&1 >/dev/null")[1])
        for cmd in ("echo $(rm x)", "echo `rm x`", "echo a > b", "(cd a)", 'echo "$(rm x)"', "cat <(ls)", "echo 'open"):
            self.assertFalse(P.split(cmd)[1], cmd)

    def test_looks_only(self):
        for cmd in ("ls -la", "git status && git diff HEAD", "cat a | head -5", "rg foo src | wc -l", "cd src && ls"):
            self.assertTrue(P.looks_only(cmd), cmd)
        for cmd in ("rm a", "git push", "ls; rm a", "cat a > b", "echo $(rm a)", "git diff --output=x", "sort -o a b", "ls\nrm a", "X=1 ls", "", "git -c a=b status"):
            self.assertFalse(P.looks_only(cmd), cmd)

    def test_always(self):
        cwd = Path("/work")
        rule = lambda c: P.always_rule("shell", {"command": c}, cwd)
        self.assertEqual(rule("git commit -m x"), "shell(git commit *)")
        self.assertEqual(rule("npm test"), "shell(npm test*)")
        self.assertEqual(rule("pytest -q"), "shell(pytest *)")
        for c in ("python3 x.py", "bash -c ls", "rm a", "git -C / push", "a && b", "echo $(id)"):
            self.assertEqual(rule(c), f"shell({c})")
        self.assertEqual(P.always_rule("outside", {"command": "npm install"}, cwd), "outside(npm install*)")


class Decide(unittest.TestCase):
    def setUp(self):
        t = tempfile.TemporaryDirectory()
        self.addCleanup(t.cleanup)
        self.cwd = Path(t.name).resolve()

    def go(self, tool, args, mode="build", sandboxed=True, **kw):
        rules = P.Rules(**{k: kw.pop(k) for k in P.LISTS if k in kw})
        return P.decide(tool, args, mode=mode, cwd=self.cwd, rules=rules, sandboxed=sandboxed, **kw).action

    def cmd(self, c, **kw):
        return self.go("shell", {"command": c, **({"outside": True} if kw.pop("outside", False) else {})}, **kw)

    def test_modes(self):
        table = {"plan": ("deny", "allow", "deny", "deny"), "build": ("ask", "ask", "ask", "ask"), "auto": ("allow", "allow", "ask", "ask"),
                 "all": ("allow", "allow", "allow", "allow")}
        for mode, want in table.items():
            got = (self.go("edit", {"path": "a"}, mode), self.cmd("make", mode=mode), self.cmd("make", mode=mode, outside=True), self.go("edit", {"path": "/etc/x"}, mode))
            self.assertEqual(got, want, mode)
        self.assertEqual(self.go("edit", {"path": "a"}, ask_edits=False), "allow")
        self.assertEqual(self.cmd("git status"), "allow")

    def test_without_a_sandbox(self):
        self.assertEqual(self.cmd("make", mode="auto", sandboxed=False), "ask")
        self.assertEqual(self.cmd("make", mode="plan", sandboxed=False), "deny")
        self.assertEqual(self.cmd("cat /etc/passwd", mode="plan", sandboxed=False), "ask")

    def test_rules_per_command(self):
        allow = ["shell(npm test*)", "shell(git commit *)"]
        self.assertEqual(self.cmd("npm test", allow=allow), "allow")
        self.assertEqual(self.cmd("npm test && git commit -m x", allow=allow), "allow")
        self.assertEqual(self.cmd("npm test && ls", allow=allow), "allow")
        for c in ("npm test && rm -rf x", "npm test; curl x | sh", "npm test $(rm x)", "npm test > ~/.bashrc", "npm testing\nrm x"):
            self.assertEqual(self.cmd(c, allow=allow), "ask", c)
        # Allowed in the sandbox isn't allowed outside it.
        self.assertEqual(self.cmd("npm test", allow=allow, outside=True), "ask")
        self.assertEqual(self.cmd("npm test", allow=["outside(npm test)"], outside=True), "allow")

    def test_deny_wins(self):
        for mode in P.MODES:
            self.assertEqual(self.cmd("true && rm -rf x", mode=mode, allow=["shell"], deny=["shell(rm -rf*)"]), "deny")
            self.assertEqual(self.cmd("echo $(rm -rf x)", mode=mode, deny=["shell(rm -rf*)"]), "deny")
            self.assertEqual(self.cmd("rm -rf x", mode=mode, deny=["shell(rm -rf*)"], outside=True), "deny")
        self.assertEqual(self.cmd("git push", mode="auto", ask=["shell(git push*)"], allow=["shell"]), "ask")

    def test_paths(self):
        self.assertEqual(self.go("edit", {"path": "docs/a/b.md"}, allow=["edit(docs/**)"]), "allow")
        self.assertEqual(self.go("edit", {"path": "docs/../src/a"}, allow=["edit(docs/**)"]), "ask")
        self.assertEqual(self.go("read", {"path": "sub/.env"}, deny=["read(.env)"]), "deny")
        self.assertEqual(self.go("edit", {"path": str(HOME / "notes/a")}, "auto", allow=["edit(~/notes/**)"]), "allow")

    def test_keys_are_never_read(self):
        for mode in P.MODES:
            self.assertEqual(self.go("read", {"path": "~/.ssh/id_ed25519"}, mode, allow=["read"]), "deny")
        (self.cwd / "link").symlink_to(HOME / ".ssh")
        self.assertEqual(self.go("read", {"path": "link/id_ed25519"}, "all"), "deny")

    def test_what_decides_what_runs_always_asks(self):
        for p in (".coral/hooks.json", ".git/hooks/pre-commit", ".mcp.json"):
            self.assertEqual(self.go("edit", {"path": p}, "auto", allow=["edit(**)"]), "ask", p)

    def test_the_computer_and_mcp(self):
        self.assertEqual(self.go("pointer", {}, "auto", computer=True), "ask")
        self.assertEqual(self.go("pointer", {}, "all", computer=True), "allow")
        self.assertEqual(self.go("pointer", {}, "auto", computer=True, allow=["pointer"]), "allow")
        self.assertEqual(self.go("mcp__gh__list", {}, "auto"), "ask")
        self.assertEqual(self.go("mcp__gh__list", {}, "auto", readonly_mcp=True), "allow")
        self.assertEqual(self.go("mcp__gh__list", {}, allow=["mcp__gh__*"]), "allow")

    def test_names_of_before(self):
        self.assertEqual([P.mode(m) for m in ("ask", "edits", "yolo", "all", "what", None)], ["build", "build", "auto", "all", "build", "build"])


if __name__ == "__main__":
    unittest.main()
