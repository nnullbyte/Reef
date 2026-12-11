# Changelog

All notable changes to Reef are listed here. Reef follows [Semantic Versioning](https://semver.org).

## [Unreleased]

### Added
- **New cays**: System Menu, Date, Wi-Fi, Bluetooth, Sound, Battery, Notifications, Keyboard and Power, each one thing from the Status cay as its own cay. Wi-Fi, Bluetooth, Sound, Battery, Date and System Menu grow into their quick menu like the Clock. The Status cay leaves out anything that has its own cay.
- **Battery menu**: the charge, time left and the power mode. **System menu**: About, Settings, Edit home, Lock, Sleep, Restart, Log out, Power off.
- `reef run batteryMenu` and `reef run systemMenu`.
- **Bar components**: add more bars from presets (Bar, Menu Bar, Dock, Panel, Empty) in Settings → Bar & Island → Bars, each with its own edge, width (full or fit) and alignment, style (separate or unified), floating or attached backdrop, surface (theme, solid, frosted, clear), visibility (always, hide over windows, auto-hide) and reserved space. Your bar becomes the main component and looks the same.

### Fixed
- **Typing**: after a click on the desktop with a Note widget on it, the keyboard no longer stays stuck on the desktop (typing went nowhere until search was opened and closed).

## [1.1.0] - 2026-12-10

### Added
- **Clock**: alarms, several timers, the stopwatch and world clocks, with alarms ringing on the Island (Stop, Snooze) even with the app closed. Opens from search, the calendar menu, the clock widget and `reef clock`.
- **Weather**: forecasts for your saved cities under a living sky that follows the real sun, moon, clouds, rain and snow. The widgets, the lock screen and the login screen use the same forecast (Open-Meteo). `reef weather`.
- **Notes**: Markdown notes in a folder you choose (an Obsidian vault works), saved as you type, with pins, search and Summarize with Coral; the home screen's note can show a pinned note. `reef notes`.
- **Photos**: pictures, screenshots and recordings by date, albums that are your real folders (new, rename, move, with Undo), a viewer with zoom, a filmstrip and a slideshow, and crop, straighten, rotate and flip saved as a copy. Set as wallpaper, Add to Shelf, Copy and Trash. Opens from search, the Dock, the photo widget, Settings → Look and `reef photos`.
- **Calendar**: month, week and agenda views; events in your own Personal calendar (an `.ics` file) with repeats and reminders; linked `.ics` files, folders and links, read-only, each in its own color. Opens from search, the Dock, the calendar quick menu, the clock and date widgets, and `reef calendar`.
- A soft typing tick for each character of the lock screen's password (and a lower one for erasing), with its own switch in Settings → Sound; the login screen ticks too when SDDM's greeter has QtMultimedia.
- Settings → Lock screen → Windows: the windowed password edited in place, a scaled copy of the real windows where you click to align your window, select, drag and resize widgets, and add new ones.
- **Dive**, the game overlay (`Super + G`): capture, audio, clips, a crosshair, a pinned window, tasks, game mode with profiles, and a library of your Steam and Heroic games that a controller can drive. Window grouping moved to `Super + Alt + G`.
- **New cays**: Clock, Tray (background apps), Window (the focused window, with pin, float, fullscreen and close), System Monitor (live graphs), Toggles (up to five control-center toggles), Lyrics and Space. Cays that don't fit fold away instead of overlapping.
- **The bar on any edge**: top and right as well as bottom and left, per monitor.
- **Island style → Notch**: the Island hanging from the top edge, sitting in a top bar's line.
- **Special workspaces** in the bar: while one is shown, the workspace numbers blur behind a list of them with their apps.
- **Music** (`Super + M`) and **Messaging** (`Super + D`) special workspaces.
- Edit mode's **wallpaper switcher**, and adding widgets from tiles that follow the pointer to where they go.

### Changed
- Cays have plain names and no descriptions: Apps, Home, Now Playing, Tray, Window, System Monitor, Toggles, Lyrics and Space (with Workspaces, Clock and Status as before).
- **Edit mode** is a row of small islands (Home widgets, Control center, Bar, Wallpaper, Settings, Done) in place of the bar.
- Home is `Super + H` and the Island `Super + I` only (`Super + D` and `Super + M` open Messaging and Music).

### Fixed
- **Installer**: `reef install` no longer stops silently after printing the version when no other display manager is enabled, so the session, the shell and the login screen are set up again. It shows its plan and asks once, asks for the password once up front and keeps sudo fresh (no more "permission denied" halfway), says which step failed and why, hands back files an earlier `sudo ./install.sh` left owned by root, carries on as your user when started with sudo, offers to install SDDM if it's missing, and accepts every install option straight from `./install.sh` (`--greeter`, `--no-packages`, …).
- **Bar on the left**: the Status cay's quick menus open to the right of the column instead of above it.
- **Unified bar**: the cays on it are solid; with Frosted only the backdrop is glass, at a lighter frost.
- **Top-left corner**: clicks there reach the desktop and windows again (the bar's closed app menu was still catching them).
- **OSD**: sliding away it no longer leaves a blurred rectangle behind with Frosted transparency; nor do toasts, the control center, the home menu or the switcher.
- **Panels push the bar**: the middle cays move aside too instead of being covered, opening the control center no longer folds cays away, and a bar too full to make room isn't pushed (the setting says "Not enough room on the bar").
- Bluetooth devices connecting and reconnecting reliably.
- Login screen (SDDM) errors.

## [1.0.0]

The first release: a complete desktop shell for Hyprland 0.57+ and Quickshell 0.3.2+.

### The desktop
- **The bar**: four cays (Dock, Navigator, Spotlight, Status) with live data, quick menus that grow out of the Status cay (calendar, Wi-Fi, Bluetooth, audio), reorderable cays, an optional workspaces cay, a unified bar, and the bar on the left, per monitor.
- **The Island**: live activities (recording, screen sharing, microphone and camera in use, battery, Bluetooth, timer, stopwatch, media, keep awake, notification progress, upcoming events, focus sessions, Coral), a second activity beside it, notifications with inline reply, and the Now, Shelf, Clipboard, Tools and Coral tabs.
- **Control center**: notifications, sixteen quick tiles that can be added, removed, resized and reordered in place, and volume and brightness sliders. A floating OSD and toasts.
- **Search**: apps, commands, settings, files, a calculator (with qalc), running commands, and Ask Coral.
- **Workspace overview** with live thumbnails, and an **Alt+Tab switcher**.
- **Home screen**: eleven widgets (clock, weather, music, lyrics, system, calendar, date, battery, note, photo, apps) in three sizes, and edit mode with a snapping grid.
- **Lock screen**: six clock styles or the Pearl, minimal or windowed password with lock widgets, shaped password characters, lock on lid close and before sleep.
- **Login screen**: the lock screen as an SDDM theme, with its own look if you want it.
- **Power actions**, a **polkit dialog**, and **idle** locking, screen off and sleep.
- **Settings app** with fifteen pages and settings search.

### Coral
- Chat with any OpenAI-compatible service, local or cloud, in the Island and in a full app with saved conversations, attachments (images, text, PDFs), editing, regenerating and reasoning.
- Voice mode with whisper.cpp and piper locally, or cloud speech, and an optional "Hey Coral" wake word.
- Actions Coral can offer as buttons, which run only when pressed.

### Look and feel
- A wallpaper of its own, drawn by Reef until you pick another (or turn drawing off for another wallpaper program).
- Colors from the wallpaper with five levels of colorfulness, eight classic palettes, light, dark or automatic, and a Frosted material.
- Material 3 Expressive springs throughout, with Reduce motion, animation speed and a shell-wide zoom.
- Interface sounds, Performance mode, multi-monitor support, and text contrast of at least 4.5:1 everywhere.
- kitty, GTK apps, fastfetch, starship and Hyprland's borders follow the colors live.

### Installing
- `./install.sh` and the `reef` command install the whole desktop (packages, the shell, Hyprland's config, apps, fonts, the session and the login screen), with `reef update`, `reef doctor` and `reef uninstall`.
- `reef` drives every part of the shell from the terminal.
- PKGBUILDs for `reef` and `reef-git`.

[Unreleased]: https://github.com/ccorchooo/Reef/compare/v1.1.0...HEAD
[1.1.0]: https://github.com/ccorchooo/Reef/compare/v1.0.0...v1.1.0
[1.0.0]: https://github.com/ccorchooo/Reef/releases/tag/v1.0.0
