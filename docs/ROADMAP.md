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
- [ ] An installer or package. `bin/reef` (run by `install.sh`) installs the whole desktop: packages, the shell, Hyprland's config (Caelestia's key layout, checked for clashes by `hypr/check-binds.lua`), kitty, fastfetch and starship that follow the scheme (services/AppTheme), fonts, the Reef session and the login screen (SDDM); `reef update`, `reef doctor`, `reef uninstall`, each checked first and undone if the shell doesn't start (`bin/tui.sh` is their screen). Screen recording from keys (services/Recording). Waiting on a run on a fresh system.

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
- [ ] The bar on any edge (bottom, top, left, right; per monitor), with the control center coming in from the left when the bar is on the right, and the Island under a top bar. The bar's zone rounded up to whole pixels (no sliver beside the cays at a zoomed scale).
- [ ] Cays in three zones (start, center, end) that can be added, removed and reordered in edit mode's Bar section and Settings → Bar & Island, and seven new cays: Clock, Helm, Flotsam, Sonar, Lagoon, Shanty and Spacer, each with its settings; cays fold away rather than overlap, and the editor names each one plainly and refuses ones with no room. Checked on a temporary second shell (each edge, the new cays, the editor in Settings); not yet by hand.
- [ ] Island style → Notch: the Island hanging from the top edge with fillets, in a top bar's line (the center cays split around it), the second activity merged into it, tab pills and a gear when open, and a wide Now row (artwork with the player's badge, controls, two shortcuts, a Coral button). Checked on a temporary second shell; not yet by hand.

## M11 — Apps: design (Phase 0)

- [ ] Specs in SURFACES.md (Apps, Clock, Weather, Calendar, Notes, Photos, Dive), MOTION.md and tokens.json; mockups in `design/mockups/apps/`. Waiting on approval.

## M12 — The shared app window (Phase 1)

- [ ] `components/AppWindow` extracted from Settings with no visible change; the Coral app restyled on it with every feature kept. Checked on a temporary shell (screenshots over IPC: Settings' pages, search and narrow rail; Coral's grouped conversations and a chat); not yet by hand.

## M13 — Dive (Phase 2)

- [ ] 2a: the overlay and its cards (Super+G; window grouping moved). Built: `services/Dive`, `modules/dive`, `reef dive`, the Dive desktop entry and search result, Settings → Apps → Dive; checked on a test shell, not yet by hand or over a fullscreen game. The Dive bar's Library comes with 2c.
- [ ] 2b: game mode, profiles, clips, crosshair, pinned window, tasks. Built: `services/GameMode`, `services/Clips`, `services/Tasks`, the Clips, Crosshair, Pin a window and Tasks cards, the bar's Game mode and profile menu, Settings → Apps → Dive (game mode parts, profiles); game mode's restore after a restart and the profiles checked on a test shell, not yet by hand.
- [ ] 2c: the library and the controller. Built: `services/GameLibrary` with `scripts/game-library.py` (Steam and Heroic, native and Flatpak, from local files; Game desktop entries), the Library view (Dive bar → Library, Y, `reef dive library`), the controller's navigation as `reef dive pad <button>`, and the gamepad helper (`services/Gamepad`, `scripts/gamepad.py`: udev joysticks, hot-plug, grab while open, the open chord, Settings rows); checked on a test shell with a fake Steam and Heroic install and recorded pad events through a FIFO. Not checked with a real pad yet. Not done: FPS from MangoHud (only if wanted).

## M14 — Clock (Phase 3)

- [ ] Alarms, timers, stopwatch, world clock; Island activities; state kept across restarts. Built: `services/Clock` (alarms, ringing, cities, `clock.json`), `services/Countdown` with several timers, `Stopwatch` saved, `modules/clock` (the app and its four pages), the alarm and alarm-soon Island activities and the timer badge, three alarm sounds, `reef clock`, the Clock desktop entry and search result, Open Clock in the calendar menu and on the clock widget, Settings → Apps → Clock, docs/site/clock.md. Checked on a test shell (each page against the mockup, ringing, snooze, the state file across restarts, missed alarm and ended-timer notifications, the place search); not yet by hand.

## M15 — Notes (Phase 4)

