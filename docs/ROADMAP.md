# Roadmap

Build Reef in thin, working slices. Each milestone should be usable every day before moving on. Check a milestone off only when it matches its mockup and its settings work.

## M0 — Foundation ✅
- [x] Scaffold the Quickshell config (`reef/`) with `shell.qml`, per-screen `Variants`, and hot reload.
- [x] A token generator: `design/tokens.json` → `theme/Tokens.qml`. Add `island-container` (#1c1c1e) and `island-container-high` (#2c2c2e).
- [x] `Colors.qml`: scheme from the wallpaper (generated in Reef, `services/schemegen.js`), falling back to the reference scheme, with a live crossfade.
- [x] `Motion.qml` (springs, reduce motion, speed), `Type.qml`, `Icon.qml`, `Shapes.qml` with a morph demo.
- [x] `Config` singleton reading and writing `~/.config/reef/config.json`.
- [x] A Hyprland snippet with gaps, rounding, keybind stubs and the shell's start command (`hypr/reef.lua`; Hyprland 0.57 is configured in Lua).
- [x] A dev window (`reef/dev/DevWindow.qml`) showing color roles, type, icons, shapes and springs, toggled by `debug.devWindow` or `qs -c reef ipc call reef dev`.

## M1 — Frame & bar ✅
- [x] Rounded-screen corner overlay on every monitor.
- [x] The bar's four cays (Dock, Navigator, Spotlight, Status), live data, and per-monitor on/off.
- [x] Navigator workspaces mode.
- [x] Keyboard access to the bar (Super+B).

## M2 — The Island (core) ✅
- [x] Resting pill. Hover peek on the home screen; hidden and hover-reveal over apps.
- [x] Collapsed live activities: media, timer, recording.
- [x] Now tab with MPRIS controls and wavy progress.
- [x] Floating OSD for volume and brightness, with no number.
- [x] Toasts.
- [x] More live activities: a second activity in a swappable circle beside the Island (and a pill of activities under the expanded Island); screen sharing, microphone/camera in use, low battery, charging, Bluetooth device connected, stopwatch, keep awake.

## M3 — Control & notifications ✅
- [x] Reef as the notification server. Notifications in the Island with inline reply.
- [x] Control center Tide panel: full height, fillets, cards (notifications, quick toggles, sliders).
- [x] Quick menus: calendar, Wi-Fi, Bluetooth, audio output. They open in the Status cay on hover, or float inside the control center.
- [x] Tide panels push the bar aside. Quick toggles press like an M3E button group.
- [x] Island activities that need M3: progress from notifications (downloads, copies, installs), an upcoming calendar event ("Standup in 5 min"), and a focus session that turns on Do not disturb. Keep awake gets a control-center tile.

## M4 — Find & move ✅
- [x] Search launcher growing from the Navigator cay: apps, settings, files, `/` commands, Ask Coral. Opens on a tap of either Super key.
- [x] Workspace overview (Super+Tab): live window thumbnails, neighbours peeking in.
- [x] Alt+Tab window switcher: most recently used first, live thumbnails, release Alt to switch.

## M5 — Session
- [ ] Lock screen: WlSessionLock, PAM, the Pearl, password shapes, wrong-password shake.
- [ ] Power actions (Ctrl+Alt+Delete).
- [ ] Polkit authentication dialog.
- [ ] Login screen: SDDM showing the lock screen itself (`sddm/`, built by `reef/scripts/build-sddm.py`; SURFACES.md → Login screen), the same as the lock screen or with its own face, password style and wallpaper, kept current by services/GreeterExport. Checked in `sddm-greeter-qt6 --test-mode` in all four face/password combinations; waiting on a real login. Also here: idle (lock, screens off, sleep; Settings → Power & performance → When idle).

## M6 — Island tabs
- [ ] Shelf (drag in and out).
- [ ] Clipboard (cliphist, search, pin, Super+V).
- [ ] Tools: calculator, emoji picker, color picker, screenshot.

## M7 — Customize
Built and running; not ticked until checked by hand: edit mode (it now goes to an empty workspace, and widgets snap to a visible grid), the left bar, and Settings. Also done here: a Monochrome colorfulness, the Island accent and power scrim following the scheme (with real blur), the overview blurring the bar and hiding Hyprland's slide, and Spotlight sources with a default widget; Bluetooth in the Status cay, reorderable cays, an optional Workspaces cay, a shell-wide zoom, and the home button opening an empty workspace.
- [ ] Edit mode (the edit island: Home widgets with hover cards and carried adds, Control center, Bar toggles and cay order, the wallpaper switcher) and desktop widgets: clock, weather, media, system, calendar.
- [ ] Bar on the left.
- [ ] Settings app: Look, Displays, Bar & Island, Sound, Network, Bluetooth, Coral, Keyboard, Power & performance, Accessibility, About.

## M8 — Coral
- [x] OpenAI-compatible streaming chat in the Island.
- [x] The Coral app: saved conversations, model menu, attachments (images, text, PDFs), edit, regenerate, reasoning.
- [ ] Voice mode: Pearl pulse, transcript, speech-to-text and text-to-speech. Built (`services/CoralVoice`, `modules/coral/VoiceWindow`, whisper.cpp or the cloud to listen, piper or the cloud to speak) with the wake word (`services/CoralWake`); not ticked until checked by hand.
- [x] Actions through Reef IPC.
- [x] Island activity: Coral thinking and replying.

## M9 — Polish
Built and running; not ticked until checked by hand: sounds (synthesized from `tokens.json` by `scripts/gen-sounds.py`, played with pw-play; Settings → Sound → Sounds, `ipc call reef sound <name>`) and Vivid (already in `schemegen.js`; text pairs checked at 6.4:1 or better over 96 seeds). Frosted is built: one material across the chrome, each surface blurring exactly its shape (`Colors.frosted`, `FrostRegion`; DESIGN.md → Color), with Frosted apps through Hyprland. Performance mode (Off / On battery / On; `services/Performance`, which also makes the Blur switch actually gate the power-actions and overview blur). Multi-monitor: `services/Monitors` (a focused monitor that falls back when Hyprland names none; search, power actions, Island and notifications move to a monitor that shows them; panels and the Island close when their monitor is unplugged; per-monitor surfaces survive an unplug without errors, checked with a headless output). Accessibility: `scripts/check-contrast.py` (116 fixed pairs, lowest 4.55:1), every icon button labelled, keyboard reach audited, Reduce motion now also stops the Behavior fallback and the notification list's slide. Installer: `install.sh` and `packaging/arch/PKGBUILD` (reef-git). A whole Hyprland config (`hypr/config`, `install.sh --hypr-config`): Reef's gaps, corners and springs, borders that follow the scheme live (`services/CompositorTheme`), rules, binds, gestures; checked with `Hyprland --verify-config`.
- [ ] Sounds, Frosted mode (blur), the Vivid scheme variant.
- [ ] Performance mode, multi-monitor edge cases, accessibility pass (contrast, keyboard navigation, reduce motion).
- [ ] An installer or package. `bin/reef` (run by `install.sh`) installs the whole desktop: packages, the shell, Hyprland's config (Caelestia's key layout, checked for clashes by `hypr/check-binds.lua`), kitty, fastfetch and starship that follow the scheme (services/AppTheme), fonts, the Reef session and the login screen (SDDM); `reef update`, `reef doctor`, `reef uninstall`. Screen recording from keys (services/Recording). Waiting on a run on a fresh system.

