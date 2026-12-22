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
- **Menus**: Icons in menus and Compact menus, for every right-click menu.

See [Colors and themes](theming.md).

### Widgets
The widgets on the home screen with their sizes, buttons to add each kind, Edit home and Reset widgets, the clock's options, wiggle while editing, and the weather's places and unit. See [Home screen](home.md).

### Bars
Your bars, each with every option (edge, height, width, style, surface, visibility, reserve space) and its cays; Add bar from a preset; the cays' own options (clock format, Spotlight sources, workspace count, the Dock's magnify); Now Playing. See [The bar](bar.md).

### Island
Its style (Island or Notch), **Position** (Left, Center, Right), **Move out of the way**, color, peek, hiding over apps, and which live activities it shows. See [The Island](island.md).

### Lock screen
A live preview; the Locked and Password looks; the clock's style and color or the Pearl's face, shape and color; the side windows' widgets; the background; the login screen; and when to lock. See [Lock and login](lock-and-login.md).

### Presets
Save your whole setup (bars, widgets, colors, wallpaper and the rest of the look) as a preset under a name, then load, export or delete it, or import one from a file. A preset is one `.reefpreset` file with the wallpaper inside, so it loads the same on another computer. Your name, accounts, links, folders and places never go into a preset.

### Mods
Pieces other people made for Reef: widgets, cays and control-center tiles. Turn each on or off, see what it may do, open its folder or remove it. A mod can do anything you can, so Reef runs only the ones the Store has signed unless you turn on **Allow unsigned mods**. **Safe mode** turns every mod off until Reef restarts. To write one, see [the SDK](../SDK.md).

**Open the Store** has presets, wallpapers and mods to install; **Save wallpapers to** is where its wallpapers go. The Store is its own app (search "Store", or `reef store`): **Get** installs, **Try it** puts a preset on your desktop and the Island asks whether to go back or keep it, a mod says what it may do before it's installed, and **Installed** has updates and Remove. **Ratings** shows how many people like each item, read from GitHub; rating one yourself is public and needs the `gh` tool signed in (without it, the item's page on GitHub opens).

**Make your own**: in edit mode, the sparkle tile among the widgets and the cays lets you describe one, and Coral writes it while you watch. Ask for changes, **Undo** them, then **Save**. **Change it** on a saved one goes on from there. Coral must be your chat provider, with a model that can use tools.

## Connections

### Network
Wi-Fi networks and wired connections, with a button for advanced settings.

### Bluetooth
Paired devices first (click to connect or disconnect), then **Pair new device**, which scans for devices nearby.

## Device

### Displays
Every monitor, with **Use this display**, then per monitor: the bar and its position, the Island with its style and position, home widgets and rounded corners. Also Night light and its warmth.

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

### Reef apps
Notes, Weather, Photos, Calendar, Clock and Dive.

### Notifications
Do not disturb, the volume and brightness popup, toasts, and **Muted apps** (muted from a notification's right-click menu) with Unmute.

### Search & tools
The clipboard's size, search (calculator, run, commands, files) and focus sessions.

### Coral
Where chat, listening and speaking run; the local server; the cloud endpoint, key and models; actions; the agent (modes, sandbox, undo, checking, the web, limits), a model for each task and providers; using the computer; images; dictation; Coral's logo; voice and the wake word. See [Coral](coral.md).

## System

### You
Your picture, its shape, your name, and whether your login shows under it.

### Accessibility
**Reduce motion**, **animation speed**, **Zoom** (75–150%: the whole shell at once), and separate text size, spacing and corner roundness.

### Language
**System** follows your system's language when Reef speaks it; or pick **English** or **Español**. The whole shell switches at once. Some text built from numbers ("3 windows") is still English, and the login screen stays English for now.

### About
Reef's version, your system, the Quickshell and Hyprland versions, and where the settings file lives. **Reset** puts everything (your name and accounts stay), or just the look, the bars and control center, the widgets, the Island, the lock screen, notifications or sounds, back to their defaults; each button asks for a second press, then the shell reloads.