- [ ] Markdown folder, autosave, outside changes, pins, the home widget's note, Summarize with Coral. Built: `services/Notes` with `scripts/notes.py` (index, search, watch), `components/NoteFile`, `modules/notes` (the app, the Markdown editor, the summary card), the note widget's "A note from Notes" and the migration, `reef notes`, the Notes desktop entry and search results (the app and note titles), Settings → Apps → Notes, docs/site/notes.md. Checked on a test shell (the editor's text round-trips exactly through its styling, outside changes, search, pins per folder, New note and its naming, the widget migration, the summary's error); typing, Keep mine and a real summary not yet by hand. No spell check (no Qt Quick support).


## M16 — Weather (Phase 5)
- [ ] Open-Meteo everywhere (app, widgets, lock screen, login screen via `weather.js`), saved cities with search, `home.weatherLocation` carried over once, the app on AppWindow (hourly with sunrise/sunset and scrub-to-preview, 10 days, nine details), the living sky (`modules/weather/Sky`: sky keyframes by real sun elevation, sun, moon phase, stars, three cloud layers at wind speed, QtQuick.Particles rain/drizzle/snow/sleet/hail with splashes, drips and snow settling on cards, fog, lightning, parallax, crossfades), `reef weather` (and `scene` debug), the desktop entry, search, Settings → Apps → Weather. Particles chosen over shaders (no build step). Checked on a test shell (scenes by screenshot); scrubbing, parallax, drag reordering and the docs pages (SURFACES/ARCHITECTURE/site) not yet.

## M17 — Calendar (Phase 6)

- [ ] Month, week and agenda; local `.ics` events with repeats and reminders; linked read-only calendars. Built: `services/ical.js` (parsing with repeats, EXDATE and RECURRENCE-ID overrides, VALARM reminders; writing that keeps what it doesn't understand), `services/Calendar` on it (Personal in `~/.local/share/reef/calendars/personal.ics`, written atomically and re-read on outside changes; linked files, folders and https links, read-only, files watched; six scheme-made colors; hidden calendars; create, edit, move and delete with This event / This and later / All and an Undo toast; reminders as notifications, missed ones sent on start), `modules/calendar` (the app on AppWindow: Month, Week with drag to sketch, move and resize, Agenda, search, the event dialog with custom repeats and several reminders, Copy to Personal), `reef calendar`, the Calendar desktop entry and search result, Open Calendar in the calendar quick menu, the clock, date and calendar widgets opening it, Settings → Apps → Calendar (linked calendars moved there from Bar & Island). Checked on a test shell (each view rendered against the mockup, editing one occurrence, deleting, a custom repeat written to the file, due and missed reminders); dragging, the dialog's motion and the real window size not yet by hand.

## M18 — Photos (Phase 7)

- [ ] Library by date, albums as folders with undo, viewer, crop and rotate, wallpaper, Shelf, trash. Built: `scripts/photos.py` (the index with sizes, EXIF dates and cameras and a metadata cache; freedesktop thumbnails made with ffmpeg in a small pool; an inotify watch; moves, renames and new albums that never write over a file; edits through ffmpeg), `services/Photos` (nothing runs while closed), `modules/photos` (the app on AppWindow: Library and nested Albums with covers, justified rows by date with zoom, selecting with the action bar, Move to album… and drag onto an album, Undo and Ctrl+Z; the Viewer grown from its thumbnail with zoom to 800%, panning, filmstrip, fading island-container toolbar, Info and a full-screen slideshow; the Editor with crop shapes, handles and thirds grid, straighten, rotate, flip, Save a copy or Save over), `reef photos`, the Photos desktop entry and search result, the photo widget and Settings → Look's "Choose from Photos" opening it, `Shelf.addPaths`, Settings → Apps → Photos. Checked on a test shell (indexing, thumbnails, the albums tree, selecting, a move and its undo, the viewer and Info, an edit saved as a copy matching its preview); the grid's and filmstrip's thumbnails (ClippingRectangle doesn't draw offscreen), dragging, pinch, the slideshow's full screen and the real window size not yet by hand. Videos open in the video player (playing them in Photos waits for QtMultimedia).

