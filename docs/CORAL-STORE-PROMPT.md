# Prompt: Coral's last pieces and the Store

Finish what's left of Coral (M25) and build the Store (M27, Project 7 in `docs/PLAN-additions.md`), in the order under **Order** below.

Follow `CLAUDE.md`. Read `README.md`, `docs/DESIGN.md`, `docs/MOTION.md`, `docs/SURFACES.md`, `docs/ARCHITECTURE.md`, `docs/ROADMAP.md` (M25 and M27), `docs/PLAN-additions.md` (Project 6, Project 7, and **What's left** D and E) and `docs/SDK.md` first.

Reuse what's there before writing anything new:
- **Coral's daemon:** `coral/coral/` (`daemon.py`, `sessions.py`, `computer.py`, `voice.py`).
- **The shell's Coral services:** `CoralEngine`, `CoralAgent`, `CoralVoice`, `Dictation`, and `components/EdgeWaves`.
- **The SDK:** `reef/sdk/` (`Reef`, `ModContext`, `ReefWidget`, `ReefCay`, `ReefTile`) and the template mod in `docs/sdk/template-mod/`.
- **Shared services:** `Presets`, `KeyBinds` (never hardcode a key in text) and `FirstRun`.

## Decided

- **The store repo is `nnullbyte/ReefStore`**: public, on GitHub, as planned in Project 7 → Phase 3. You create it with `gh`:
  1. Check `gh auth status`. The logged-in account must be able to create repos under `nnullbyte`; if it can't, stop and tell me.
  2. Show me the exact command, then create it: `gh repo create nnullbyte/ReefStore --public --description "Presets, wallpapers and mods for Reef"`.
  3. Clone it into your scratchpad, never into this repo, and push its first layout:
     - `README.md`;
     - `store.json`'s schema;
     - one folder per item;
     - a generated `index.json`;
     - the GitHub Actions workflow that checks manifests, sizes and hashes;
     - the Pages setup.
  4. Big files go in GitHub Releases, and small ones are served through jsDelivr (`cdn.jsdelivr.net/gh/nnullbyte/ReefStore@<tag>/…`).
  5. Record the decision in the plan's open question 4.
- **Reviewing mod submissions:** I review them for now (say so in the store's README).

## Order

Each item is one phase:
1. Build it and keep the shell runnable.
2. Update the docs in the same change.
3. Commit, then push.
4. Tell me briefly what to check by hand.

Tick a ROADMAP item only once I've checked it. Anything with a new screen starts with a mockup in `design/mockups/` (HTML in `html/`, PNG rendered with headless Firefox), and you stop for my approval before writing shell code.

1. **Coral: the "in control" sign for computer use** (mockup first).
   - While the agent uses the pointer or keyboard, show it on screen. For example, the edge waves plus a small black island with what Coral is doing and **Stop**.
   - Add a keybind that stops it at once (add the action to `hypr/reef.lua`, then check with `lua hypr/check-binds.lua ~/.config/hypr`).
   - The sign must not appear in Coral's own screenshots: hide it while `screenshot` runs, or leave it out of the capture.
   - Add a setting for it.
2. **Coral: Import from Nox** (optional in the plan).
   - Copy, never move, the models in Nox's data folder into Coral's: `coral import-nox` and a button in Coral's Models page.
   - Read `~/Documents/ai/nox` only; never write there.
3. **Store Phase 2: mods loaded locally** (mockup first: Settings → Mods, and how mod widgets and cays show in edit mode).
   - `services/Mods`: finds mods in `~/.local/share/reef/mods/<id>/`, enables and disables them, and makes one `ModContext` each.
   - Hosts at the extension points: home widgets through `Home`'s kinds, cays through the bar, tiles through the control center.
   - Failures are caught: a mod that errors is disabled and named in a toast.
   - Safe mode (`reef --safe` or `reef mods safe`) starts with no mods.
   - Add `reef mods list|enable|disable|remove`.
4. **Store Phase 5: the widget and cay maker with Coral.**
   - In edit mode: describe a widget or cay, Coral writes it against the SDK (through the agent, in the mod's folder), it previews live in an edit-mode slot, you iterate, then save it as a local mod.
   - Generated code goes through the same checks as store mods (`reef/scripts/mod-check.py`, written here and reused in Phase 4) before it's loaded.
5. **Store Phase 3: presets and wallpapers from `nnullbyte/ReefStore`.**
   - Create the repo (see **Decided**) and seed it with a few of Reef's own presets and wallpapers.
   - `services/Store`: fetches `index.json` (cached, refreshed when the Store opens, never polled), downloads with the sha256 checked, installs presets to `~/.local/share/reef/presets/` and wallpapers to `~/Pictures/Wallpapers/Reef Store/` (`store.wallpaperFolder`), and records what it installed in `~/.local/share/reef/store.json`, so uninstalling removes exactly that.
   - The Store app on `AppWindow` (mockup first): browse, preview (presets live, as edit mode does), install, uninstall, update.
6. **Store Phase 4: mods in the store.**
   - `reef mod pack` and `reef mod publish` (publish opens a pull request on ReefStore with `gh`, after showing what it will send).
   - The store's workflow runs `mod-check.py`.
   - Signatures; "Allow unsigned mods" (off by default).
   - Installing shows the permissions first, and an update that adds one asks again.

## How to work

- Dependencies are approved in general, but say what each one is for and what happens without it.
- New strings go through `I18n.tr()`: run `python3 reef/scripts/i18n.py extract`, give every new string its Spanish, and `python3 reef/scripts/i18n.py check` must pass.
- No hardcoded design values: add them to `design/tokens.json` (hand-formatted: insert entries as text, don't re-dump the file) and run `python3 reef/scripts/gen-tokens.py`.
- All motion goes through `Motion` (`Spring`, `ColorSpring`).
- Every feature gets a setting.
- Services and UI stay apart.
- Accessibility: 4.5:1 contrast, keyboard reachability, labelled icon-only buttons.
- In QML, don't name properties `left`, `right`, `top` or `bottom` (Item's anchor lines are FINAL), and don't name a singleton after a QtQuick attached type (`Keys`, `Drag`…).
- Commit messages end with `Co-Authored-By: Claude Opus 5.5 <noreply@anthropic.com>`.

## Testing

- **A second shell:** run `qs -p ./reef -n` with `XDG_CONFIG_HOME`, `XDG_CACHE_HOME`, `XDG_STATE_HOME` and `XDG_DATA_HOME` pointed at a folder in your scratchpad. Never set `XDG_RUNTIME_DIR`, which cuts the shell off from Wayland. It doesn't reload on file changes, so restart it.
- **Never send synthetic keys or clicks to my live session.** Use IPC (`qs -p ./reef ipc call …`), `grim`, and temporary `IpcHandler` functions marked `// TEMP-TEST` that are removed before committing.
- **Keyboard focus:** surfaces that take the keyboard exclusively get `WlrKeyboardFocus.None` while testing (also marked TEMP-TEST), so the test shell doesn't take my keyboard.
- **Computer use:** test with stand-ins for `ydotool`, `wtype` and `hyprctl dispatch` on `PATH`, as was done for Phase 5.
- **Which copy runs:** my desktop runs the **installed** copy (`/usr/share/reef`). Changes reach it after `reef update` and `reef restart`; tell me when to run them. Don't reload Hyprland or replace the running shell without asking.
- **Where you may write:** only inside the repo, the scratchpad, and the ReefStore clone in the scratchpad. Tell me any other command instead of running it.
- Never touch `~/Documents/ai/nox` beyond reading it for the import.

## Where to start

Check `gh auth status` and tell me whether the account can create `nnullbyte/ReefStore`. Then start item 1 with its mockup.
