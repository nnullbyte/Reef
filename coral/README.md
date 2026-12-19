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
| **F2 · Chat / Code** | A streaming agent with tools: read, write and edit files, glob, grep, bash, web fetch and a todo list. It connects to **MCP servers** over stdio and HTTP, asks permission before edits and shell commands (`ask`, `edits` or `yolo` mode), shows diff previews, attaches files with `@file`, reads `CORAL.md`/`AGENTS.md`/`CLAUDE.md` project memory, and compacts the context automatically. It also has slash commands. |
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
| `POST /coral/agent`, `…/<id>/send`, `/answer`, `/set`, `/stop`, `/close` | agent sessions: tools and MCP in a folder; `send` streams events, an edit or a command waits for `answer` |

The status carries the last answer's speeds (decode and prompt tok/s, how much of the
context it used) and where the loaded weights sit (GPU and RAM, layers on the GPU); each
quant in the catalog has its fit and speed, measured once you've used it.

It listens on 127.0.0.1 only and refuses requests that carry a browser `Origin` or another
`Host`, so web pages can't drive it.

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
  {"name": "lab", "base_url": "http://10.0.0.5:8080/v1", "key": ""}
]}
```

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
| `permission_mode` | ask | `ask`, `edits`, `yolo`, or `all` (yolo plus the computer and image workflows: nothing asks) |
| `voice_dir` | "" | whisper models and piper voices (`~/.local/share/coral/voice`) |
| `auto_setup` | true | at start, the daemon sets up what's missing: whisper.cpp, piper and their models (`coral setup voice`) |
| `listen` / `speech` | local | `local` or a provider's name |
| `listen_model`, `speech_model`, `speech_voice` | Groq's | the provider's models and voice |
| `speech_languages` | ["en"] | what the provider's voice speaks (others use piper) |

MCP servers use the same format as Claude Code. Coral reads them from `~/.config/coral/mcp.json` and from `./.mcp.json` in the working folder:

```json
{"mcpServers": {
  "fs":   {"command": "npx", "args": ["-y", "@modelcontextprotocol/server-filesystem", "/home/me/code"]},
  "web":  {"url": "http://localhost:3000/mcp"}
}}
```

## Files

```text
coral/app.py       TUI (dashboard, chat, models)       coral/agent.py    agent loop + compaction
coral/catalog.py   46 curated models                    coral/tools.py    built-in tools
coral/planner.py   fit / quant / tok/s estimator        coral/mcp.py      MCP client
coral/server.py    llama-server launcher                coral/download.py HF downloader
coral/hardware.py  GPU (NVML, sysfs), CPU, backend      coral/ui.py       coral theme + bars
coral/daemon.py    `coral serve` HTTP API               coral/providers.py local + OpenAI-compatible
coral/sessions.py  agent sessions over the daemon       coral/voice.py    whisper.cpp, piper, providers
systemd/coral.service  user unit for the daemon
```

Models live in `~/.local/share/coral/models/`, and llama.cpp is in `~/.local/share/coral/llama.cpp/`.