## M19 — Customize II (`customize-ii`; plan in `docs/PLAN-customize.md`)

- [x] Phase 1: bug fixes (shipped in 1.1.0).
- [x] Phase 2: single-purpose cays and their quick menus (MenuCay), the Battery and System menus.
- [x] Phase 3: bars as components (`BarLayout`) with presets, per-bar edge, width, align, attach, style, surface, visibility and reserve; side bars push the others.
- [x] Phase 4: edit mode's Bars section (drag cays between bars, the bar card, presets), Settings parity, Height, the Dock style, presets and resets.
- [x] Phase 5: the Island's position and Move out of the way (`ScreenOccupancy`), the Notch at either end of a top bar, the Island card.
- [x] Phase 6: one context menu everywhere (`ContextMenu`, `ContextMenus`, `ContextMenuHost`, `Menus`).
- [x] Phase 7: docs, tokens and mockups (`screens/EditBars.png`, `screens/MenuBar.png`, `parts/ContextMenu.png`).
- [ ] Checked by hand: drags, hover menus, right-clicks and the Island moving, on a real pointer. Still to build: per-monitor layouts and the menus listed in the plan's 6.6.

## M20 — Quick wins (Project 1 in `docs/PLAN-additions.md`)

Built and checked on a temporary second shell (screenshots over IPC); not ticked until checked by hand.
- [ ] Turn the Island off everywhere (`island.enabled`, Settings → Island), notifications as toasts when no monitor shows it.
- [ ] Shape: Rounded or Squared (`look.shape`, Settings → Look; `radius-squared`, `Tokens.pill`, Hyprland's rounding through `reef_set_rounding`). The windows' corners need Reef's Hyprland config (not checked live).
- [ ] Search in the center (`search.position`, Settings → Search & tools).
- [ ] Notes preview (eye button, Ctrl+Shift+E; `notes.openIn`). Ticking a task in the preview not yet by hand.

## M21 — Music (Project 2 in `docs/PLAN-additions.md`)

Built and checked on a temporary second shell (screenshots over IPC, Spotify playing); not ticked until checked by hand.
- [ ] Visualizer color Artwork (`Media.artAccent`, `visualizer-art-*`; the widget, the strip under the bar, the Music app). Moving bars not seen: cava heard silence in the test.
- [ ] The Music app (`modules/music`): Now playing, Lyrics, the players; `reef music`, search, the desktop entry, Settings → Apps → Music.
- [x] The local library (`services/MusicLibrary`, `scripts/music.py`, mpv + mpv-mpris): Songs, Albums, Artists, album and artist pages, the music folders. Checked on a test shell with generated test songs (index, covers, the pages) and playback (mpv plays the chosen song; mpv-mpris shows it as the player).

## M22 — Photos: video and more formats

Built and checked on a temporary second shell with generated media (an mp4 and a webm playing with their bar, an animated GIF, an SVG, a RAW-like file with an embedded preview); not ticked until checked by hand, and not yet with a real camera RAW.
- [x] Videos play in the viewer (QtMultimedia), with play/pause, seek, mute and Open in the video player.
- [x] GIF and WebP animate; RAW, PSD, XCF, Krita, SVG, EXR, QOI, JP2 and more join the library (kimageformats), RAW thumbnails and sizes from their embedded preview.

## M23 — Living wallpaper (Project 3 in `docs/PLAN-additions.md`)

- [x] Moving wallpapers: videos and GIFs played by Reef's wallpaper surface (QtMultimedia, no mpvpaper), the still frame for colors, lock, login and overview, pausing with windows open / in fullscreen / never. Checked on a temporary second shell (frames change with Never, hold with windows open; colors from the still; the Look page; thumbnail names for the switcher); the switcher itself not opened (edit mode switches workspace).

- [x] Clock widget faces: the lock screen's six expressive clocks on the desktop. Checked in a temporary test window on a test shell (all eight faces drawn); and depth: a clock behind the wallpaper's subject (ISNet cutout, `reef depth install`), checked on a test shell by grabbing the desktop over the wallpaper, with the user's own config. Every widget has Behind the subject (on for the clock), and analog and digital clocks their own shape.

## M24 — Lighter and wider (Project 4)

- [x] Memory, first pass: `scripts/measure-memory.py` (idle and per surface, on a second shell), the basic render loop (545 → 430 MB idle), a paused video wallpaper unloaded. IPC `reef closeSettings` and `coral closeApp` for the script.
- [ ] Memory, second pass: Photos' video player made only for a video (QtMultimedia and the video driver stay loaded once made) and its library let go a minute after closing; kept after opening every app once ~36 → ~17 MB. Measured on a test shell; a video checked playing.
- [x] Languages: `I18n.tr()` across the shell (~1,900 call sites), `scripts/i18n.py`, Spanish (1,243 strings), Settings → Language. Checked on a test shell in Spanish (every Settings page, app and the control center open without errors). The login screen follows the language Reef exports (`translations.js`, checked in `sddm-greeter-qt6 --test-mode`).
- [ ] Languages, second pass: text with values as one string (`I18n.tr("Remove %1", name)`, `i18n.py mixed`), plurals (`I18n.trn`, `_plural`), contexts (`I18n.trc`), weather scenes and compass points, dates and day names in the language's locale (`I18n.date`, formats translated); Spanish for all 1,500 strings. Checked on a test shell in Spanish (every Settings page, app page and panel opened over IPC with no QML errors; plurals, contexts and the Task Manager's subtitle read back); not yet by hand.

