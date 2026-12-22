import shutil
import subprocess
import unittest
from unittest import mock

from coral import checkpoints
from coral.checkpoints import Checkpoints

from .fake import Case


@unittest.skipUnless(shutil.which("git"), "git isn't installed")
class Undo(Case):
    def setUp(self):
        super().setUp()
        self.a, self.b = self.put("a.txt", "one\n"), self.put("src/b.txt", "bee\n")
        self.c = Checkpoints(self.dir, "chat")

    def tree(self):
        return {str(p.relative_to(self.dir)): p.read_text() for p in sorted(self.dir.rglob("*")) if p.is_file() and ".git/" not in str(p)}

    def test_changes_and_undo_and_redo(self):
        was = self.tree()
        self.assertEqual(self.c.take("first"), 1)
        self.a.write_text("one\ntwo\n")
        self.b.unlink()
        self.put("new/deep/c.txt", "c\n")
        now = self.tree() | {}
        self.assertEqual([(x["path"], x["status"], x["added"], x["removed"]) for x in self.c.changes()],
                         [("a.txt", "changed", 1, 0), ("new/deep/c.txt", "added", 1, 0), ("src/b.txt", "deleted", 0, 1)])
        self.assertIn("+two", self.c.diff("a.txt"))
        r = self.c.undo()
        self.assertEqual((len(r["files"]), r["label"]), (3, "first"))
        self.assertEqual(self.tree(), was)
        self.assertFalse((self.dir / "new").exists())
        self.assertTrue(self.c.can_redo)
        self.c.redo()
        self.assertEqual(self.tree(), now)

    def test_turn_by_turn(self):
        states = []
        for i in range(3):
            states.append(self.tree())
            self.assertEqual(self.c.take(f"turn {i}"), i + 1)
            self.a.write_text(f"{i}\n")
        for i in (2, 1, 0):
            self.assertEqual(self.c.undo()["label"], f"turn {i}")
            self.assertEqual(self.tree(), states[i])
        self.assertEqual(self.c.undo()["files"], [])

    def test_back_to_one(self):
        self.c.take("a")
        self.a.write_text("2")
        self.c.take("b")
        self.a.write_text("3")
        self.c.undo(1)
        self.assertEqual(self.a.read_text(), "one\n")
        self.assertEqual([c["label"] for c in self.c.list()], ["a"])

    def test_nothing_new_is_no_checkpoint(self):
        self.assertEqual((self.c.take("a"), self.c.take("b")), (1, 1))

    def test_revert_one_file(self):
        self.c.take("a")
        self.a.write_text("x")
        self.b.write_text("y")
        self.assertEqual(self.c.revert("a.txt"), ["a.txt"])
        self.assertEqual((self.a.read_text(), self.b.read_text()), ("one\n", "y"))

    def test_the_persons_own_git_isnt_touched(self):
        g = lambda *a: subprocess.run(["git", *a], cwd=self.dir, capture_output=True, text=True, check=True).stdout
        g("init", "-q")
        g("add", "a.txt")
        before = g("status", "--porcelain"), (self.dir / ".git/index").read_bytes()
        self.c.take("a")
        self.put("n", "n")
        self.c.undo()
        self.assertEqual((g("status", "--porcelain"), (self.dir / ".git/index").read_bytes()), before)

    def test_ignored_files_the_agent_edits(self):
        self.put(".gitignore", "*.env\n")
        env = self.put("my.env", "A=1\n")
        self.c.take("a")
        self.c.touch(env)
        env.write_text("A=2\n")
        self.assertEqual([x["path"] for x in self.c.changes()], ["my.env"])
        self.c.undo()
        self.assertEqual(env.read_text(), "A=1\n")

    def test_a_folder_too_big_keeps_only_whats_edited(self):
        with mock.patch.object(checkpoints, "MAX_FILES", 1):
            self.c.touch(self.a)
            self.c.take("a")
            self.assertTrue(self.c.partial)
            self.a.write_text("x")
            self.c.touch(self.b)
            self.b.write_text("y")
            self.put("other", "z")
            self.assertEqual([x["path"] for x in self.c.changes()], ["a.txt", "src/b.txt"])
            self.c.undo()
        self.assertEqual((self.a.read_text(), self.b.read_text(), (self.dir / "other").exists()), ("one\n", "bee\n", True))

    def test_it_outlives_the_daemon(self):
        self.c.take("a")
        self.a.write_text("x")
        again = Checkpoints(self.dir, "chat")
        self.assertEqual(len(again.changes()), 1)
        again.undo()
        self.assertEqual(self.a.read_text(), "one\n")
        self.assertEqual(Checkpoints(self.dir, "another").changes(), [])


if __name__ == "__main__":
    unittest.main()
