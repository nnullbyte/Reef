# Coral

![Coral voice mode](../../design/mockups/screens/CoralVoice.png)

Coral is Reef's assistant. It runs models on your own computer, or works with **any OpenAI-compatible service** (Ollama, LM Studio, Groq or any other). It can chat in the Island, talk with you in voice mode, offer buttons that act on the desktop, and work in your projects from its own app: read and edit files, run commands in a sandbox, search the web and make pictures.

## Setting it up

Open Settings → Coral (`reef settings coral`). For each part (**Chat**, **Listening** and **Speaking**) choose where it runs. Chat can run on **Coral** (Reef's own local AI, on this computer), **Another server** or the **Cloud**; listening and speaking on **This computer** or the **Cloud**.

### Coral, on this computer

Coral comes with Reef: a daemon on `http://127.0.0.1:8098` that runs models with llama.cpp. It starts by itself the first time you chat. Once, build llama.cpp for your GPU and download a model:

```bash
reef coral setup        # CUDA for NVIDIA, Vulkan for AMD and Intel, or the CPU (several minutes)
reef coral tui          # Coral's terminal app: F3 lists the models that fit, with download and load
```

With no model chosen, Coral uses the one that's loaded, or the last one used. Coral can also chat through other services (Groq, OpenRouter, Anthropic, Ollama…): see `coral/README.md` → Providers. `reef coral status` shows what's loaded.

### Another server

Any OpenAI-compatible server on your computer: Ollama (`http://localhost:11434/v1`), LM Studio, a llama.cpp you run yourself. Set its endpoint under "This computer". With no model chosen, Coral uses the server's first one.

### In the cloud

Under "Cloud", set the endpoint and paste your API key. The key is saved to `~/.config/reef/keys/cloud`, readable only by you, and is never shown again (Forget the key removes it). It's passed to `curl` through a pipe, never on the command line. You can instead put the key in an environment variable and give its name (`GROQ_API_KEY` by default).

The defaults point at Groq: `openai/gpt-oss-120b` for chat, `whisper-large-v3-turbo` for listening and Orpheus for speaking. Change any of them.

## Chat in the Island

`Super + C` (until voice is set up), search's "Ask Coral…", or `reef coral ask "…"`. Your questions sit in bubbles on the right; replies stream in on the left in Markdown. Under a reply Coral may offer actions, like "Switch to Neutral". **They only run when you press them**, and "Offer actions" in Settings → Coral turns them off.

While Coral thinks or replies the Island shows it, and an unseen reply waits as a "Replied" activity.

## The Coral app

`Super + Shift + C`, "Coral" in search or the Dock, or `reef coral app`. `reef coral work ~/project` starts a session in a folder.

It's a workspace: your sessions grouped by project on the left, the conversation in the middle, and a pane on the right for what changed, the project's files and a terminal.

- **The prompt box.** The project is on its top edge: press it to choose one, or **No project** for a plain chat. **+** attaches files (images, for models that can see; PDFs; text and code), mentions a file, or lists commands. Under it are the **mode**, the **model**, and a ring that shows how full the context is.
- Type `/` for commands and skills, `@` to mention a file. Enter sends, Shift+Enter starts a new line. While Coral works you can type something else: it reads it at its next step.
- Sessions go on while you look at another one. A dot says which are working, waiting for you, or done.
- Edit a question to ask again from there; Copy or Ask again under a reply. A model's reasoning folds above its answer.

| Keys | |
|---|---|
| `Ctrl + N` | A new session in the same project |
| `Ctrl + K` | Search sessions |
| `Ctrl + B`, `Ctrl + J` | The sidebar, the side pane |
| `Ctrl + 1` … `9` | The first nine sessions |
| `Escape` | Close a menu, the search or a page; stop Coral |

Conversations are shared between the app, the Island and voice mode, and saved in `~/.local/share/reef/coral/chats.json`.

## Working in a project

In a project Coral reads, searches, edits and runs commands. What it does shows as a line each; press one to see the change or the output.

### Modes

| Mode | |
|---|---|
| **Plan** | Looks and plans. It can't change anything |
| **Build** | Works in the project. Asks before each edit and command, except ones that only look (Settings can let edits through) |
| **Auto** | Goes on by itself. Nothing inside the sandbox asks; leaving it does |
| **Allow everything** | Never asks, not even before using the screen, pointer and keyboard. Use it only while you're watching |

When Coral asks, **Always** covers that kind of thing for the session (it says what: "Always allow git commit"), **Always, everywhere** keeps it as a rule, and you can type what to do instead.

### The sandbox

Commands run in a sandbox (bubblewrap): they can read your computer but only change the project, with no network, and without your keys, your desktop, or the profiles of Firefox, Chrome, Chromium and Brave. Other browsers (Zen, LibreWolf, Vivaldi…) and Flatpak apps' data aren't hidden yet. A command that needs more asks to run outside. Settings → Coral → Agent can give it the network, or turn it off (then every command asks).

### The web

Coral searches the web and reads pages when it needs something recent or isn't sure, and links the pages it used. It searches with DuckDuckGo, with no account or key; Settings → Coral → Agent takes the address of your own SearXNG instead, or turns the web off.

- The model stays on your computer, but what it searches for and the pages it opens don't: those sites see them.
- It opens addresses you wrote, a search found or a page links to. One it made up itself asks first, and so does anything on your computer or network (such as `localhost:3000`). **Allow everything** doesn't ask, so Build or Auto is the better choice for work on the web. A rule like `fetch(https://docs.python.org/*)` allows a site for good.
- It reads text and PDFs. Pages that only work with scripts, a sign-in or a check for people can't be read.

### Undo

The project is recorded before Coral changes it, in a place of Coral's own: your git repository isn't touched, and it works without one. The side pane's **Changes** shows every file that's different since the session began. Undo the last turn, go back to an earlier one, put one file back, or redo. It's kept for 14 days. In your home folder and in very large folders only the files Coral edits can be put back.

### Checking

After changes Coral runs the project's tests or build, and fixes what fails. It finds the command by itself (npm, Cargo, Go, pytest, make…); to choose it, write `.coral/config.json` in the project:

```json
{"verify": "npm test"}
```

### Instructions

Coral reads `AGENTS.md` (or `CORAL.md`, `CLAUDE.md`) from the project and the folders above it, up to the repository's top. `/init` writes one.

## Extensions

Everything Coral can use is a plain file. **Extensions** in the app lists them, and **Make one with Coral** writes one for you. They go in `~/.config/coral` for every project, or in a project's `.coral` folder.

| | Where | |
|---|---|---|
| **Skills** | `skills/<name>/SKILL.md` | Instructions (and scripts) for one kind of task, loaded only when a task fits their description |
| **Commands** | `commands/<name>.md` | A saved prompt you run as `/<name>`; `$ARGUMENTS` is what you type after it. Coral has `/review`, `/test`, `/commit`, `/init` and `/explain` |
| **Subagents** | `agents/<name>.md` | A role with its own context, tools and model. Coral has an explorer and a reviewer |
| **Rules** | `rules/<name>.md` | Instructions for certain files, given when Coral touches one |
| **Hooks** | `hooks.json` | Your scripts, run on events |
| **MCP servers** | `mcp.json` | Tools from outside: GitHub, a browser, a database |
| **Permissions** | `permissions.json` | What's allowed, asked or never done |

Each Markdown file starts with a few lines about it:

```markdown
---
description: Publish a new version
mode: build
---
Update the changelog, tag the version and… $ARGUMENTS
```

- A command may have `mode` (it can only lower the freedom there is) and `agent`, a subagent that does it. A subagent has `tools` (`[read, search, edit, shell, web_search, fetch]`), `mode: plan` if it only looks, `steps` and `model`. A rule has `paths` (`["*.py", "docs/**"]`); without them it always applies.
- **Hooks**: `{"after_edit": [{"match": "edit(*.py)", "command": "ruff format \"$CORAL_FILE\""}]}`. The events are `session_start`, `prompt`, `before_tool` (exit 2 stops it, and what it writes to stderr is the reason), `after_tool`, `after_edit`, `stop` (exit 2 sends Coral on) and `session_end`. A hook gets the event as JSON on its input.
- **Permission rules** look like `shell(npm test)`, `shell(git push*)`, `edit(docs/**)`, `read(.env)`, `fetch(https://docs.python.org/*)` or `mcp__github__*`; `outside(…)` is for commands that leave the sandbox. Never comes before Ask, and Ask before Allow. Your keys (`~/.ssh`, `~/.gnupg`…) are never read, whatever the rules.
- **MCP servers** use the same file as Claude Code; a project's `.mcp.json` counts too. `"tools": ["a", "b"]` keeps only some of a server's tools, which a small model is better off with.

```json
{"mcpServers": {
  "fs":  {"command": "npx", "args": ["-y", "@modelcontextprotocol/server-filesystem", "/home/me/code"]},
  "web": {"url": "http://localhost:3000/mcp"}
}}
```

**A project's own** hooks, MCP servers, check and allow rules could run anything on your computer, so they're off until you press **Trust it**, and again whenever they change.

**Plugins** bring several of these in one folder. Paste a git address (or choose a folder or an archive) in Extensions → Plugins, see what it brings, and install it. Plugins made for Claude Code mostly work.

**Memory** is facts and preferences Coral keeps between sessions, everywhere or for one project. Tell it to remember something, or use `/remember`. Extensions → Memory shows them all, and you can delete any.

## Scheduled runs

**Scheduled** in the app has Coral work by itself: say what, when (`daily 03:00`, `weekdays 9:00`, `mon,thu 18:30`, `every 30min`) and where, and whether it may change the folder. It runs even with the app closed, and a missed run happens at your next login. A notification says how it went. Nobody is there to ask, so what would ask is refused: add a permission rule for what it needs. The same page lists what Coral did lately.

From a script or CI:

```bash
coral run "fix the failing test" --cwd ~/project        # exits with 0 when it's done and no check failed
git diff | coral run --stdin --mode plan "review this"
coral schedule add --at "daily 03:00" --cwd ~/project "update the dependencies and run the tests"
```

## Models

- **Models** in the app: the catalog with what fits your GPU and RAM, how fast each one runs here (measured once you've used it), and the quants to pick from. Download, Load, Unload or delete with one button.
- A downloaded model's **tune** button opens its settings: **Context** (with where it fits and how fast it runs at that size), **Thinking**, **Creativity** (the temperature), **Memory for the context** (the KV cache: Exact, Balanced or Small), **Longest reply**, **Tool calls**, **Chat template** and extra llama-server options. The ones about loading apply when the model loads again (**Reload now** while it's loaded). The model menu under the prompt box has **Thinking** and **Model settings…**, also for cloud models.
- **Tool calls**: when a model loads, Coral checks that its chat template really carries tools. If it doesn't, Coral writes them into the prompt instead, so the model can still work.
- **Images**: a model that can see comes with its mmproj (the part that reads images). Coral also fetches it for vision models you downloaded before; reload the model once it's there. `"mmproj": false` in `~/.config/coral/config.json` turns this off.
- **Models for each task** (Settings → Coral): another model for working in projects, searching, reviewing or summing up, from this computer or a **provider** you add there (Groq, OpenRouter, OpenAI, Anthropic, Ollama, or any OpenAI-compatible address). Two models on this computer take turns in memory, which is slow; a small cloud one for searching goes well with a big local one.
- **Dashboard**: how fast the loaded model writes and reads, how full the context is, how much of it sits on the GPU and in RAM, and the GPU's load and heat.

To compare models, quants or prompts on twelve small tasks:

```bash
coral eval --model olmo-3-7b-think@Q4_K_M --model groq/openai/gpt-oss-20b --repeat 3
coral eval --results
```

## Images

**Images** in the app makes pictures with ComfyUI on your computer (**Set up** installs it, about 7 GB). Describe one in the box at the bottom and press Enter; the workflow is on the box's edge, and the size, how many, the steps and the seed are under it. **Improve with Coral** rewrites the prompt.

Your pictures are a carousel: turn it with the wheel, a drag or the arrow keys, and press one to see it fullscreen (the wheel zooms, Left and Right go through them). From there set it as your wallpaper, open it in Photos or move it to the trash. Coral can also make pictures in a chat.

**To change a picture**, add it with the button in the prompt box, or right-click one and choose **Change this picture**, and say what to change ("replace the turtle with a yellow submarine, keep everything else"). The result is a new file, and the original stays as it is. In a chat, attach the picture or mention it with `@`. This uses **Ideogram 4.6 Edit**, which has the models of Ideogram 4.6 and one more (0.84 GB). Coral can't download Ideogram's own two, since they need a Hugging Face account: get them from [Ideogram-4.6-dev-Comfy](https://huggingface.co/ideogram-ai/Ideogram-4.6-dev-Comfy) and put `ideogram_4.6_int8_convrot.safetensors` in ComfyUI's `models/diffusion_models` and `qwen3vl_8b_ideogram_4.6_magic_prompt_lora_bf16.safetensors` in `models/loras`. It takes PNG, JPEG and WebP, and pictures over 2 megapixels come out at about 2. What you didn't ask to change is put back from the original. One change at a time works best.

To work in ComfyUI's own editor, start it by itself:

```bash
coral image run
```

It opens in your browser and stays until Ctrl+C (**Open ComfyUI**, in Workflows & models, starts it too, but that one stops when Coral hasn't used it for a while). It has Coral's models, and Coral makes its pictures with it while it runs. `--port 8200` uses another port, `--no-browser` only starts it, and what comes after `--` goes to ComfyUI (`coral image run -- --lowvram`).

**The workflows are the same in both.** Coral's are in the editor's Workflows list, Reef's in the folder **Reef**, and what you save there is in Coral a moment later. Changing, renaming or deleting one does the same in the other; a Reef one you delete comes back as Reef made it. This happens while ComfyUI runs. If you changed one in both since the last time, the editor's stays. A workflow with subgraphs shows in Coral but can't run from it: in ComfyUI, use Workflow → Export (API) and import that. Settings → Coral → Images → Share workflows with ComfyUI's editor turns it off.

## Using the computer

Settings → Coral → Use the computer, off by default. In any conversation Coral can then look at the screen and use the pointer and keyboard: take a screenshot, click, drag, scroll, type and press keys, list and focus windows. It asks before every step, even in Auto (Allow everything doesn't), showing what it will do ("click at 640, 360", "type: …"); **Allow this for the conversation** stops the asking for that one kind of step. Clicks need `ydotoold`, which Coral starts when it first clicks (`systemctl --user enable --now ydotool` keeps it running). Screenshots go to the model you chose, so with a cloud model they leave this computer. A model that can see images is needed for screenshots; any model can use the window list and the keyboard.

**While Coral is in control** the screen's edges wave and a small black island says what it's doing ("Clicking in Firefox", "Typing: …"), with **Stop**. `Super + Shift + Escape` stops it at once from anywhere: what it's doing is cut short and anything waiting is refused. When it asks, the question waits on the island too (Don't, Always, Allow), so you needn't switch to Coral. The island and the waves are hidden for the moment each screenshot is taken, so Coral never sees them. Settings → Coral turns the sign and asking on the island off, and puts the island at the top or bottom.

## Dictation

Hold `Super + K` and speak: when you let go, what you said is typed where you were (any app). Tap it instead to keep listening until you tap it again or press Done. `Super + Shift + K` cancels. While it listens, the screen's edges glow and wave in your shell's colors, louder as you speak, and a small black island shows the words so far, the language, and Pause, Cancel and Done.

It listens the way Coral does (Settings → Coral → Listening). **Tidy up with Coral** has Coral's model fix the punctuation and drop the "um"s before it's typed. The waves' colors (the shell's, the wallpaper's or one), thickness, waviness and speed are in Settings → Coral → Edge waves; the same waves show while Coral's voice mode listens and speaks.

## Coral's logo

Coral's logo opens and closes on its own, moves faster while Coral works and follows the voice in voice mode. Settings → Coral → **Coral's logo** sets its colors (Rainbow, Coral or the shell's) and when it moves (always, only while Coral works, or never). Reduce motion and Performance mode keep it still.

## Voice mode

`Super + C`, the Coral tile in the control center, or `reef coral voice`. The Island turns into the Pearl, which pulses as you speak and as Coral answers. Coral stops listening after a pause, writes down what you said, answers, and reads the reply aloud in a voice for the language you used. It then listens a few seconds longer for a follow-up before folding back into the Island.

**Type instead** switches to the chat; **Stop** or Escape cancels.

### Voice on this computer

Coral sets this up by itself: the first time its daemon starts, it builds whisper.cpp for your graphics card, installs piper, and downloads a whisper model (large-v3-turbo), a tiny one for the wake word, and an English and a Spanish voice, all in `~/.local/share/coral` (about 1 GB, no root needed). `coral setup voice` does the same by hand, and fills in anything that's missing.

To use other models, put them in `~/.local/share/coral/voice` (the older `~/.local/share/reef/voice` still works):

- **Whisper**: any `ggml-*.bin` model, for example `ggml-base.bin` from the whisper.cpp project.
- **Piper**: one or more voices, each a `<lang>_<REGION>-<name>-<quality>.onnx` file with its `.onnx.json`, for example `en_US-lessac-medium.onnx`. Add a voice per language you speak.

Settings → Coral lists anything missing; **Look again** checks after you add files. Nothing leaves your computer.

### Voice in the cloud

Set Listening and Speaking to **Cloud**. Your recording and the reply's text go to the cloud service only. Languages the cloud voice doesn't speak fall back to piper.

## The wake word

Say **"Hey Coral"** (or "Oye Coral", "OK Coral", "Hola Coral") to start voice mode hands-free. Anything you say after it in the same breath is the request.

It's **off by default**: turn it on in Settings → Coral → Wake word. It listens on this computer with whisper's tiny model, or in the cloud (each short burst of speech is sent there; Settings says so). It never listens while the screen is locked.

## Privacy

- With everything set to **This computer**, nothing Coral hears or says leaves your machine.
- With a part set to **Cloud**, only that part's data goes to the service you configured, and nowhere else.
- What Coral's agent did is logged on this computer for 30 days (`coral runs`; Settings → Coral → Keep logs). What it remembers is in `~/.local/share/coral/memory`.
