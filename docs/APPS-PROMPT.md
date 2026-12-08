# Prompt: Reef's essential apps and Dive

Build five lightweight apps for Reef (Clock, Weather, Calendar, Notes, Photos), a game overlay called **Dive**, and one shared window style that Settings and Coral use too.

Follow `CLAUDE.md`. Read `README.md`, `docs/DESIGN.md`, `docs/MOTION.md`, `docs/SURFACES.md`, `docs/ARCHITECTURE.md` and `docs/ROADMAP.md` first. Much of this already exists: reuse `services/` (Weather, Calendar, Countdown, Stopwatch, Recording, Screenshot, Audio, SystemStats, Performance, KeepAwake, Notifications, ActiveWindow) and the note and photo home widgets before writing anything new.

## How to work

- **Design first.** These screens aren't in the finished design. Start with Phase 0 and stop for my approval before writing shell code.
- One phase at a time. Keep the shell runnable, then stop and tell me what to check by hand.
- Add each phase to `docs/ROADMAP.md` as a milestone (M11 onward), and tick it only once it has been checked.
- Ask before adding any dependency not listed in `ARCHITECTURE.md`, and say what it's for and what happens without it.
- Testing: stay inside the repo, run with `qs -p ./reef`, and point `XDG_CONFIG_HOME`, `XDG_CACHE_HOME` and `XDG_DATA_HOME` at a throwaway folder. **Never send synthetic keys or clicks to my live session**, whatever `ARCHITECTURE.md` suggests. Use IPC and screenshots, and ask me to do the clicking. Ask before replacing the running shell.
- Run the existing checks (generated tokens, contrast, keybinds, login screen build).

## Rules for everything here

- Lightweight: nothing is built or polled while closed or hidden.
- Each app is in search, has a desktop entry, an IPC target, a `reef` command and its own settings in Settings.
- Tokens and `Motion` only. Keyboard-reachable, labelled, at least 4.5:1 contrast, respects Reduce motion, zoom and Performance mode.
- Never lose my files: delete means move to trash, and writes are atomic.

## Phase 0: design

Write the specs into `SURFACES.md` (and `MOTION.md`, `tokens.json` where needed) and make HTML mockups in `design/mockups/html/` for the shared window, each app, the weather scenes and Dive. Show me the mockups.

## Phase 1: shared app window

Extract one component from `reef/settings/Settings.qml`: sidebar with search and grouped rounded cards with tinted icons, larger text, big page title, and the zoom resize handling. Move Settings onto it with no visible change, then restyle the Coral app (`modules/coral/CoralApp.qml`) to match without losing any of its features.

## Phase 2: Dive, the overlay

An overlay over the game that dims the screen and shows movable cards. Toggle with Super+G; move window grouping to a free key and confirm with `hypr/check-binds.lua`. Each card can be turned on or off, and **pinned** so it stays after Dive closes, click-through.

**2a. Overlay and cards**
- Capture: screenshot, record, mic mute, save the last 30 seconds (`gpu-screen-recorder` replay; hide it if unavailable).
- Audio: volume per app, output and input device.
- Performance: CPU, GPU, memory, temperatures. FPS only if MangoHud can supply it (ask first).
- Music, quick note, timer, Coral.
- Status: clock, play time, break reminder, controller and headset battery.

**2b. Game tools**
- Game mode: Do not disturb, keep awake, performance power profile, desktop effects off. Restores the previous state, including after a shell restart or crash.
- Per-game profiles (by window class): pinned cards, volumes, crosshair, game mode.
- Clips strip: latest captures to copy, trim (ffmpeg) or trash.
- Crosshair: a few shapes and colors, click-through.
- Pin a window: float a guide or video over the game.
- Task card: heaviest processes, and force-quit with a confirmation.

**2c. Game launcher and controller**
- Launcher: installed Steam and Heroic games plus desktop entries in the Game category, recent first, with cover art from local files, search, and launch.
- Controller: open and fully drive Dive with a gamepad (d-pad and stick to move, A to select, B to back, bumpers to switch cards), including the launcher. The open button is configurable, since Steam also uses the Guide button. Handle hot-plugging, and don't let input reach the game while Dive is open if that can be done safely. Quickshell likely has no gamepad API, so research the smallest helper and ask me before adding it.

Check on a real fullscreen game: Dive appears above it, takes the mouse from a game that locks the pointer and gives it back, and note what pinned cards cost in latency.

## Phase 3: Clock

Alarms (repeat days, snooze, sound), several named timers, stopwatch with laps, world clocks. Running timers and alarms show in the Island. State survives a shell restart, and a missed alarm sends a notification. Say plainly in the docs that alarms don't wake a suspended PC.

## Phase 4: Notes

Plain Markdown files in a folder I choose (it may be an Obsidian vault, so don't add files or metadata to it). List, search, pin, autosave, and pick up outside changes without overwriting them. The home widget can show a pinned note; migrate the text of existing note widgets. "Summarize with Coral" on a note.

## Phase 5: Weather

- Switch from wttr.in to **Open-Meteo** everywhere: the app, the home widget and the login screen (`services/weather.js`, `sddm/shims/services/Weather.qml`). Show its attribution. It can't guess a location, so search for a city on first run and carry over the current `home.weatherLocation`.
- Current conditions, hourly, 10 days, details (feels like, wind, humidity, UV, rain chance, sunrise and sunset), saved cities.
- **Living backdrop**, in the spirit of the iPhone weather app: the sky follows real sunrise and sunset, with moon phase and twinkling stars; clouds drift at the real wind speed; rain slants with the wind and splashes on cards; snow settles on cards; fog layers; lightning in storms; parallax with the mouse; conditions crossfade; dragging along the hourly forecast previews the sky at that hour.
- It must stay smooth and cheap: stop when hidden, go still with Reduce motion, simplify in Performance mode. Compare particles and shaders and ask before adding a shader build tool.
- Add a debug IPC to force any condition and time of day, so I can review every scene.

## Phase 6: Calendar

Month, week and agenda views. Create, edit and delete local events (with repeats and reminders), stored as `.ics` in Reef's data folder. Linked `.ics` sources stay read-only and each gets a color. No Google or CalDAV sync.

## Phase 7: Photos

- Pictures, screenshots and recordings by date; a viewer with zoom and slideshow.
- **Albums are folders on the computer.** I choose the root folders. Creating, renaming and moving changes the real files, with undo for moves.
- Crop and rotate, saving a copy by default.
- Set as wallpaper, send to Shelf, copy, trash.
- Thumbnails are cached and loaded lazily. No face recognition or cloud. Ask before adding video playback support.

## Out of scope

Discord voice overlay, ping graph, notification summary after playing, online calendar sync.
