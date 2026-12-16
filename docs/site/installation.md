# Installation

## Requirements

- **Arch Linux** or an Arch-based distribution (CachyOS, EndeavourOS, Manjaro…). The installer uses pacman and an AUR helper. On other distributions you can still run Reef, but you install its packages yourself (see [Other distributions](#other-distributions)).
- **Hyprland 0.57 or newer.** Reef's Hyprland config is written in Lua, which needs 0.57.
- **Quickshell 0.3.2 or newer.**
- An AUR helper, **paru** or **yay**, for the packages that aren't in the Arch repositories.

## Install with the installer

```bash
git clone https://github.com/ccorchooo/Reef
cd Reef
./install.sh
```

The installer lists what it's going to do and asks once, then asks for your password once (sudo, kept fresh while it runs) and goes through every step without stopping to ask again. If a step fails it says which one and the command that failed. Run it as yourself: started with `sudo`, it carries on as the user who ran it, and files an earlier root run left in your home are handed back to you. When it's done, log out, choose **Reef** in your login screen, and log in.

### What it installs

| Step | What happens |
| --- | --- |
| Packages | Hyprland, Quickshell, the portals, PipeWire, NetworkManager, Bluetooth, power profiles, clipboard history, screenshot and recording tools, kitty, fastfetch, starship, fonts and themes, through pacman and your AUR helper |
| The shell | Copied to `/usr/share/reef` and linked from `~/.config/quickshell/reef` |
| Fonts | Google Sans Flex, Google Sans Code and Material Symbols, installed for every app |
| Hyprland | Reef's whole Hyprland config in `~/.config/hypr`: gaps, rounded corners and spring animations, borders that follow the wallpaper, window rules, gestures, and a key for every part of the shell |
| Apps | kitty (see-through, in the wallpaper's colors), a starship prompt in rounded pills, a fastfetch greeting with the Reef logo, and hooks for fish and bash |
| Session | NetworkManager, Bluetooth, power profiles and PipeWire enabled; the **Reef** session added to your login screen |
| Login screen | Optional: Reef's SDDM theme, which is the lock screen itself (see [Lock and login](lock-and-login.md#the-login-screen)) |

Anything the installer replaces is kept next to it as `<name>.reef-bak.<date>`. What it installed is recorded in `~/.local/state/reef/`, so `reef update` and `reef uninstall` know which files are theirs.

### Installer options

| Option | What it does |
| --- | --- |
| `-y`, `--yes` | Don't ask; take the default answer everywhere |
| `-n`, `--dry-run` | Show what would happen and change nothing |
| `--link` | Point your config at this checkout so edits apply live (for working on Reef) |
| `--greeter` | Set up the login screen (SDDM) without asking, even over another display manager (it's the default answer either way) |
| `--no-greeter` | Leave the display manager alone |
| `--no-packages` | Don't install packages |
| `--no-apps` | Leave kitty, fastfetch, starship and the shell hooks alone |
| `--keep-hypr` | Leave `~/.config/hypr` alone (you load Reef's snippet yourself, see below) |
| `--prefix DIR` | For packagers: lay Reef out under `DIR` and stop |

`./install.sh --check` runs [`reef doctor`](cli.md#looking-after-reef), and `./install.sh --uninstall` removes Reef.

## Install as a package

`packaging/arch/` holds two PKGBUILDs:

- `packaging/arch/PKGBUILD` builds **reef-git** from the latest commit.
- `packaging/arch/stable/PKGBUILD` builds **reef** from the latest release tag.

```bash
cd packaging/arch/stable
makepkg -si
reef install --no-packages
```

The package puts the shell, the session, the login screen theme and the `reef` command in place system-wide. `reef install --no-packages`, run as yourself, then sets up your own Hyprland config, kitty, fonts and login screen.

## Keeping your own Hyprland config

If you already have a Hyprland config you want to keep, install with `--keep-hypr`. Reef still needs its own keys and its start command, so the installer prints the line to add to your `hyprland.lua`:

```lua
dofile("/usr/share/reef/hypr/reef.lua")
```

Without Reef's Hyprland config you lose its window rules, animations, live border colors and the keys for window management, so this is for people who know their way around Hyprland.

## Optional programs

`reef doctor` lists what's missing. These turn on extra features:

| Program | For |
| --- | --- |
| `cava` | The audio visualizer in the Island and the Pearl |
| `gpu-screen-recorder` | Screen recording |
| `hyprpicker` | The color picker |
| `whisper-cpp` | Coral listening on this computer, and the wake word |
| `piper-tts` | Coral speaking on this computer |
| `poppler` | PDF attachments in Coral |
| `libqalculate` | Units, functions and currencies in the search calculator (`=`) |
| `nvidia-utils` | GPU temperature and load on NVIDIA cards |
| `btop` | The system monitor (Ctrl+Shift+Escape, and the system widget) |
| `wtype` | Typing the newest clipboard entry |
| `sddm` | The login screen |

## Other distributions

Reef itself is plain QML and shell scripts, so it runs anywhere Hyprland 0.57+ and Quickshell 0.3.2+ do. The installer skips the package step when there's no pacman. Install the programs `reef doctor` lists with your package manager, then run `./install.sh --no-packages`.

## Updating

```bash
reef update
```

In a git checkout this pulls the latest Reef and refreshes the installed files. Files you've edited are left alone. `reef` on your PATH is the installed copy: `reef install` and `reef update` hand off to the checkout it was installed from (named in `~/.local/state/reef/install`, or in `/usr/share/reef/.checkout`), so they always install your checkout's latest. An installed copy older than this can't hand off yet: run your checkout's own `bin/reef install` once. If you installed the `reef-git` package, update it with your AUR helper first, then run `reef update`.

## Uninstalling

```bash
reef uninstall
```

This asks before putting back each file Reef replaced (from its `.reef-bak` copy), removes Reef's own files that you haven't changed, and offers to remove the session, the login screen and `/usr/share/reef`. Packages stay installed, since other things may use them, and so does your `~/.config/reef`.