## M25 — Coral framework (Project 6 in `docs/PLAN-additions.md`)

One local-AI framework, Coral, under Reef's UI, a TUI and a CLI; grown from a copy of Nox (`~/Documents/ai/nox` itself is never touched).
- [x] Phase 0: Nox copied unchanged into `coral/` (diffed against Nox).
- [ ] Phase 1: renamed to Coral (package, CLI, paths, TUI, docs), with Reef's colors. Checked headless (Textual's pilot, screenshots of the three tabs) and `coral ls`; not yet in a real terminal.
- [ ] Phase 2: providers, any GPU, `coral serve` as the daemon (127.0.0.1:8098). Checked with a mock provider and a stand-in llama-server; not with a real model or GPU build.
- [ ] Phase 3a: Reef's chat on the daemon (Settings → Coral → Chat: Coral, started on demand), `coral` and the user unit installed, `reef coral …`, `reef doctor`, the TUI on the daemon. Checked on a test shell (the target, the settings page) and with a stand-in engine; not yet installed for real.
- [ ] Phase 3b: Models, Dashboard and agent mode in the Coral app (`CoralEngine`, `CoralAgent`, the daemon's agent sessions and live stats), MCP servers in Settings → Coral. Mockup: `design/mockups/apps/CoralFramework.png`. Checked on a test shell with a stand-in engine (pages, a search, an edit allowed from its card); not with a real model.
- [ ] Phase 4: voice in the daemon (Settings → Coral → Listening/Speaking: Coral); dictation (hold or tap Super+K) with a floating island of controls, and edge waves in the shell's colors for dictation and Coral's voice. Mockup: `design/mockups/screens/Dictation.png`. Checked on a test shell (the island and waves drawn, a recording written down and handed to a stand-in wtype, the settings' preview); not yet with the microphone or typing into a real window.
- [ ] Phase 5: computer use for Coral's agent. Built: `coral/coral/computer.py` (screenshot through grim of the focused monitor, scaled to 1280 px with its offset kept so coordinates land; pointer through hyprctl's `movecursor` and ydotool, started on demand; keyboard through wtype; the window list and focus through hyprctl), only the latest screenshot kept in the context, every step asking even in yolo, `coral.computerUse` in Settings → Coral, the steps' rows in the Coral app. Checked with stand-ins for ydotool, wtype and hyprctl's dispatch (coordinates, keys, the asking, the message order); not yet with a model that sees, nor on the real pointer.
- [ ] Model settings in the Coral app: per model (context with its cost here, thinking, creativity, KV cache, longest reply, llama-server options; Reload now), the chat's model menu (Thinking, Model settings…) and cloud models' (reasoning effort, creativity, longest reply), kept by the daemon (`/coral/model-settings`, `/coral/plan`). Mockup: `design/mockups/apps/CoralModelSettings.png`. Checked on a test daemon and shell (saved and cleaned settings, a cloud request carrying them, the plan following context and memory, both panels drawn); not with a real model loading with them.
- [ ] Coral in control: while the agent uses the computer, the edge waves and a black island with the step and Stop (answering its questions too), Super+Shift+Escape (`coralStop`) stopping it at once (the running step killed), the sign hidden while each screenshot is taken (a hide/hidden handshake with the daemon), Settings → Coral rows. Mockup: `design/mockups/screens/ComputerUse.png`. Checked on a test shell with a mock model, a test daemon and stand-ins (the asking and working islands, Allow / Always, a screenshot taken by the daemon without the sign, Stop refusing what waited and killing a running step); not yet with a model that sees, nor on the real pointer.
- [ ] Images on ComfyUI: Coral installs its own ComfyUI (`coral image setup`, torch for the card) and runs it on demand; the Coral app's Images page (prompt, workflow, size, steps, seed, Improve with Coral, the live preview, the gallery) and Workflows & models (Reef's five: Z-Image Turbo, FLUX.2 klein 4B, Ideogram 4.6 with its caption written by Coral, Juggernaut XI, RealVisXL 5 Lightning; imports converted from the editor's format; one-click model downloads); pictures in chats (`make_image`, with Set as wallpaper and Open in Photos) and workflow changes asked first with a diff; Ollama prompt nodes answered by Coral; Settings → Coral → Images. The old ComfyUI folder's models and workflows moved in (`coral image import`). Mockup: `design/mockups/apps/CoralImages.png`. Checked on a test daemon and shell with the real ComfyUI: Ideogram 4.6 pictures from the API, the Images page and a chat (a mock model calling `make_image`; steps, live preview, the picture and its buttons), a workflow change asked with its diff and denied, the old workflows converted, Ollama's API answered. Not yet with a real chat model writing captions or choosing workflows, nor Z-Image, FLUX.2 or the SDXLs (their models aren't downloaded).

