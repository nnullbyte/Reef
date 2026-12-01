# Home screen

![The home screen](../../design/mockups/screens/Home.png)

The home screen is your wallpaper with widgets on it, under your windows. The Navigator's home button (or `Super + H`) takes you to it by switching to the first empty workspace. Each monitor keeps its own layout.

## Widgets

| Widget | What it shows | Click |
| --- | --- | --- |
| **Clock** | An analog clock in an M3 shape, or a digital face with the weather and date | The calendar |
| **Weather** | The condition, the temperature and a description (from wttr.in) | The forecast |
| **Music** | The artwork, title, artist, a wavy seek bar and controls; Large adds lyrics. Tinted from the album art by default | Its own controls |
| **Lyrics** | The current song's lyrics, synced when available | |
| **System** | CPU, memory and GPU temperature | A system monitor (btop) |
| **Calendar** | The month and your next event | The calendar |
| **Date** | The weekday, the day and the month | The calendar |
| **Battery** | A ring that fills with the charge | Power settings |
| **Note** | A sticky note you type straight into; it saves itself | |
| **Photo** | A picture in a square, cookie or circle | The picture |
| **Apps** | Up to eight app icons, from your Dock or recent apps | Opens the app |

Every widget is **Small**, **Medium** or **Large** and has its own options: the clock's shape, numbers and face color, the weather's unit, the music card's background, and so on.

Lyrics come from an `.lrc` file next to a local track, the player itself, or lrclib.net (Settings → Widgets → "Find lyrics online"). Set the weather location and unit in Settings → Bar & Island; leave the location empty to guess it from your connection.

## Edit mode

![Edit mode](../../design/mockups/screens/EditMode.png)

Press `Super + Shift + E`, choose **Edit home** in the control center, or right-click the desktop → **Edit home**. A panel slides in from the left and the home screen shrinks beside it so everything stays in reach. Widgets wiggle and show a dashed outline.

- **Add** a widget: click its thumbnail in the panel, or drag it onto the desktop.
- **Move** a widget: drag it. Dots show the grid it snaps to.
- **Set it up**: click a widget to select it. The panel's Widget card has its size and options.
- **Remove** it: the badge on its corner, Delete, or Remove in the Widget card.
- **The bar**: the panel's Bar card moves the bar to the left on this monitor, changes the cay order, and turns on the unified bar or the workspaces cay.
- **The control center**: "Customize control center" opens its tile editor.

Press **Done** or Escape to finish.

Settings → Widgets → Home screen also sizes, adds and removes widgets, and Reset widgets brings back the default layout.

## Menus

- **Right-click the desktop** for: Edit home, Change wallpaper, Wallpaper & style, Widget settings, Open terminal and Display settings.
- **Right-click a widget** for its size, Customize and Remove.

## The wallpaper

Change it from the desktop's menu, Settings → Look, or `reef wallpaper <image>`. Reef's colors follow it; see [Colors and themes](theming.md).

Reef starts with a wallpaper of its own and draws it, with a crossfade when you change it. If you'd rather use another wallpaper program (hyprpaper, swww…), turn off Settings → Look → "Draw the wallpaper", and set the same picture in Reef with `reef wallpaper <image>` so the colors match it.

## Per monitor

Settings → Displays → "Home widgets" turns the widgets off on a monitor.