## M10 — Finished product
Built and running; checked on a temporary second shell (the control center and its tile editor, edit mode with the Widget card, search's calculator, run and commands, the unified bar, the bar on the left with search and the power actions, the lock preview with the blurred desktop). Not ticked until used day to day.
- [ ] The `reef` CLI drives the shell: panels, Settings, Coral, Island tabs, screenshots, recording, volume, brightness, media, keyboard layouts, toggles, timers, the calculator, wallpaper and theme, widgets and any setting (`reef config get|set`). The IPC targets behind it are in `modules/Commands.qml`.
- [ ] A Super key for every part of the shell (home H/D, overview O/Tab, control center N/A, Coral C, Settings comma, shortcuts slash, layouts Space, tools T, shelf Shift+V, colors Shift+P, record R); the editor, color-picker app, chat, music and to-do keys are gone.
- [ ] Settings and Coral as apps: in search (always), and as desktop entries for the Dock and other launchers; Settings and Edit home buttons in the control center.
- [ ] Search: a short named command list with icons (matching ones appear with every search, `/` lists them all), a calculator (`=` for qalc), and `>` to run a command (or in a terminal).
- [ ] Home widgets: date, battery, note, photo and apps join the five; every widget is Small, Medium or Large and has its own options (edit mode's Home widgets section; Settings → Widgets → Home screen).
- [ ] Control center: sixteen tiles (dark theme, screen record, power saver, performance, color picker, keyboard, airplane mode and Coral are new), each small or large, customized in edit mode's Control center section (the panel opens beside the edit island in its edit state).
- [ ] Screen recording in the control center and the Island's Tools tab.
- [ ] Lock screen: the desktop blurred behind it; the user, password and power islands centered, growing out of the bar.
- [ ] Keyboard layouts: Settings → Keyboard & shortcuts adds, orders and removes them; Super+Space switches; the Status cay shows the current one.
- [ ] The bar on the left: grown cays (search, Status menus) stay on screen and over their neighbours instead of pushing them along. A unified bar (one backdrop along the edge). The Spotlight's system view shows CPU, memory and GPU with their own icons (use or temperature).

## M11 — Bar styles
The bar becomes three settings and a layout: a style (eight), an edge (four, per monitor), a behavior (three), and three zones holding any of twelve cays (SURFACES.md → Bar; brief: `design/briefs/bar-styles.md`). Not part of v1.0.
- [ ] Spec and tokens: DESIGN.md, SURFACES.md, ARCHITECTURE.md and this milestone updated; the brief's tokens in `tokens.json`, the theme regenerated.
- [ ] Config model and migration: `bar.style`, `bar.behavior`, `bar.handle`, `bar.zones` + `bar.layoutEdited`, per-monitor `barEdge`/`barStyle`/`barBehavior`, `bar.strait.*`; `bar.cays`, `bar.unified` and `barPosition` migrated; a cay registry in place of the hardcoded order. No visual change.
- [ ] Edges: the bar on any edge (`screens/BarRight.png`), vertical forms mirrored on the right, menus and search growing the right way, the control center opening from the left, the OSD offset, the edit islands' placement.
- [ ] The Island slot on the top edge (`screens/BarTop.png`, `screens/BarTop-Peek.png`): peek and expanded flaring from the neck, the second-activity circle in the bar line, Spotlight skipping the Island's activity, and leaving the slot when it must.
- [ ] Clock split out of Status (docked by default) and Spacer.
- [ ] Styles, each matching its mockup before the next: Atoll (the unified bar renamed), Sandbar (with beaching), Harbor, Buoys, Jetty, Shoreline, Strait.
- [ ] New cays (`parts/Cays-New.png`): Flotsam (with the Tray service), Helm, Sonar, Lagoon, Shanty.
- [ ] Behavior (`parts/Bar-Behavior.png`): Always, Dodge, Auto-hide, the handle, the reveal triggers, Strait's per-edge behavior.
- [ ] Editors: edit mode's Bar section (Edge, Style, the zones editor with Add cays), Settings → Bar & Island, the CLI; then `docs/site/bar.md` and `docs/site/settings.md`.

## v1.0 release
Everything above is built. Before tagging `v1.0.0`:
- [x] A license (GPL-3.0-or-later), a user-facing README, the user guide (`docs/site/`), CONTRIBUTING, SECURITY, a CHANGELOG, issue and PR templates, and CI (`.github/workflows/checks.yml`: generated tokens, contrast, keybinds, the login screen build, the shell scripts, the package layout).
- [x] A stable PKGBUILD (`packaging/arch/stable`) that builds from the release tag.
- [ ] M5–M10 checked by hand and ticked.
- [ ] `./install.sh` run on a fresh Arch install, and a real login through Reef's SDDM theme.
- [ ] Tag `v1.0.0`, date the CHANGELOG, and publish the GitHub release with screenshots.

## Later
Ideas kept for after M11, not designed yet:
- Spare cays: **Logbook** (a sticky note's line), a **Coral** cay (a prompt field), **Anchor** (power, profile and battery).
- **Lighthouse**: a bar style placed in a screen corner.
- **Riptide**: a drawer rail that slides out from an edge.
