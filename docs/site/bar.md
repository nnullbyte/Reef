# The bar

![The bar](../../design/mockups/screens/Bar.png)

Reef's bar isn't one strip. It's four separate pills, called **cays**, that sit just above the bottom edge. Only the cays take clicks; the gaps between them click through to whatever is underneath.

## The four cays

### Apps

Your pinned and running apps, with icons from your icon theme. A running app has a small dot under it, and the focused app sits on a tinted background.

- **Click** launches an app, focuses it, or cycles through its windows.
- **Middle-click** opens a new window.
- **Right-click** (or the Menu key) opens the app menu: Open or New window, the app's own actions, Pin to Dock / Unpin from Dock, and Close.

Until you change your pins, Reef pins your terminal, file manager, browser, editor and music app. Settings → Apps → Dock reorders and removes pins.

### Home

Home, search and workspaces. The Home cay changes shape for what you're doing:

- **Home**: the Reef logo (home screen), search, and the grid button (workspace overview).
- **Search**: tap Super and the Home cay grows up into the search panel. See [Search](search-and-windows.md).
- **Workspaces**: hold Super, or scroll over it, and it shows your workspaces, with the current one in a sliding pill.
- **Power**: in the power actions, it holds Lock, Log out, Sleep, Restart, Power off and Cancel.

The home button takes you to the home screen: the first empty workspace.

### Now Playing

Whatever is live right now, in this order: **music**, a **timer**, the **stopwatch**, or **today's next calendar event**. Click it to open the Island or the calendar.

When nothing is live it shows its default widget: the **weather**, the **system** (CPU, memory and GPU use or temperature), or nothing at all. Choose the sources and the default in Settings → Bar & Island → Now Playing.

### Status

The clock, then the keyboard layout (with more than one), notifications, Wi-Fi or wired, Bluetooth, volume and battery.

- **Click anywhere** on it to open the control center.
- **Rest the pointer** on the clock, the network or the volume icon and its quick menu grows out of the cay: the calendar, Wi-Fi networks, or the audio output and volume. Rest on Bluetooth for its devices.
- **Scroll** over it to change the volume.

Turn off "Status menus on hover" in Settings → Bar & Island to open menus with a click instead.

## More cays

Edit mode and Settings → Bar & Island can add more cays, each doing one thing:

- **Wi-Fi**, **Bluetooth**, **Sound** and **Battery**: rest on one for its quick menu. Scroll over Sound to change the volume. Battery shows the charge beside its icon (Settings → Bar & Island → Cays → "Charge beside the battery").
- **Date**: today's date; rest on it for the calendar. Pick its format in Settings → Bar & Island → Cays.
- **Notifications**: the bell; click it for the control center.
- **Keyboard**: your layout; click to switch (shown with more than one layout).
- **Power**: opens the power actions.
- **System Menu**: your logo; click it for a list of About this computer, Settings, Edit home, Lock, Sleep, Restart, Log out and Power off.

When one of these is on the bar, the Status cay leaves out the same thing, so you never see it twice.

## Quick menus

![Quick menus](../../design/mockups/screens/QuickMenus.png)

- **Calendar**: the month, with today marked and dots on days with events, then your next event, and buttons for the [Calendar](calendar.md) and [Clock](clock.md) apps. Link calendars (`.ics` files, folders or links) in Settings → Apps → Calendar.
- **Wi-Fi**: a switch, the networks around you, and Network settings.
- **Bluetooth**: a switch and your paired devices. Pair new devices in Settings → Bluetooth.
- **Audio output**: your outputs and the volume slider.
- **Battery**: the charge, time left, and the power mode (Saver, Balanced, Performance).
- **System**: About, Settings, Edit home, and the power actions.

Opened from anywhere else (a control center tile, a key, the `reef` command), the same menus float inside the control center.

## Layouts

### Order

Drag the cays into the order you want in Settings → Bar & Island or in edit mode's Bar card. You can also use the arrow keys there. Cays before the gap pack to the start of the bar; the rest go to the far end.

### Workspaces in their own cay

Settings → Bar & Island → "Workspaces in their own cay" gives the workspace numbers a cay of their own that's always visible. The Home cay then stays in its home form.

### Unified bar

![The bar on the left](../../design/mockups/screens/BarLeft.png)

"Unified bar" puts one backdrop along the whole edge, with the cays sitting on it. Turn it on in Settings → Bar & Island or edit mode, or with `reef config set bar.unified true`.

### Bar on the left

Per monitor, in Settings → Displays or edit mode's "Move bar to left". The cays stack down the left edge, the clock stacks its hours over its minutes, and search and quick menus grow out to the right.

### Panels push the bar

When the control center opens, the cays slide aside to make room: the right group moves first, and the middle group follows only as far as it has to. If the bar is too full for everything to fit beside the panel, it doesn't push: the panel covers that end of the bar, and Settings and edit mode show "Not enough room on the bar" until there's room again.

### Per monitor

The bar can be turned off on any monitor (Settings → Displays).

## Keyboard

`Super + B` moves keyboard focus into the bar. Tab and Shift+Tab move between controls, Enter or Space activates, and Escape leaves.
