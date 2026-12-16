# Prompt: Reef additions, continued

Continue building the additions planned in `docs/PLAN-additions.md`, starting at its **What's left** section (A → F, in order).

Follow `CLAUDE.md`. Read `README.md`, `docs/DESIGN.md`, `docs/MOTION.md`, `docs/SURFACES.md`, `docs/ARCHITECTURE.md`, `docs/ROADMAP.md` and `docs/PLAN-additions.md` first. Projects 1–4 are mostly built (M20–M24 in the roadmap): reuse what's there (`I18n`, `Depth`, `MusicLibrary`, `Tokens.pill`, `SegmentedButtons`, `scripts/i18n.py`, `scripts/measure-memory.py`) before writing anything new.

## How to work

- One phase at a time: build it, keep the shell runnable, update the docs in the same change, **commit after every phase**, then tell me what to check by hand. Push when I ask.
- Add each new project to `docs/ROADMAP.md` as a milestone (M25 onward). Tick an item only once it has been checked.
- Projects 5 and 7 (anything with new screens) start with mockups in `design/mockups/`; stop for my approval before writing shell code.
- Dependencies are approved in general (see the plan's open questions), but say what each one is for and what happens without it.
- New strings go through `I18n.tr()`; run `python3 reef/scripts/i18n.py extract` and give every new string its Spanish.

## Testing

- Stay inside the repo. Run a second shell with `qs -p ./reef -n` and point `XDG_CONFIG_HOME`, `XDG_CACHE_HOME` and `XDG_STATE_HOME` at a throwaway folder in your scratchpad (never `XDG_RUNTIME_DIR`: that cuts the shell off from Wayland).
- **Never send synthetic keys or clicks to my live session.** Use IPC (`qs -p ./reef ipc call …`), `grim` screenshots, offscreen `grabToImage` through a temporary `IpcHandler` (removed before committing), and `/usr/lib/qt6/bin/qmltestrunner`. Ask me to do the clicking.
- My desktop runs the **installed** copy (`qs -c reef`, `/usr/share/reef`), not the checkout: changes reach it only after I run `reef install`. Don't reload Hyprland or replace the running shell without asking.
- Never write outside the repo (except the scratchpad); tell me the command instead.
- Never touch `~/Documents/ai/nox`. Project 6 copies it into `coral/`.

## Where to start

Section **A** needs me: list what to check by hand, briefly. Then begin **B.1** (strings built with `+` or templates → `I18n.tr("%1 …", value)`) while I check.
