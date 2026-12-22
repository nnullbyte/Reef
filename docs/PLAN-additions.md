# Plan: Additions and fixes after 1.5.0

Status: Projects 1 (Quick wins, **M20**), 2 (Music, **M21**), 3 (moving wallpapers, clock faces and depth, **M23**) and most of 4 (memory and Spanish, **M24**) are built, with Photos' video and formats as **M22**. Projects 5–7 and Project 4's leftovers are planning only; see **What's left** at the end. The next session starts from `docs/ADDITIONS-PROMPT.md`. Each project becomes its own roadmap milestone when it starts, and each phase lands as its own runnable change.

The wishlist is split into **seven projects**. Projects 1–5 are ordered from easiest to hardest and can mostly run in any order. Projects 6 (Coral framework, from Nox) and 7 (Mods and the Store) are large, separate efforts; 7's last phase depends on 6.

| # | Project | Items | Size |
|---|---|---|---|
| 1 | Quick wins | Disable Island · Rounded vs Squared · Search in the center · Notes preview/edit | Small (days) |
| 2 | Music | Visualizer colors from artwork · Music player app | Small–medium |
| 3 | Living wallpaper | Animated wallpapers · Clock widget styles + depth | Medium |
| 4 | Lighter and wider | Reduce RAM · Languages other than English | Medium (long tail) |
| 5 | First run | Introduction + walkthrough | Medium |
| 6 | **Coral framework** | Nox → Coral · Coral AI framework · TUI and CLI · TTS/STT + dictation overlay | Large |
| 7 | **Mods and the Store** | Reef SDK · mods · Store for mods, presets and wallpapers · Widget/Cay maker | Very large |

---

## Project 1: Quick wins

Four independent changes. Each is a setting, a doc update and a mockup check.

