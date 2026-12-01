# Settings

![The Settings app](../../design/mockups/screens/Settings.png)

Open Settings with `Super + ,`, "Settings" in search or the Dock, the control center's Settings button, or `reef settings [page]`. Every change saves at once. **Search settings** at the top of the sidebar finds any setting by name.

Everything in Settings is also in `~/.config/reef/config.json`; see [Configuration files](configuration.md).

## Personalize

### Look
`reef settings look`

- **Wallpaper**: a preview, the colors Reef found in it, Change wallpaper, and "Use static color" to pick one color instead.
- **Palette**: the wallpaper, or a classic palette.
- **Colorfulness**: Mono, Neutral, Tinted, Vivid or Deep.
- **Theme**: Auto, Light or Dark.
- **Transparency**: Solid or Frosted.
- **Home logo**: Reef, your distro's logo, or your own picture, on the home button and the lock screen.
- **Apps**: Frosted apps, the terminal logo, tinted app icons, and whether kitty, GTK and Hyprland's borders follow Reef's colors.
- **Draw the wallpaper** (on by default; turn it off if another program draws it).

See [Colors and themes](theming.md).

### Widgets
The widgets on the home screen with their sizes, buttons to add each kind, Edit home and Reset widgets, and the clock's options. See [Home screen](home.md).

### Bar & Island
The bar's switches, cay order, Spotlight sources, clock format and workspace count; the Island's peek, color and activities; home (weather location and unit, wiggle while editing); notifications, the OSD and toasts; search (calculator, run, commands, files); clipboard size, focus lengths and calendars.

### Lock screen
A live preview; the Locked and Password looks; the clock's style and color or the Pearl's face, shape and color; the side windows' widgets; the background; the login screen; and when to lock. See [Lock and login](lock-and-login.md).

### You
Your picture, its shape, your name, and whether your login shows under it.

## Connections

### Network
Wi-Fi networks and wired connections, with a button for advanced settings.

### Bluetooth
Paired devices first (click to connect or disconnect), then **Pair new device**, which scans for devices nearby.

## Device

### Displays
Every monitor, with **Use this display**, then per monitor: the bar and its position, the Island, home widgets and rounded corners. Also Night light and its warmth.

### Sound
Outputs, volume, the microphone, and **Sounds**: Reef's interface sounds, their volume, and a switch for each.

### Keyboard & shortcuts
Your keyboard layouts (add, reorder, remove; `Super + Space` cycles them), whether the bar shows the layout, and every shortcut.

### Power & performance
- **When idle**: lock, screens off and sleep times, on power and on battery.
- **Performance mode**: Off, On battery, or On. While on, it turns off blur, shape morphs, the visualizer, live thumbnails, the edit-mode wiggle and the Pearl's hop.
- Each of those effects on its own, the visualizer's frame rate, the low-battery level, and Reef's authentication dialog.

## Apps & Coral

### Apps
**Default apps** for each kind of file, the **Dock**'s pins and their order, and **Apps in search**, where you can hide apps.

### Coral
Where chat, listening and speaking run; the local server; the cloud endpoint, key and models; actions; voice and the wake word. See [Coral](coral.md).

## System

### Accessibility
**Reduce motion**, **animation speed**, **Zoom** (75–150%: the whole shell at once), and separate text size, spacing and corner roundness.

### About
Reef's version, your system, the Quickshell and Hyprland versions, and where the settings file lives.
