# Changelog

All notable changes to Reef are listed here. Reef follows [Semantic Versioning](https://semver.org).

## [Unreleased]

### Fixed
- **Installer**: `reef install` no longer stops silently after printing the version when no other display manager is enabled, so the session, the shell and the login screen are set up again. It shows its plan and asks once, asks for the password once up front and keeps sudo fresh (no more "permission denied" halfway), says which step failed and why, hands back files an earlier `sudo ./install.sh` left owned by root, carries on as your user when started with sudo, offers to install SDDM if it's missing, and accepts every install option straight from `./install.sh` (`--greeter`, `--no-packages`, …).
- **Bar on the left**: the Status cay's quick menus open to the right of the column instead of above it.
- **Unified bar**: the cays on it are solid; with Frosted only the backdrop is glass, at a lighter frost.

### Added
- A soft typing tick for each character of the lock screen's password (and a lower one for erasing), with its own switch in Settings → Sound; the login screen ticks too when SDDM's greeter has QtMultimedia.
- Settings → Lock screen → Windows: the windowed password edited in place, a scaled copy of the real windows where you click to align your window, select, drag and resize widgets, and add new ones.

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

[1.0.0]: https://github.com/ccorchooo/Reef/releases/tag/v1.0.0