### 1.1 Disable the Island
- `Config.island.enabled` (per monitor through `Monitors`, like the bar's on/off).
- Built: per monitor already existed (Displays); `island.enabled` turns it off everywhere. With no monitor showing it, notifications come as toasts with **Show** (the control center). Activities and the Island's tabs simply aren't shown; the Spotlight cay keeps showing media. A floating home for the tabs can come later if it's missed.
- Settings → Bar & Island and edit mode's Island card get the switch.
- Done when: turning it off and on live leaves no window, no input-mask hole and no stray keybind error.

### 1.2 Rounded vs Squared
- Built: `look.shape` (Rounded / Squared). Squared caps every radius at `radius-squared` (4px): the generated radius and `*-radius` tokens, and every pill or circle through `Tokens.pill(size)`. The screen corners and fillets shrink to 4px with it rather than being removed, and the Pearl and M3E shapes keep their forms.
- Hyprland's `rounding` follows through `CompositorTheme`.
- Update DESIGN.md/SURFACES.md (the global "screen corners are rounded" rule becomes "rounded unless Squared").

### 1.3 Move Search to the center
- Built: `search.position` (From the bar / Center). Center reuses the floating panel, in the middle of the screen with the field on top. "From the bar" stays the default. Still to do: a mockup, `screens/SearchCenter.png`.

### 1.4 Notes: Preview vs Edit
- The editor already styles Markdown in place. Add a **Preview** mode that renders it read-only (`Text.MarkdownText`, or the existing styling with editing off), with checkboxes still clickable.
- Built: an eye/pencil button in the header and Ctrl+Shift+E (Ctrl+E is already inline code), rendered by `markdown.js` with the markers hidden. "Last used" is one remembered mode, not one per note. Setting: Notes → Open notes in (Edit / Preview / Last used).

---

## Project 2: Music

### 2.1 Visualizer colors from the artwork
- `Media` already has the artwork URL. Run the same quantizer `schemegen.js` uses on a small copy of it (an offscreen `Image` + `grabToImage`, or `Process` + ImageMagick if that's simpler) and expose `Media.artPalette` (3–5 colors, contrast-checked against the surface behind the visualizer).
- `Visualizer` uses the palette when `visualizer.colors = "artwork"` (options: Scheme / Artwork / Mono). Crossfade on track change through `Motion` effects springs.
- Built (M21) more simply: one color, not a palette. `Media.artAccent` is the art's main hue at a lightness made for the theme, and **Artwork** sits beside the existing colors (`visualizer.color`, the widget's Color).

### 2.2 Music player app
- Scope question first: **a player for local files**, or **a richer front end for whatever's already playing over MPRIS** (Spotify, browsers)? Recommendation: start as the MPRIS front end (no new dependency), add a local library second.
- Phase A, Now Playing app on `AppWindow`: large artwork, wavy progress, lyrics (the `Lyrics` service exists), queue if the player exposes it, the visualizer, artwork colors from 2.1.
- Phase B, local library: index `~/Music` with a small script (tags via `ffprobe`, already used by Photos), albums/artists/songs, playback through `mpv --input-ipc-server` controlled by a `services/MusicPlayer` that also publishes MPRIS (mpv's `mpris` script) so the Island and cays just work. mpv is a new dependency: ask before adding.
- `reef music`, desktop entry, search result, Settings → Apps → Music.
- Built (M21): Phase A, as the MPRIS front end, and Phase B, the local library: tags through ffprobe (not mutagen), playback through a detached mpv on its JSON IPC socket, published by mpv-mpris.

---

## Project 3: Living wallpaper

### 3.1 Animated wallpapers
- Video and animated images (`.mp4`, `.webm`, `.gif`) as the wallpaper.
- Built (M23) with QtMultimedia after all: it's installed now and plays inside Reef's own wallpaper surface, so no mpvpaper.
- The scheme comes from a still frame (`ffmpeg -ss 1 -frames:v 1`), cached next to the wallpaper.
- Pauses when a window covers the screen fully, on battery (Performance mode) and when the lock screen is up; the lock and login screens use the still frame.
- Settings → Look → Wallpaper accepts videos; edit mode's wallpaper switcher shows them with a play badge.

### 3.2 Clock widget styles and depth
- **Styles**: add 3–4 faces to the clock widget (e.g. stacked big numerals, analog, word clock, a thin outline style). Each is a file in `modules/home/clock/`; the widget's card picks one. Design them first (mockups in `design/mockups/parts/ClockStyles.png`).
- **Depth** (the clock tucked behind the subject of the photo): needs a subject mask of the wallpaper. Run a segmentation model once per wallpaper (e.g. `rembg`/U²-Net, or a small ONNX model), cache the mask PNG, and draw: wallpaper → clock → masked subject cut-out. Only when the subject overlaps the clock's area; the widget's card gets "Depth: Auto / Off".
- This needs a Python dependency (rembg/onnxruntime): ask first. If Project 6 lands first, it could run through Coral's local runtime instead.
- Animated wallpapers: depth is off (one mask doesn't fit a moving picture).

---

## Project 4: Lighter and wider

### 4.1 Reduce RAM
- Measure before changing: a script that starts Reef, records the `qs` process's RSS/PSS idle and after opening each surface, and writes a table. Keep it in `reef/dev/` so every release can be compared.
- Likely wins, in order:
  1. **Load on demand**: every app (Settings, Coral, Notes, Photos, Calendar, Weather, Clock, Dive, Task Manager) behind a `Loader` / `LazyLoader` that unloads after closing (with a short grace period).
  2. **Per-monitor duplication**: surfaces created per screen that only need to exist on the focused one.
  3. **Images**: `sourceSize` on every wallpaper/artwork/thumbnail `Image`, and no full-size wallpaper copies for blur (blur a downscaled copy).
  4. **Services that poll** while nothing shows them (SystemStats, Weather, Visualizer): pause when unseen.
- Target: set one after the first measurement (e.g. −30 % idle).
- **Done so far (M24):** `reef/scripts/measure-memory.py` (in `scripts/`, next to the other helpers). First measurement 545 MB PSS idle. Apps were already lazy and every cay costs under 1 MB, so 1–2 above weren't the cost: one render thread and GPU context per window was. The basic render loop (`//@ pragma DefaultEnv QSG_RENDER_LOOP=basic` in `shell.qml`) brings idle to 430 MB (−21 %), with smoother frames under load. A paused video wallpaper is unloaded (−80 MB while paused). `MALLOC_ARENA_MAX` didn't help. Still open: the ~70 MB not given back after opening every app once (mostly Qt's caches).

### 4.2 Languages
- **Before M24: no.** Reef was English only.
- Phase A: check the installed Quickshell for translation loading (`Qt.uiLanguage`, a `QTranslator` hook). If it has none, use a small `I18n` singleton that loads `reef/i18n/<lang>.json` and a `tr("…")` function, with English as the key.
- Phase B: wrap every user-facing string (thousands, across `modules/` and `settings/`). Do it area by area, with a CI check that flags new unwrapped strings.
- Phase C: plurals, dates/times through `Qt.locale()`, right-to-left layout check, and the first translation (Spanish is the obvious first one to test with).
- Settings → Language and region. The docs site stays English.
- **Done (M24):** the `I18n` singleton (JSON, live switching), Phase B by `scripts/i18n.py` wrap passes (~1,900 strings in place), Spanish complete for what's wrapped, Settings → Language. Left: strings built with `+` or templates (move to `I18n.tr("%1 windows", n)`), plurals, dates through `Qt.locale()`, the login screen, and a CI run of `i18n.py check`.

---

## Project 5: First run (Introduction and walkthrough)

Do this after Projects 1–4 so it shows the shell as it will stay.

- **Welcome** (first start, or `reef welcome`): a full-screen sequence on `AppWindow` styling: hello → pick a wallpaper and color (live) → Rounded or Squared → bar preset → Island on/off → Coral setup (link to Project 6) → done.
- **Walkthrough**: short coach marks that point at the real thing (the Island, the cays, Super for search, Super+Tab, edit mode), each dismissible, never more than one at a time. The global rule "menus contain no how-to text" stays: coach marks are their own surface and go away for good once seen.
- State in `Config.firstRun` (completed steps), "Show the introduction again" in Settings → About.
- Mockups first: `screens/Welcome.png`, `parts/CoachMark.png`.

---

## Project 6: Coral framework (Nox → Coral)

**Where things stand.** Reef already has Coral: OpenAI-compatible streaming chat (`services/Coral`), the Coral app, actions through IPC, and voice (`services/CoralVoice`: whisper.cpp/cloud STT, piper/cloud TTS, wake word in `CoralWake`). Nox (`~/Documents/ai/nox`, Python, ~2,900 lines, not under git) is a separate local-AI forge: llama.cpp builds and launch with VRAM/RAM fitting, a model catalog with fit and speed estimates, a downloader, an agent loop with tools and MCP, and a Textual TUI.

The goal is one framework, **Coral**, that Reef's UI, a TUI and a CLI all sit on.

**Nox itself is never touched.** `~/Documents/ai/nox` stays exactly as it is; Coral starts as a copy of it inside Reef and grows from there.

### Phase 0: Copy Nox into Reef
- Copy Nox's source (`nox/`, `pyproject.toml`, `README.md`; not `.venv` or `__pycache__`) into `coral/` at the top of the Reef repo, and commit it unchanged first, so the rebrand shows up as a clean diff.
- Coral is a Python package inside Reef; the QML shell talks to it over HTTP. `install.sh` and the PKGBUILD install it (with `uv`) alongside the shell.

### Phase 1: Rebrand (in the copy only)
- Package, module, CLI, config and data paths: `nox` → `coral` (`~/.config/coral`, `~/.local/share/coral`). Coral uses its own data folder; it doesn't read or move Nox's models or config, so both can live side by side (an optional "Import from Nox" can *copy* models later if wanted).
- Every place the name shows: the TUI title and ◆ mark, help text, slash commands, the README. `NOX.md` project memory becomes `CORAL.md` (still reading `AGENTS.md`/`CLAUDE.md`).
- TUI theme to Reef's colors (read the live scheme from Reef if present).

### Phase 2: Make it generic
- **Providers**: split "the engine" from "the model". Local llama.cpp (Nox's current path) becomes one provider next to any OpenAI-compatible endpoint and others (Anthropic, Ollama…). One config of named providers and models.
- **Hardware**: Nox is tuned for one CUDA GPU. Make the planner read the real GPU (NVIDIA via NVML; AMD/Intel via sysfs/Vulkan, with CPU-only as a fallback) and build llama.cpp with the matching backend.
- **Daemon**: `coral serve` becomes a long-running user service exposing one OpenAI-compatible API plus Coral's own endpoints (models, downloads, hardware, agent sessions, tools, voice). This is what Reef talks to.

### Phase 3: Reef on Coral
- `services/Coral` talks to the daemon instead of an endpoint directly (keep the plain OpenAI-compatible path for people without the daemon).
- Coral app gains Nox's features as pages: **Models** (catalog, fit verdicts, download/load/delete), **Dashboard** (GPU/RAM, tok/s, context fill), and **agent mode** (tools, MCP, permission prompts and diff previews in Reef's style).
- Ship the TUI and CLI with Reef: `coral` on PATH (installed by `install.sh`/PKGBUILD), and `reef coral …` forwarding to it.

### Phase 4: Voice in the framework
- Move STT/TTS out of `CoralVoice` into the daemon (whisper.cpp and piper as providers next to cloud ones), so TUI, CLI and Reef share them. `CoralVoice` becomes a thin client.
- **Dictation overlay**: a Super-key push-to-talk that shows a small Pearl-pulse overlay with the live transcript and types the result into the focused window. Typing into other apps needs `wtype` (or `ydotool`): new dependency, ask first. Settings → Coral → Dictation (key, language, auto-punctuation, cleanup by the model on/off).

Done when: one Coral install serves the Coral app, the Island chat, the TUI, the CLI and voice; Nox's features all still work under the new name, and Nox in `~/Documents/ai/nox` is unchanged.

---

## Project 7: Mods and the Store

**An honest constraint up front.** QML can't be sandboxed: any QML file can start a `Process`. So "safe" mods come from a combination of a narrow SDK, declared permissions, automated checks, human review and signatures, not from isolation. The plan is built around that.

### Phase 1: Extension points and the Reef SDK
- Decide what a mod may add or replace, starting small: **home widgets**, **cays**, **control-center tiles**, **lock-screen faces**, **apps** (on `AppWindow`), later **bars** and **Island tabs**.
- Each extension point gets a stable interface (a base component with the properties the shell gives it and the signals it may send) under `reef/sdk/`, versioned (`sdk: 1`).
- The SDK exposes theme, Motion, Config (the mod's own section only) and read-only services. Anything system-level (Process, file writes outside the mod's folder, network) is only through SDK calls that check the mod's declared permissions.
- Docs: `docs/SDK.md` and a template mod.

### Phase 2: Mods locally (no store yet)
- A mod is a folder with `mod.json` (id, name, version, author, SDK version, extension points, permissions) and its QML/assets.
- Installed to `~/.local/share/reef/mods/<id>/`; nothing outside that folder and the mod's own config section changes, so uninstalling removes it completely.
- `services/Mods`: discover, enable/disable, load through `Loader`s at the extension points, and **catch failures** (a mod that errors is disabled and named in a toast). A **safe mode** (`reef --safe` / a key held at start) starts with no mods.
- Settings → Mods; edit mode shows mod widgets/cays alongside built-in ones.

### Phase 3: Presets and wallpapers store (built)
- Presets (`services/Presets` already exists) and wallpapers carry no code, so they're the safe first content.
- **Hosting (decided: free, on GitHub).** A public `reef-store` repo is the catalog: one folder per item (`store.json` manifest: id, kind `preset | wallpaper | mod`, name, author, version, sdk, permissions, files, sha256) and a generated `index.json` that Reef downloads. Large files (wallpapers, videos) are **GitHub Releases** assets (up to 2 GB a file, free downloads); the repo stays small (files under 100 MB, the repo under ~1 GB). `index.json` and small files are served through **jsDelivr** (`cdn.jsdelivr.net/gh/<owner>/reef-store@<tag>/…`) for speed. A browsable page is **GitHub Pages** from the same repo. Submissions are **pull requests**; a **GitHub Actions** workflow validates the manifest, sizes and hashes (and, from Phase 4, runs the mod checks), and merging publishes. Ratings are the reactions on one issue per item (built). No accounts or download counts: those need a server (later, e.g. Cloudflare Workers' free tier), and the catalog doesn't change if one is added. Fallbacks if GitHub isn't wanted: Codeberg (same model, smaller limits) or Cloudflare Pages + R2 (10 GB free, no egress fees; build the review flow yourself).
- Reef side: `services/Store` fetches `index.json` (cached, refreshed on open, never polled), downloads with the manifest's sha256 checked, installs presets to `~/.local/share/reef/presets/` and wallpapers to `~/Pictures/Wallpapers/Reef Store/` (or `store.wallpaperFolder`), and records what it installed in `~/.local/share/reef/store.json` so uninstall removes exactly that.
- Store app on `AppWindow`: browse, preview (live preview for presets, as edit mode's presets do), install, uninstall, update.

### Phase 4: Mods in the store (built)
- **Upload**: a mod package is only the mod's own folder, never the shell. `reef mod pack` builds it, `reef mod publish` submits it.
- **Checks** before listing (the store repo's Actions workflow, `scripts/mod-check.py` shared with Reef so the same rules run locally before `publish`): a static scan (forbidden imports and calls outside the SDK, `Process`, `XMLHttpRequest`, `Qt.openUrlExternally`, obfuscation, binary blobs), the permissions in `mod.json` matched against what the code uses, and human review for anything asking for more than UI permissions. Signed by the store; Reef refuses unsigned mods unless "Allow unsigned mods" is on.
- Install shows the permissions before it starts. Updates that add permissions ask again.

### Phase 5: Widget/Cay maker with Coral (built)
- A Coral-driven maker in edit mode: describe a widget or cay, Coral writes it against the SDK, it previews live in a sandboxed edit-mode slot, you iterate, then save it as a local mod (and optionally publish it through Phase 4).
- The generated code goes through the same static checks as store mods before it's loaded.

---

## Open questions (yours to decide)

1. Dependencies are approved (mpv and mpv-mpris added; `rembg`/`onnxruntime` (3.2) when those land; `wtype` is already a dependency).
2. ~~Store hosting~~: decided, free on GitHub (repo + Releases + Actions + jsDelivr; 7.3).
3. ~~First translation language~~: Spanish (done). Next language: open.
4. ~~The store repo's name and owner~~: decided, **`nnullbyte/ReefStore`** (public; created with `gh` when Phase 3 starts). The repo owner reviews mod submissions for now.
5. ~~Coral's daemon port and install~~: decided, port **8098** (llama-server stays on 8099 behind it) and **Arch packages** (python-textual, python-httpx, python-psutil, python-pynvml; Coral into site-packages), no uv.

---

## What's left (as of 2026-12-16)

In the order to do them. Each is one phase: build it, keep the shell runnable, update the docs in the same change, commit, then stop for a hand check.

**A. Hand checks (no new code; tick in `docs/ROADMAP.md`).** M20 (Island off, Squared windows and edit mode, search in the center, Notes preview ticking), M21 (artwork-colored visualizer moving, the Music app), M23 depth on the live desktop after `reef install`, and the older M5–M19 items. Ask the user to click; never send synthetic input.

**B. Project 4 leftovers.**
1. ~~Strings built with `+` or template literals~~ **Done:** `i18n.py mixed` (a third pass that reports, never rewrites) found ~350 lines; every one a person reads is now `I18n.tr("%1 …", value)`, the rest (commands, paths, text for the model, IPC replies) carry `// i18n: keep`, and `check` fails on any new one. Weather's scene and compass names are translated through `Weather.sceneName()`/`describe()`/`compass()` (weather.js stays English for the login screen). Fixed on the way: the icon font's family name went through `tr()`.
2. ~~Plurals~~ **Done with 1:** `I18n.trn("%1 window", "%1 windows", n)`, forms as a list under the singular, picked by the file's `"_plural": "n != 1"`; and `I18n.trc(context, text)` for the same English in two senses (`weather|Clear` vs Clear the field). The login screen's shim has both (English).
3. ~~Dates and times~~ **Done:** `I18n.date()`/`dayName()`/`locale`; formats are keys (`extract` finds them in `I18n.date` calls), so Spanish reorders them; every hardcoded day name (alarms, the event dialog, weather's days, the calendar's headers) comes from the locale.
4. ~~The login screen~~ **Done:** `build-sddm.py` writes `services/translations.js` (each language cut to the ~80 strings the login QML uses); the shim I18n has the shell's tr/trc/trn/date; GreeterExport exports the resolved `region.language`. Checked with `sddm-greeter-qt6 --test-mode` in Spanish; a real login waits for F.
5. ~~CI~~ **Done:** `.github/workflows/checks.yml` runs `i18n.py extract` (failing if the language files change) and `check` (unwrapped or glued strings, empty translations); CONTRIBUTING says how.
6. ~~Memory kept after opening every app~~ **Done:** measured by mapping (a breakdown of `/proc/<pid>/smaps`): most of what Photos left was QtMultimedia's backend and the VA-API video driver, loaded on every open by an always-made `Video`, and never unloaded. The player is now made only while a video is shown, and Photos lets go of its library a minute after closing (`app-release-delay`). Kept after opening every app once: ~36 → ~17 MB; opening Photos: +72 → +54 MB. `gc()` on close and glibc's trim/mmap thresholds made no difference. What's left is Qt's compiled types and glyph caches (Settings ~8 MB, Task Manager ~6 MB).

**C. Project 5: First run.** Built (M26: `services/FirstRun`, `modules/firstrun`, `reef welcome [tour]`, Settings → About → Show the introduction again); hand check left. Was: then the welcome sequence, coach marks, `Config.firstRun`, `reef welcome`, Settings → About → Show the introduction again.

**D. Project 6: Coral framework (M25).** Phase 0 done (`cf0c666`); Phase 1 done: package, CLI, paths (`~/.config/coral`, `~/.local/share/coral`, `$CORAL_HOME`), `CORAL.md`, the TUI's title, wordmark and theme (Reef's live scheme, `CORAL_THEME=coral` for its own), README; the TUI and `coral ls` checked in a scratch venv. Phase 2 done: `providers.py` (local + OpenAI-compatible presets: openai, anthropic, groq, openrouter, ollama; `provider/model` names; `/providers` and `/model p/m` in the TUI), `hardware.py` reads NVIDIA (NVML), AMD and Intel (DRM sysfs) and picks cuda/vulkan/cpu for `coral setup`, threads and bandwidths auto, and `coral serve` is the daemon on 127.0.0.1:8098 (`daemon.py`, plain asyncio, no new dependency; `systemd/coral.service`). Checked with a mock provider and a stand-in llama-server (routing, streaming, load on demand, the origin/host refusal); not with a real model. Agent sessions and voice over the daemon come with Phases 3 and 4. Phase 3, first half done: Reef's chat has a **Coral** choice (the default for new configs; `coral.daemon` port and model, "default" = what's loaded) that starts `coral.service` on demand and lets curl retry until it answers; `reef coral tui|setup|ls|pull|serve|status`; `reef install` and the PKGBUILDs install python-httpx/psutil/textual (python-nvidia-ml-py with an NVIDIA card), Coral under `/usr/share/reef/coral`, the `coral` launcher and the user unit; `reef doctor` checks Coral; the TUI uses the daemon when it's running (`client.py`). Coral installs as a launcher over the package in Reef's folder rather than into site-packages (same Arch packages, no build step). Phase 3b done: Models, Dashboard and agent mode in the Coral app (`services/CoralEngine`, `services/CoralAgent`; the daemon's `/coral/agent` sessions with MCP, live speeds and the weights' split), and MCP servers in Settings → Coral. Phase 4: voice is in the daemon (`voice.py`, `/coral/listen`, `/coral/speak`, OpenAI's `/v1/audio/*`, `coral listen|say`); dictation (Super+K, typed with wtype) and the edge waves (a shader, in the shell's colors) are built (`services/Dictation`, `modules/coral/EdgeWindow`, `components/EdgeWaves`). Phase 5 built: computer use for the agent (`computer.py`: grim, hyprctl, ydotool, wtype; `coral.computerUse`), every step asking. The "in control" sign is built (`ControlIsland`, `coral.control`, `coralStop` on Super+Shift+Escape, screenshots without it); Import from Nox was dropped. Phases 0–4 above. Phase 0 copies `~/Documents/ai/nox` into `coral/` unchanged and commits it; Nox itself is never modified.

**E. Project 7: Mods and the Store.** Phase 1 done: `reef/sdk/` (`Reef`, a read-only view; `ModContext`, settings, strings and the permission-checked calls; `ReefWidget`, `ReefCay`, `ReefTile`), `docs/SDK.md` and a template mod (`docs/sdk/template-mod/`), checked in a scratch shell (the widget and cay load; undeclared calls are refused). Phase 2 done: `services/Mods` (local mods on and off, a broken one turned off, safe mode), Settings → Mods, `reef mods`, and `scripts/mod-check.py`, the rules shared with the store. Phase 3 done: the catalog (`nnullbyte/ReefStore`, its `index.json` built by `scripts/store.py` and published with GitHub Pages), `services/Store` and the Store app (presets and wallpapers: try, install, update, remove). Phase 4 done: signed mod packages, the install dialog, `reef mod check|pack|publish`. Phases 1–5 above, on the GitHub hosting decided in 7.3. The next session starts from `docs/CORAL-STORE-PROMPT.md`. Phase 5 done: `services/Maker`, `scripts/maker.py` and the panel in edit mode.

**F. v1.0.** M5–M10 checked and ticked, `./install.sh` on a fresh Arch install with a real SDDM login, then tag `v1.0.0`, date the CHANGELOG and publish the release with screenshots.

