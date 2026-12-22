# Getting started

You've installed Reef and logged in to the **Reef** session. This page walks through what you see and the handful of keys worth learning first.

## The welcome

The first time Reef starts, it welcomes you over the desktop: pick a wallpaper and colors, a shape, a bar layout and whether to show the Island, and where Coral runs. Everything applies as you choose it. At the end, **Take the tour** shows a few tips, one at a time, pointing at the real things. To see it all again, use **Settings → About → Show the introduction again**, or run `reef welcome` (`reef welcome tour` for the tips alone).

## What's on the screen

![The home screen](../../design/mockups/screens/Home.png)

- **The bar** runs along the bottom as four pills called *cays*. From left to right: the **Dock** (your apps), the **Navigator** (home, search, workspaces), the **Spotlight** (whatever is live: music, a timer, your next meeting, or the weather) and, at the far end, **Status** (clock, network, sound, battery). Click anywhere on Status to open the control center.
- **The Island** is the black pill at the top center. It shows what's happening (music, a timer, a recording, a download) and opens into tabs. Over an app it hides; point at the top center to bring it down.
- **Home widgets** sit on the wallpaper: a clock, the weather, music and system stats by default.
- **The screen's corners are rounded**, on every monitor.

## Ten keys to start with

| Keys | What they do |
| --- | --- |
| Tap `Super` | Search: apps, files, settings, commands, math |
| `Super + Return` | Terminal |
| `Super + Q` | Close the window |
| `Super + 1` … `0` | Go to a workspace |
| `Super + Tab` | Workspace overview |
| `Super + N` | Control and notification center |
| `Super + I` | Open the Island |
| `Super + ,` | Settings |
| `Super + L` | Lock |
| `Super + /` | Every shortcut |

The full list is in [Keybinds](keybinds.md).

## Five things to try

1. **Set your wallpaper.** Right-click the desktop → **Change wallpaper**. The whole desktop recolors itself from it, terminal and window borders included. Settings → Look changes how colorful it is.
2. **Arrange your home screen.** Press `Super + Shift + E`. Drag widgets from the panel onto the desktop, move them around the grid, click one to change its size and options. Press **Done** when you're finished. See [Home screen](home.md).
3. **Arrange the control center.** Open it with `Super + N` and press the pencil (Edit) button. Drag tiles to reorder them, click one to make it small or large, and add the ones you want. See [Control center](control-center.md).
4. **Play some music.** The Spotlight cay and the Island pick it up. Hover the Island for its controls, or press `Super + I` for the full player.
5. **Set up Coral.** To run it on this computer, build its engine with `reef coral setup` and download a model in the Coral app → Models (`Super + Shift + C`). If you run Ollama or another local model server, Coral already works: press `Super + C`. For a cloud service, add its endpoint and key in Settings → Coral. See [Coral](coral.md).

## Getting help

- `reef doctor` in a terminal checks for missing programs and broken config.
- [Troubleshooting](troubleshooting.md) covers the common problems.
- Bugs and ideas go to [GitHub issues](https://github.com/ccorchooo/Reef/issues).
