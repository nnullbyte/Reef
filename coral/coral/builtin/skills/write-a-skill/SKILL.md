---
name: write-a-skill
description: Make a new Coral skill, command, rule, subagent, hook or plugin.
---
These are plain files. For every folder they go in ~/.config/coral; for one project, in its .coral folder.

- skills/<name>/SKILL.md: a header with `name` and `description` between --- lines, then the instructions. The description says when it applies, since only that is always seen. Keep it under a page; put scripts and long references beside it.
- commands/<name>.md: a prompt run as /<name>, with $ARGUMENTS for what follows it. Header: `description`, and optionally `mode` (plan, build, auto) and `agent` (a subagent that does it).
- rules/<name>.md: instructions for certain files. Header: `paths: ["*.py", "docs/**"]`.
- agents/<name>.md: a subagent. Header: `name`, `description`, `tools: [read, search, edit, shell]`, `mode: plan` for one that only looks, `steps`, `model`. The body is its role.
- hooks.json: {"after_edit": [{"match": "edit(*.py)", "command": "ruff format \"$CORAL_FILE\""}]}. Events: session_start, prompt, before_tool (exit 2 stops it), after_tool, after_edit, stop, session_end.
- A plugin is a folder with plugin.json ({"name", "description", "version"}) and any of the above, installed with `coral plugin add <folder or git address>`.

Ask what it should do if that isn't clear, write the file with the edit tool (commands in the sandbox can't see or change ~/.config/coral), and show it.
