# Configuration files

Almost everything can be set in [Settings](settings.md). This page is for when you want to edit files, script changes, or keep your setup in a dotfiles repository.

## Where things live

| Path | What it is |
| --- | --- |
| `~/.config/reef/config.json` | Every Reef setting |
| `~/.config/reef/keys/cloud` | Coral's cloud API key, if you saved one (mode 600) |
| `~/.config/hypr/` | Reef's Hyprland config |
| `~/.config/hypr/user/` | **Your** Hyprland changes; Reef never replaces them |
| `~/.config/quickshell/reef` | Link to the shell |
| `~/.local/share/reef/` | Coral's conversations and voice models |
| `~/.local/state/reef/` | What the installer installed and backed up |
| `~/.cache/reef/` | Caches (album art and so on) |
| `/usr/share/reef/` | The installed Reef |

## config.json

The shell reads `~/.config/reef/config.json` and reloads it live when it changes. Settings writes to it, and you can edit it by hand (`reef config edit`).

The easiest way to change one value is the `reef` command:

```bash
reef config get bar.unified
reef config set bar.unified true
reef config set look.colorfulness deep
reef config set controlCenter.tiles '["wifi", "bluetooth", "dnd"]'
reef config path
```

Values are read as JSON (numbers, `true`/`false`, lists, objects); anything that isn't JSON is taken as a plain string. `reef config set` needs the shell running.

The main groups:

| Key | What's in it |
| --- | --- |
| `look.*` | `palette`, `colorfulness`, theme, `transparency`, `wallpaper` (empty: Reef's own), `staticColor`, `drawWallpaper`, `tintIcons`, `frostedApps` |
| `bar.*` | `cays` (order), `unified`, `statusKeyboard`, `spotlight.*` |
| `monitors.<name>.*` | Per monitor: bar, its position, Island, home widgets, rounded corners, `disabled` |
| `home.*` | `layouts` (each monitor's widgets), `weatherLocation`, `temperatureUnit`, `wiggle` |
| `controlCenter.*` | `tiles` (shown, in order) and `sizes` (`small` or `large`) |
| `lock.*` | `face`, `password`, `background`, `clock.*`, `pearl.*`, `windows.*` |
| `greeter.*` | The login screen's look |
| `search.*` | `files`, `calculator`, `run`, `commands` |
| `keyboard.*` | `layouts` (`[{ "layout": "us", "variant": "" }]`), `options` |
| `idle.*` | `enabled`, `lockMinutes`, `screenOffMinutes`, `suspendMinutes`, `suspendOnBatteryMinutes`, `whileMedia` |
| `performance.*` | `mode` (`off`, `battery`, `on`), blur, shape morphs, visualizer, live thumbnails |
| `sounds.*` | `enabled`, `volume`, and one switch per sound |
| `coral.*` | `chat`, `listen`, `speech` (`local` or `cloud`), `local.*`, `cloud.*`, `agentMode`, `workspace.*`, `actions`, `voice`, `wake`, listening thresholds |
| `appTheme.*` | kitty, GTK, fastfetch |
| `recordings.*` | `folder` (default `~/Videos/Recordings`), `fps` |

For the full list with defaults, see `reef/services/Config.qml`, where each setting is declared with a comment.

## Hyprland

Reef ships a complete Hyprland config in `~/.config/hypr`, written in Lua (Hyprland 0.57+). **Don't edit Reef's files**: `reef update` refreshes them. Your changes go in `~/.config/hypr/user/`, which is loaded last and never replaced:

- **`user/variables.lua`** changes Reef's defaults: input, apps, look, monitors, cursor, autostart, keys. Name only what you change; tables merge key by key.
- **`user/user.lua`** is for anything else, in plain Hyprland Lua: your own binds, window rules, device settings.

```lua
-- ~/.config/hypr/user/variables.lua
return {
    input = { layout = "us,es", touchpad = { natural_scroll = false } },
    apps = { terminal = "kitty", browser = "firefox" },
    monitors = {
        { output = "DP-1", mode = "2560x1440@165", position = "0x0", scale = 1 },
    },
    cursor = { theme = "Bibata-Modern-Classic", size = 24 },
}
```

Hyprland reloads when a file changes, so edits apply as soon as you save.

## Changing keys

Keys are set in `user/variables.lua` too:

- **`shellKeys`** changes the keys for Reef's surfaces (search, the Island, the control center…). The names are in `/usr/share/reef/hypr/reef.lua`.
- **`keys`** changes the window manager's keys (terminal, close, workspaces…). The names are in `~/.config/hypr/reef/variables.lua`.

```lua
return {
    shellKeys = {
        coral = "SUPER + K",          -- Coral on Super+K
        search = "SUPER + F1",        -- search on a key instead of a Super tap
    },
    keys = {
        browser = "SUPER + SHIFT + W",
    },
}
```

Set a key to `false` to turn it off. After changing keys, run `reef doctor` to make sure no two binds share a key.

To bind something of your own, or free one of Reef's keys first, use `user/user.lua`:

```lua
hl.unbind("SUPER + W")
hl.bind("SUPER + W", hl.dsp.exec_cmd("chromium"))
```

## Working on Reef

`./install.sh --link` points your config at a git checkout, so edits apply live. `qs -p ./reef` runs the shell from the checkout directly. See [CONTRIBUTING.md](../../CONTRIBUTING.md).
