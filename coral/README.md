# Coral — Reef's local AI

Coral is the AI framework under Reef: it runs local LLMs on **one consumer GPU plus system RAM**,
and Reef's Coral app, a terminal app and a command line all sit on it. It started as a copy of
Nox (a separate local-AI forge), renamed; Nox itself is untouched and keeps its own folders, so
both can be installed side by side.

It reads the GPU it finds: NVIDIA through NVML (llama.cpp built with CUDA), AMD and Intel
through the kernel's DRM files (built with Vulkan), or the CPU alone. Threads and memory
bandwidth are sized for the machine unless set in the config. With Reef installed, the terminal app takes Reef's colors
(set `CORAL_THEME=coral` for Coral's own).

* **Engine:** llama.cpp `llama-server` built from source for your GPU (CUDA or Vulkan) or CPU.
  It uses `--fit` to fill free VRAM exactly, offloads MoE experts to RAM, enables flash-attention, uses a q8_0 KV cache and one thread per physical core.
* **TUI:** Textual with three tabs.

| Tab | What you get |
|---|---|
| **F1 · Dashboard** | Live GPU util, VRAM, power, temp and clocks, with sparklines. CPU per-thread load, RAM and swap, and how the model's weights split between GPU and RAM. Engine state and offload log, decode and prefill tok/s, context fill, library and downloads, and the best picks for your rig. |
| **F2 · Chat / Code** | The agent: read, search, edit and shell, in a sandbox, with undo, checks after changes, skills, subagents, memory and **MCP servers**. Modes `plan`, `build`, `auto` and `all`, diff previews when it asks, files with `@file`, project instructions from `AGENTS.md`, and slash commands (`/help`). See The agent. |
| **F3 · Models** | A curated catalog of **46 models**: MoE 70–130B, MoE 15–40B and dense 5–16B. Each has an intelligence score and a coding score, plus a fit verdict and speed estimate for *your* hardware at each quant. Download, load or delete with one key. |

## Install

From a Reef checkout (Reef's installer will do this for you once Coral ships with it):

```bash
cd coral
uv venv && uv pip install -e .
.venv/bin/coral setup        # clones + builds llama.cpp with CUDA (~10 min, once)
.venv/bin/coral              # launch the TUI
```

To put `coral` on your PATH, use `uv tool install -e .`. To update llama.cpp, run `coral setup --update`.

## CLI

```text
coral                       TUI
coral setup [--backend B]   build llama.cpp for this machine: cuda (NVIDIA), vulkan (AMD, Intel) or cpu
coral ls                    catalog with the recommended quant, fit and tok/s for this machine
coral pull <key> [quant]    download (resumable, split-GGUF aware). HF_TOKEN is honoured
coral serve [key [quant]]   the daemon: http://127.0.0.1:8098 (systemd/coral.service runs it)
coral run "<task>"          work on something with nobody there: --cwd, --mode, --model, --json, --yes, --stdin
coral schedule add --at "daily 03:00" --cwd ~/project "<task>"      also ls, on, off, run, log, rm
coral image run              ComfyUI by itself, with its editor and Coral's workflows: --port, --no-browser, -- ComfyUI's options
coral eval [--model m@quant]… [--system file] [--repeat n]          compare on small tasks; --results, --tasks
coral runs [id]             what past runs did
coral plugin|mcp|memory     ls, add, rm (plugins also on, off)
coral extras                the commands, skills, subagents, rules, hooks and check of this folder
coral trust [--no]          let this folder's own hooks, MCP servers, check and allow rules run
coral template              whether the loaded model's chat template carries tools
coral listen <file>         write a recording down (whisper.cpp or a provider)
coral say "<text>"          say it (piper or a provider); --out file.wav keeps it
```

## The daemon

`coral serve` is what Reef (and any OpenAI client) talks to. It runs llama-server behind it on
8099 and loads models on demand.

| | |
|---|---|
| `GET /v1/models` | downloaded local models, and `provider/model` for each provider |
| `POST /v1/chat/completions` | `"model": "<catalog key>"` loads it if needed; `"provider/model"` goes to that provider; `""` or `"default"` uses what's loaded |
| `GET /coral/status` | engine and hardware |
| `GET /coral/catalog` | the catalog with downloaded quants and the best quant's fit and speed here |
| `POST /coral/load`, `/coral/unload` | `{model, quant?, ctx?}` |
| `GET`/`POST /coral/downloads`, `POST /coral/downloads/<id>` | list, queue `{model, quant?}`, `{action: pause\|resume\|cancel}` |
| `POST /coral/delete` | `{model, quant}` |
| `GET /coral/providers` | providers, without their keys |
| `GET /coral/voice`, `POST /coral/listen`, `/coral/speak` | voice: what's installed, `{path}` → `{text, language}`, `{text}` → a WAV path |
| `POST /v1/audio/transcriptions`, `/v1/audio/speech` | the same voice, OpenAI's way |
| `GET /coral/mcp` | the configured MCP servers, without their env or headers |
| `POST /coral/agent`, `…/<id>/send`, `/steer`, `/answer`, `/set`, `/stop`, `/compact`, `/close` | agent sessions; `send` streams events, what asks waits for `answer` (`coral/sessions.py`) |
| `GET …/<id>/changes`, `POST …/diff`, `/undo`, `/redo`, `/revert` | what changed in the folder, and taking it back |
| `/coral/extras`, `/trust`, `/memory`, `/permissions`, `/plugins`, `/mcp`, `/providers`, `/agent-settings`, `/jobs`, `/runs`, `/files`, `/file`, `/find`, `/run` | the workspace around them (`coral/api.py`) |

The status carries the last answer's speeds (decode and prompt tok/s, how much of the
context it used) and where the loaded weights sit (GPU and RAM, layers on the GPU); each
quant in the catalog has its fit and speed, measured once you've used it.

It listens on 127.0.0.1 only and refuses requests that carry a browser `Origin` or another
`Host`, so web pages can't drive it. The agent and everything in the last two rows also want the
`X-Coral-Token` header, the line in `~/.config/coral/token` (`curl -H @~/.config/coral/token …`).

## The agent

`coral/agent.py`, the same one in the app, the terminal, `coral run` and `coral eval`. The user guide
(`docs/site/coral.md`) says how to use it and how to write skills, commands, subagents, rules, hooks
and plugins; `docs/ARCHITECTURE.md` → Coral's agent says how it works and why.

**Tests**: `python3 -m unittest discover -s coral/tests -t coral` (a scripted model stands in for a
real one). **Evals**: `coral eval` runs the tasks in `coral/evals/` with the real thing and says how many
passed, the steps, the failed and repaired calls, how much of the prompt came from the cache, and the
speed. A task is a JSON file: `files` to make, what to `ask`, and a `check` command or an `answer` pattern.

## Voice

Listening is whisper.cpp (`whisper-cli`), speaking is piper (`piper-tts`), with models in
`~/.local/share/coral/voice` (or Reef's `~/.local/share/reef/voice`): `ggml-*.bin` for whisper,
`<lang>_<REGION>-<name>-<quality>.onnx` (with its `.onnx.json`) for piper, one voice per
language. Set `listen` or `speech` to a provider's name to use its audio API instead (Groq's
`whisper-large-v3-turbo`, for one); a provider that fails to speak falls back to piper.

## Providers

Local llama.cpp is one provider; others are any OpenAI-compatible API, named in `providers`
in `~/.config/coral/config.json`. Presets: `openai`, `anthropic`, `groq`, `openrouter`, `ollama`.

```json
{"providers": [
  {"preset": "groq"},
  {"name": "claude", "preset": "anthropic", "key_env": "ANTHROPIC_API_KEY"},
  {"name": "lab", "base_url": "http://10.0.0.5:8080/v1", "key": "", "ctx": 32768}
 ],
 "task_models": {"search": "groq/openai/gpt-oss-20b"}}
```

`ctx` is how much context to count on there (else `cloud_ctx`). `task_models` gives a kind of work a
model of its own: `code` (working in a folder), `search` (the explorer), `review` (the reviewer),
`summary` (summing up).

Keys come from the preset's environment variable (`GROQ_API_KEY`…), `key_env`, or `key`. In
the TUI, `/providers` lists them and `/model groq/llama-3.3-70b-versatile` chats through one.

## How fit and speed are estimated

Token generation is memory-bandwidth bound. Every generated token reads the *active* weights once.
Coral places attention and shared weights plus as many experts as fit on the GPU, keeps the remaining experts in RAM, and then estimates speed:

`tok/s ≈ 1 / (overhead + GPU bytes / 760 GB/s + RAM bytes / 45 GB/s)` (with efficiency factors).

Each quant gets one of four fit verdicts:

* **● GPU:** everything is in VRAM. This is fastest.
* **◐ Hybrid:** the model fits in VRAM + RAM. This is the sweet spot for MoE models.
* **◔ Tight:** the model is slightly over budget and llama.cpp mmap pages part of it from the NVMe. It works but is slower.
* **○ Disk:** the model is far over budget and will run at well under 1 tok/s. These are listed so you can see where the line is.

Once you chat with a model, the **measured** tok/s replaces the estimate. Measured values are saved in `~/.local/share/coral/measured.json`.

The intelligence and coding scores are **Coral's estimates** (0–100), based on each model's published benchmarks, size and release date.
They are for ranking only; they are not an official leaderboard. The intelligence score is adjusted for the quant you select.

## Config

`~/.config/coral/config.json` is created on first save. Useful keys:

| key | default | |
|---|---|---|
| `ctx` | 32768 | context for new loads (or `/ctx 65536` in chat) |
| `kv_quant` | q8_0 | `f16`, `q8_0`, `q4_0` |
| `vram_reserve_mb` | 900 | VRAM left for your desktop |
| `ram_reserve_gb` | 5 | RAM left for the OS |
| `ram_bandwidth_gbs` | 0 (45) | set ~60 if you have DDR5 |
| `gpu_bandwidth_gbs` | 0 (measured) | the GPU's memory bandwidth |
| `threads` / `batch_threads` | 0 (cores) | generation / batch threads |
| `backend` | "" (detected) | `cuda`, `vulkan` or `cpu` |
| `daemon_port` | 8098 | `coral serve` |
| `providers` | [] | see Providers |
| `vision` | false | also download/load the `mmproj` for image input |
| `extra_args` | "" | appended to llama-server, e.g. `--spec-type ngram-mod` |
| `permission_mode` | build | `plan` (only looks), `build` (edits and commands ask), `auto` (nothing in the sandbox asks) or `all` (nothing asks) |
| `ask_edits` | true | in `build`, ask before each edit |
| `sandbox`, `sandbox_network`, `sandbox_write` | true, false, [] | run commands in bubblewrap; with the network; other folders they may change |
| `checkpoints` | true | undo |
| `verify`, `verify_rounds` | auto, 3 | run the folder's tests or build after changes (`off`), and how often what fails goes back |
| `max_tool_rounds` | 40 | steps in a turn |
| `tool_output`, `compact_at` | 8000, 0.75 | characters of a tool's output the model gets; how full the context gets before older turns are summed up |
| `web`, `web_searxng` | true, "" | search the web and read pages; a SearXNG's address to search with instead of DuckDuckGo |
| `extra_tools` | [] | `todo` (a visible plan) |
| `memory`, `subagents`, `skills_off`, `logs` | true, true, [], true | |
| `task_models`, `cloud_ctx` | {}, 64000 | see Providers |
| `prompt_cache_mb` | 1024 | RAM llama-server keeps read prompts in |
| `chat_template` | "" | instead of the models' own: a .jinja file or a name llama.cpp knows |
| `voice_dir` | "" | whisper models and piper voices (`~/.local/share/coral/voice`) |
| `auto_setup` | true | at start, the daemon sets up what's missing: whisper.cpp, piper and their models (`coral setup voice`) |
| `listen` / `speech` | local | `local` or a provider's name |
| `listen_model`, `speech_model`, `speech_voice` | Groq's | the provider's models and voice |
| `speech_languages` | ["en"] | what the provider's voice speaks (others use piper) |

MCP servers use the same format as Claude Code. Coral reads them from `~/.config/coral/mcp.json`, from plugins, and from `.mcp.json` in the working folder once it's trusted. `"tools": ["a"]` keeps only some of a server's:

```json
{"mcpServers": {
  "fs":   {"command": "npx", "args": ["-y", "@modelcontextprotocol/server-filesystem", "/home/me/code"]},
  "web":  {"url": "http://localhost:3000/mcp"}
}}
```

## Files

```text
coral/app.py       TUI (dashboard, chat, models)       coral/agent.py    the agent's loop
coral/catalog.py   46 curated models                    coral/tools.py    read, search, edit, shell
coral/toolcall.py  calls repaired and checked           coral/template.py does the template carry tools
coral/context.py   the context budget                   coral/prompt.py   the system prompt
coral/permissions.py modes and rules                    coral/sandbox.py  bubblewrap
coral/checkpoints.py undo                               coral/verify.py   tests or build after changes
coral/extras.py    skills, commands, agents, rules      coral/hooks.py, plugins.py, memory.py
coral/runlog.py    logs                                 coral/evals.py    coral eval (evals/: the tasks)
coral/imgshare.py  workflows, both ways with ComfyUI    coral/imgrun.py   coral image run
coral/headless.py  coral run                            coral/schedule.py systemd timers
coral/api.py       the daemon's workspace endpoints     tests/            unit tests, a scripted model
coral/planner.py   fit / quant / tok/s estimator        coral/mcp.py      MCP client
coral/server.py    llama-server launcher                coral/download.py HF downloader
coral/hardware.py  GPU (NVML, sysfs), CPU, backend      coral/ui.py       coral theme + bars
coral/daemon.py    `coral serve` HTTP API               coral/providers.py local + OpenAI-compatible
coral/sessions.py  agent sessions over the daemon       coral/voice.py    whisper.cpp, piper, providers
systemd/coral.service  user unit for the daemon
```

Models live in `~/.local/share/coral/models/`, and llama.cpp is in `~/.local/share/coral/llama.cpp/`.
