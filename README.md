<div align="center">

<img src="design/logo/reef-mark-color.svg" width="96" alt="Reef logo">

# Reef

**A desktop that moves like it's alive and looks like it was made with care.**

A complete desktop shell for [Hyprland](https://hypr.land), built with [Quickshell](https://quickshell.org).

[![Checks](https://github.com/ccorchooo/Reef/actions/workflows/checks.yml/badge.svg)](https://github.com/ccorchooo/Reef/actions/workflows/checks.yml)
[![License: GPL-3.0-or-later](https://img.shields.io/badge/license-GPL--3.0--or--later-blue)](LICENSE)
![Hyprland 0.57+](https://img.shields.io/badge/Hyprland-0.57%2B-58e1ff)
![Quickshell 0.3.2+](https://img.shields.io/badge/Quickshell-0.3.2%2B-7aa2f7)

[Install](#install) · [Documentation](docs/site/index.md) · [Keybinds](docs/site/keybinds.md) · [Changelog](CHANGELOG.md) · [Contributing](CONTRIBUTING.md)

<img src="docs/screenshots/reef-1.5-desktop.jpg" alt="A real Reef 1.5 desktop: a city at dusk as the wallpaper, a clock, music and photo widgets, a menu bar along the top with the black Island at its center, and the Dock, weather, search and workspaces cays along the bottom">

<sub>Reef 1.5 on a real desktop.</sub>

</div>

Reef takes its motion and shapes from **Material 3 Expressive** and its restraint from **Apple**. The playfulness goes into how things move and what shape they take; color and density stay calm. Colors come from your wallpaper, every animation is an interruptible spring, and every feature has a setting, per monitor where it makes sense.

It isn't a bar plus a few widgets. Reef is the whole desktop: the bar, the notification server, the lock and login screens, the launcher, the overview, the window switcher, the control center, the home screen, a Settings app, and Coral, an AI assistant that runs on your own machine or in the cloud.

## Highlights

| | |
| --- | --- |
| **The Island** | A black pill at the top of the screen for live activities: media, timers, recordings, the microphone in use, downloads, the next meeting. It opens into tabs: **Now**, **Shelf** (drag files in and out), **Clipboard**, **Tools** (calculator, emoji, color picker, screenshots, screen recording) and **Coral**. |
| **Bars and cays** | Bars made of separate pills, the cays: the **Dock**, the **Navigator** (home, search, workspaces), the **Spotlight** (whatever is live right now), **Status** and single-purpose ones (Wi-Fi, Battery, a System Menu…). Add as many bars as you like from presets (Bar, Menu Bar, Dock, Panel) on any edge, each with its own height, width, style and surface, and drag cays between them in edit mode. |
| **The Pearl** | The round form of the Island. It holds the clock on the lock screen, sits behind the power actions and pulses while Coral speaks. |
| **Tide panels** | Full-height panels that grow out of the screen edge: the control and notification center (sixteen tiles you can arrange) and edit mode for the home screen. |
| **Home widgets** | Clock, weather, music, lyrics, system, calendar, date, battery, note, photo and apps, each Small, Medium or Large, snapping to a grid. |
| **Lock and login** | A lock screen with tucked-together Pixel-style clocks or the Pearl, password dots that bloom into shapes, and side windows of lock widgets. The SDDM login screen is the same surface. |
| **Coral** | An assistant that runs on your own computer (llama.cpp) or through any OpenAI-compatible service. Chat in the Island, voice mode with an optional wake word, and an app where it works in your projects: it edits, runs commands in a sandbox, searches the web and makes pictures, with undo and asking first. |
| **Color** | Material 3 colors from the wallpaper in five levels of colorfulness, or a classic palette (Gruvbox, Catppuccin, Nord, Tokyo Night, Rosé Pine, Everforest, Solarized, Dracula). Light, dark or automatic. kitty, GTK apps and Hyprland's borders follow along live. |
| **Make it yours** | Right-click anything for a Pixel-style menu, move the Island left, center or right (it steps out of the way of whatever's there), save the whole setup as a preset with its wallpaper, or reset any part of it. |
| **Everything else** | Search with a calculator and command runner, a GNOME-style workspace overview, an Alt+Tab switcher, OSDs, toasts, a polkit dialog, power actions, idle and sleep, keyboard layouts, multi-monitor, and a `reef` command for all of it. |

<table>
<tr>
<td><img src="design/mockups/screens/ControlCenter.png" alt="The control center"></td>
<td><img src="design/mockups/screens/Lock.png" alt="The lock screen with the Pearl"></td>
</tr>
<tr>
<td><img src="design/mockups/screens/Search.png" alt="Search growing out of the Navigator cay"></td>
<td><img src="design/mockups/screens/Workspaces.png" alt="The workspace overview"></td>
</tr>
</table>

## Install

Reef targets **Arch Linux** and its derivatives (CachyOS, EndeavourOS, …) with **Hyprland 0.57+** and **Quickshell 0.3.2+**.

```bash
git clone https://github.com/ccorchooo/Reef
cd Reef
./install.sh
```

The installer shows its plan, asks once (and for your password once), and keeps a backup of everything it replaces (`*.reef-bak.<date>`). It sets up:

- **Packages** through pacman and your AUR helper (paru or yay).
- **The shell**, in `/usr/share/reef`, linked from `~/.config/quickshell/reef`.
- **Hyprland's config** in `~/.config/hypr`. Your own changes go in `~/.config/hypr/user/`, which Reef never touches.
- **kitty, starship and fastfetch**, themed to follow the wallpaper.
- **The Reef session** for your display manager and, if you want it, **Reef's SDDM login screen**.

Useful options: `--yes` takes the defaults, `--dry-run` shows the plan without changing anything, `--no-packages` skips pacman, `--keep-hypr` leaves your Hyprland config alone. `./install.sh --help` lists them all.

From the AUR-style package instead: `cd packaging/arch && makepkg -si` (builds `reef-git`), then run `reef install --no-packages` as yourself.

Then log out, pick **Reef** in your login screen, and tap **Super**.

Full guide: [Installation](docs/site/installation.md).

## First steps

| Keys | What they do |
| --- | --- |
| Tap `Super` | Search apps, files, settings and commands |
| `Super + ,` | Settings |
| `Super + N` | Control and notification center |
| `Super + I` | Open the Island |
| `Super + Tab` | Workspace overview |
| `Super + C` | Coral |
| `Super + Shift + E` | Edit the home screen |
| `Super + L` | Lock |
| `Super + /` | Every shortcut |

All of them: [Keybinds](docs/site/keybinds.md).

## The `reef` command

```bash
reef help        # everything it does
reef settings    # open Settings (or a page: reef settings look)
reef config set bar.unified true
reef record      # record the screen; reef record stop
reef doctor      # what's missing or wrong
reef update      # get the latest Reef; if it doesn't start, the one you had comes back
reef uninstall   # remove Reef and put back what it replaced
```

Full reference: [The reef command](docs/site/cli.md).

## Documentation

The user guide is in [`docs/site/`](docs/site/index.md): installation, a tour of every surface, Settings, Coral, theming, configuration, the CLI and troubleshooting.

The design itself is in [`docs/`](docs): [DESIGN.md](docs/DESIGN.md) (the brand book), [MOTION.md](docs/MOTION.md), [SURFACES.md](docs/SURFACES.md) and [ARCHITECTURE.md](docs/ARCHITECTURE.md). Every mockup is in [`design/mockups/`](design/mockups/README.md).

## Repository map

```
reef/            the Quickshell config: shell.qml, services/, modules/, components/, theme/, settings/
bin/reef         the reef command: drives the shell, installs and updates it (bin/tui.sh: that part's screen)
hypr/            Reef's Hyprland snippet and the whole Hyprland config around it
config/          kitty, fastfetch, starship, fish and bash hooks
sddm/  session/  the login screen (built from the lock screen) and the Reef session
design/          tokens.json, logo, fonts and mockups
docs/            the design spec, and the user guide in docs/site/
packaging/arch/  PKGBUILDs
```

## Contributing

Bug reports, ideas and pull requests are welcome. Read [CONTRIBUTING.md](CONTRIBUTING.md) first: Reef has a finished design, and changes follow it.

## Credits

Built on [Quickshell](https://quickshell.org) and [Hyprland](https://hypr.land). The wallpaper-driven colors were inspired by [Caelestia](https://github.com/caelestia-dots/shell). Material 3 Expressive is by Google.

## License

Reef is free software under the [GNU General Public License v3.0 or later](LICENSE).

Bundled fonts keep their own licenses: Google Sans Flex and Google Sans Code under the SIL Open Font License 1.1, Material Symbols Rounded under Apache 2.0 (see [`design/fonts/`](design/fonts)).
