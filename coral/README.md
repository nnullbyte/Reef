# Coral — Reef's local AI

Coral is the AI framework under Reef: it runs local LLMs on **one consumer GPU plus system RAM**,
and Reef's Coral app, a terminal app and a command line all sit on it. It started as a copy of
Nox (a separate local-AI forge), renamed; Nox itself is untouched and keeps its own folders, so
both can be installed side by side.

It is tuned for an **RTX 3080 10 GB · 32 GB RAM · i5‑12400** for now (other GPUs come with
Phase 2 of `docs/PLAN-additions.md`). With Reef installed, the terminal app takes Reef's colors
(set `CORAL_THEME=coral` for Coral's own).

* **Engine:** llama.cpp `llama-server` built from source with CUDA for your GPU (sm_86).
  It uses `--fit` to fill free VRAM exactly, offloads MoE experts to RAM, enables flash-attention, uses a q8_0 KV cache and runs 6 P-core threads.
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
coral ls                    catalog with the recommended quant, fit and tok/s for this machine
coral pull <key> [quant]    download (resumable, split-GGUF aware). HF_TOKEN is honoured
coral serve <key> [quant]   headless OpenAI-compatible server at http://127.0.0.1:8099/v1
```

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
| `ram_bandwidth_gbs` | 45 | set ~60 if you have DDR5 |
| `vision` | false | also download/load the `mmproj` for image input |
| `extra_args` | "" | appended to llama-server, e.g. `--spec-type ngram-mod` |
| `permission_mode` | ask | `ask`, `edits` or `yolo` |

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
coral/hardware.py  NVML + psutil telemetry              coral/ui.py       coral theme + bars
```

Models live in `~/.local/share/coral/models/`, and llama.cpp is in `~/.local/share/coral/llama.cpp/`.
