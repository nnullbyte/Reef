"""The terminal app, driven through Textual's pilot with a scripted model."""
import os
import unittest

try:
    from coral.app import Coral, Permission
except ImportError:
    Coral = None

from .fake import Case, Fake, call


@unittest.skipUnless(Coral, "textual isn't installed")
class App(Case):
    async def test_a_turn_undone(self):
        self.put("a.txt", "one\n")
        was = os.getcwd()
        self.addCleanup(os.chdir, was)
        os.chdir(self.dir)
        async with Fake([call("edit", {"path": "a.txt", "old": "one", "new": "two"})], "Done.", "Hello.") as f:
            app = Coral()
            app.s.save = lambda: None
            app.s.verify = "off"
            async with app.run_test(size=(140, 45)) as pilot:
                async def until(what):
                    for _ in range(200):
                        await pilot.pause(0.05)
                        if what():
                            return
                    self.fail("it took too long")

                async def say(text):
                    box = app.query_one("#prompt")
                    box.value = text
                    box.focus()
                    await pilot.press("enter")
                app.action_tab("chat")
                app.agent.api_base, app.agent.local, app.remote = f.base, False, "fake/m"
                app.agent.mode = "build"
                await say("change it")
                await until(lambda: isinstance(app.screen, Permission))
                self.assertEqual(app.screen.rule, "edit(**)")
                await pilot.press("y")
                await until(lambda: not app.busy and len(f.requests) == 2)
                self.assertEqual((self.dir / "a.txt").read_text(), "two\n")
                await say("/undo")
                await until(lambda: (self.dir / "a.txt").read_text() == "one\n")
                await say("/mode auto")
                await until(lambda: app.agent.mode == "auto")
                await say("/explain a.txt")
                await until(lambda: len(f.requests) == 3)
                self.assertIn("Explain how this works: a.txt", f.requests[2]["messages"][-1]["content"])


if __name__ == "__main__":
    unittest.main()