## M26 — First run (Project 5 in `docs/PLAN-additions.md`)
- [x] Mockups: `screens/Welcome.png` (hello, your look, your layout, Coral) and `parts/CoachMark.png` (on the Island, a key, a cay). Approved.
- [ ] The welcome sequence, the coach marks, `Config.firstRun`, `reef welcome`, Settings → About → Show the introduction again. Built (`services/FirstRun`, `modules/firstrun`): each step checked on a test shell with a new config (rendered, choices applied live, the bar preset written, finish and tour saved), the tour's targets (the bar's cays ringed; an off-screen Island skipped), and an older config marked done. The keyboard (Enter, Escape, Tab) and the first-start timing on a real login not yet by hand.

## M27 — Mods and the Store (Project 7 in `docs/PLAN-additions.md`)
- [ ] Phase 1: the SDK (`reef/sdk/`: `Reef`, `ModContext` with permission-checked calls, `ReefWidget`, `ReefCay`, `ReefTile`), `docs/SDK.md` and the template mod. Built and checked in a scratch shell.
- [ ] Phase 2: mods loaded locally (`services/Mods`, safe mode, Settings → Mods, `reef mods`). Built and checked in a nested Hyprland with a widget, a cay, a tile and broken mods; to be checked by hand. Mockup: `design/mockups/screens/Mods.png` (approved).
- [ ] Phase 3: presets and wallpapers from the store (`nnullbyte/ReefStore`). Built: `scripts/store.py`, `services/Store`, the Store app, trying a preset from the Island, `reef store`; checked in a nested Hyprland against the published catalog (install, try, keep, update, remove, offline, a wrong checksum); to be checked by hand. Mockup: `design/mockups/apps/Store.png` (approved).
- [ ] Phase 4: mods in the store. Built: packages signed by the store's workflow (`scripts/store.py`), the install dialog with permissions (asked again when an update adds one), `reef mod check|pack|publish`; checked in a nested Hyprland with a throwaway key and a stand-in `gh`; to be checked by hand once the store has its signing key (ARCHITECTURE → Store).
- [ ] Phase 5: the widget and cay maker with Coral. Built: `services/Maker`, `scripts/maker.py`, the panel and the live slot in edit mode, Change it in Settings → Mods; checked in a nested Hyprland with a stand-in daemon and with a local model; to be checked by hand. Mockup: `design/mockups/screens/Maker.png` (approved).
- [ ] Ratings in the Store. Built: an issue per item on ReefStore, `scripts/store.py ratings|rate`, the counts and thumbs in the Store app; checked in a nested Hyprland with a stand-in `gh`; to be checked by hand. Mockup: `design/mockups/apps/StoreRatings.png` (approved).

