# Home screen

![The home screen](../../design/mockups/screens/Home.png)

The home screen is your wallpaper with widgets on it, under your windows. The Navigator's home button (or `Super + H`) takes you to it by switching to the first empty workspace. Each monitor keeps its own layout.

## Widgets

| Widget | What it shows | Click |
| --- | --- | --- |
| **Clock** | An analog clock in an M3 shape, a digital face with the weather and date, or one of the lock screen's big expressive clocks (Pixel, Inflate, Metro, Overlap, Thin, Line). Each clock can have its own shape. **Behind the subject** (on for clocks, and available on every widget) puts the wallpaper's subject (a building, a person) in front of it; run `reef depth install` once first (~180 MB) | The [Calendar](calendar.md) app |
| **Weather** | The condition, the temperature and a description for your first city (from Open-Meteo) | The [Weather](weather.md) app |
| **Music** | The artwork, title, artist, a wavy seek bar and controls; Large adds lyrics. Tinted from the album art by default | Its own controls |
| **Lyrics** | The current song's lyrics, synced when available | |
| **System** | CPU, memory and GPU temperature | A system monitor (btop) |
| **Calendar** | The month and your next event | The [Calendar](calendar.md) app |
| **Date** | The weekday, the day and the month | The [Calendar](calendar.md) app |
| **Battery** | A ring that fills with the charge | Power settings |
| **Note** | A sticky note you type straight into; it saves itself. It can show a pinned note from [Notes](notes.md) instead, and typing edits that file | |
| **Photo** | A picture in a square, cookie or circle | The picture in [Photos](photos.md) |
| **Apps** | Up to eight app icons, from your Dock or recent apps | Opens the app |

Every widget is **Small**, **Medium** or **Large** and has its own options: the clock's shape, numbers and face color, the weather's unit, the music card's background, and so on.

Lyrics come from an `.lrc` file next to a local track, the player itself, or lrclib.net (Settings → Widgets → "Find lyrics online"). Set the weather location and unit in Settings → Widgets; leave the location empty to guess it from your connection.

## Edit mode

![Edit mode](../../design/mockups/screens/EditMode.png)

Press `Super + Shift + E`, choose **Edit home** in the control center, or right-click the desktop → **Edit home**. The bar slides away and a row of small islands rises in its place: Home widgets, Control center, Bar, Wallpaper, Settings and Done. Rest the pointer on one to see its name; click it to open that section. Widgets wiggle and show a dashed outline.

- **Add** a widget: in Home widgets, rest the pointer on a widget's tile. Its card opens above the islands with its size and main option; click **+** and the widget follows your pointer until you click where it goes (right-click or Escape takes it back).
- **Move** a widget: drag it. Dots show the grid it snaps to.
- **Set it up**: click a widget to select it. Its size and options open above the island.
- **Remove** it: the badge on its corner, Delete, or Remove in its settings.
- **The bar**: the Bar section shows the bar and a toggle for each bar setting (rest on one to see its name). **Reorder cays** turns the island into the cay order.
- **The control center**: the Control center section opens its tile editor.
- **The wallpaper**: the Wallpaper section shows the pictures in your wallpaper's folder with the selected one's name. Click one, or step through them with the arrow keys or the mouse wheel. Right-click the desktop → Change wallpaper opens it too.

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
