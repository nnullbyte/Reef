import unittest

from coral import toolcall
from coral.tools import EXTRA, SCHEMAS

NAMES = [s["function"]["name"] for s in SCHEMAS]
SCHEMA = {s["function"]["name"]: s["function"]["parameters"] for s in SCHEMAS + list(EXTRA.values())}


class Names(unittest.TestCase):
    def test_other_agents_names(self):
        for was, now in {"bash": "shell", "Read": "read", "functions.edit": "edit", "write_file": "edit", "grep": "search", "serch": "search"}.items():
            self.assertEqual(toolcall.name(was, NAMES), now)

    def test_unknown(self):
        self.assertIsNone(toolcall.name("teleport", NAMES))
        self.assertIsNone(toolcall.name("", NAMES))


class Arguments(unittest.TestCase):
    def test_fine_ones_are_left_alone(self):
        self.assertEqual(toolcall.parse('{"path": "a"}'), ({"path": "a"}, ""))
        self.assertEqual(toolcall.parse(""), ({}, ""))

    def test_repairs(self):
        for raw in ('```json\n{"path": "a"}\n```', '{"path": "a",}', "{'path': 'a'}", '"{\\"path\\": \\"a\\"}"', 'Sure: {"path": "a"}'):
            self.assertEqual(toolcall.parse(raw), ({"path": "a"}, "fixed"), raw)
        self.assertEqual(toolcall.parse('{"new": "one\ntwo"}'), ({"new": "one\ntwo"}, "fixed"))

    def test_a_missing_end_is_told_apart(self):
        self.assertEqual(toolcall.parse('{"path": "a", "new": "half a fi'), ({"path": "a", "new": "half a fi"}, "cut"))
        self.assertEqual(toolcall.parse("nothing here"), (None, "bad"))

    def test_schema(self):
        a, wrong = toolcall.check("read", {"file_path": "a.py", "offset": "10", "extra": 1, "limit": None}, SCHEMA["read"])
        self.assertEqual((a, wrong), ({"path": "a.py", "offset": 10}, []))
        a, wrong = toolcall.check("edit", {"path": "a", "old_string": "x"}, SCHEMA["edit"])
        self.assertEqual(wrong, ["new is missing"])
        self.assertEqual(toolcall.check("read", {"path": "a", "offset": "soon"}, SCHEMA["read"])[1], ["offset must be integer"])
        self.assertEqual(toolcall.check("shell", {"command": ["ls", "pwd"]}, SCHEMA["shell"])[0], {"command": "ls\npwd"})
        self.assertEqual(toolcall.check("todo", {"todos": '[{"content": "a", "status": "Pending"}]'}, SCHEMA["todo"])[1], [])

    def test_an_alias_never_wins_over_the_name(self):
        self.assertEqual(toolcall.check("edit", {"text": "b", "path": "p", "old": "o", "new": "a"}, SCHEMA["edit"])[0]["new"], "a")


class InText(unittest.TestCase):
    def one(self, text):
        rest, calls = toolcall.calls_in_text(text, NAMES)
        self.assertEqual(len(calls), 1, text)
        return rest, calls[0]["name"], toolcall.parse(calls[0]["arguments"])[0]

    def test_forms(self):
        want = ("read", {"path": "a.py"})
        for text in ('<tool_call>{"name": "read", "arguments": {"path": "a.py"}}</tool_call>',
                     '<tool_call>\n{"name": "read_file", "arguments": {"path": "a.py"}}',
                     "<tool_call><function=read><parameter=path>\na.py\n</parameter></function></tool_call>",
                     "<function=read><parameter=path>a.py</parameter></function>",
                     '[TOOL_CALLS] [{"name": "read", "arguments": {"path": "a.py"}}]',
                     '```json\n{"name": "read", "arguments": {"path": "a.py"}}\n```', '{"name": "read", "parameters": {"path": "a.py"}}'):
            self.assertEqual(self.one(text)[1:], want, text)

    def test_the_words_around_it_stay(self):
        self.assertEqual(self.one('I\'ll look.\n<tool_call>{"name": "read", "arguments": {"path": "a"}}</tool_call>')[0], "I'll look.")

    def test_examples_and_answers_arent_calls(self):
        for text in ('Write it so:\n```\n<tool_call>{"name": "read", "arguments": {}}</tool_call>\n```\nand wait.', '{"name": "Ana", "age": 3}', "a < b", ""):
            self.assertEqual(toolcall.calls_in_text(text, NAMES), (text, []))


class Prompted(unittest.TestCase):
    def test_roles_take_turns_and_nothing_is_lost(self):
        m = toolcall.prompted([{"role": "system", "content": "S"}, {"role": "user", "content": "U"},
                               {"role": "assistant", "content": None, "tool_calls": [{"id": "1", "function": {"name": "read", "arguments": '{"path": "a"}'}},
                                                                                     {"id": "2", "function": {"name": "read", "arguments": '{"path": "b"}'}}]},
                               {"role": "tool", "tool_call_id": "1", "content": "AAA"}, {"role": "tool", "tool_call_id": "2", "content": "BBB"},
                               {"role": "user", "content": "go on"}], SCHEMAS)
        self.assertEqual([x["role"] for x in m], ["system", "user", "assistant", "user"])
        self.assertIn('"name": "shell"', m[0]["content"])
        for t in ("AAA", "BBB", "go on"):
            self.assertIn(t, m[3]["content"])
        self.assertEqual(len(toolcall.calls_in_text(m[2]["content"], NAMES)[1]), 2)


if __name__ == "__main__":
    unittest.main()