## M28 — Coral as a workspace
From a chat window to an agentic workspace: the agent behind it, then the app, then what extends it. Each leaves the shell and Coral runnable. "Scripted model" below is `coral/tests/fake.py`: a server that answers what a test tells it to.
- [x] Agent core (`coral/coral/`): the loop with a step limit, interrupting and adding to a turn, and loop detection (`agent.py`); four tools (`tools.py`); calls repaired, checked against the schema and asked again (`toolcall.py`); the chat template checked when a model loads, with tools through the prompt when it loses them (`template.py`); the context budget, cut output and compaction (`context.py`); a prompt that only grows, so the server's cache holds; a short system prompt with AGENTS.md (`prompt.py`); the bubblewrap sandbox (`sandbox.py`), undo with git checkpoints (`checkpoints.py`), the project's tests or build after changes (`verify.py`); run logs (`runlog.py`) and `coral eval` (`evals.py`).
- [x] Extension points: skills, commands, subagents and rules (`extras.py`), hooks (`hooks.py`), plugins (`plugins.py`), MCP servers with trust and tool filters (`mcp.py`), memory (`memory.py`), permission rules and the modes plan, build and auto (`permissions.py`), a model per task and providers, headless and scheduled runs (`headless.py`, `schedule.py`). `coral/tests` covers these and the core with a scripted model, in CI.
- [ ] The app: the sidebar by project, the prompt box, steps as lines, the side pane (Changes, Files, Terminal, Plan), sessions that go on in the background, Extensions, Scheduled, the settings. Checked in a nested Hyprland with a scripted model (asking, undo and redo, the terminal, `/` and `@`, half a screen wide, light and dark, Spanish); to be checked by hand.
- [ ] Images: the prompt box at the bottom, the carousel, fullscreen. Checked in a nested Hyprland with sample pictures and a stand-in for ComfyUI, and with a real picture (Ideogram 4.6, about a minute) that came first in the carousel; turning it and fullscreen with real pictures to be checked by hand.
- [x] Coral's mark, Bloom (`components/CoralMark`, `Shapes.bloom`, `design/logo/coral-mark-*.svg`): in the app, the Island, the Notch, search, voice mode and the app icon, with its colors and motion in Settings. Checked in a nested Hyprland, light and dark; the Notch's button not on screen.
- [ ] The web (`web.py`): `web_search` and `fetch`, with the addresses the model made up asking. Tested with local pages, on real sites and with Qwen4 35B-A3B (a page that told it to leak a file was ignored); the settings and steps were drawn offscreen, to be checked by hand in the app.
- [ ] With real models. Done with Qwen4 35B-A3B (UD-IQ4_XS, RTX 3080, CUDA): the twelve tasks of `coral eval` five times each, all passed (the last two rounds with the web on); real tasks in throwaway projects, a long session summed up, a scheduled run, stopping, two sessions at once. Left: the known issues in the changelog, a small model (Qwen3.5 2B passed two of three tasks; the message that misled it is reworded since), and a day of use.

## v1.0 release
Everything above is built. Before tagging `v1.0.0`:
- [x] A license (GPL-3.0-or-later), a user-facing README, the user guide (`docs/site/`), CONTRIBUTING, SECURITY, a CHANGELOG, issue and PR templates, and CI (`.github/workflows/checks.yml`: generated tokens, contrast, keybinds, the login screen build, the shell scripts, the package layout).
- [x] A stable PKGBUILD (`packaging/arch/stable`) that builds from the release tag.
- [ ] M5–M10 checked by hand and ticked.
- [ ] `./install.sh` run on a fresh Arch install, and a real login through Reef's SDDM theme.
- [ ] Tag `v1.0.0`, date the CHANGELOG, and publish the GitHub release with screenshots.
