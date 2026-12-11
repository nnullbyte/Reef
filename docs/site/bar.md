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

When nothing is live it shows its default widget: the **weather**, the **system** (CPU, memory and GPU use or temperature), or nothing at all. Choose the sources and the default in Settings → Bars → Now Playing.

### Status

The clock, then the keyboard layout (with more than one), notifications, Wi-Fi or wired, Bluetooth, volume and battery.

- **Click anywhere** on it to open the control center.
- **Rest the pointer** on the clock, the network or the volume icon and its quick menu grows out of the cay: the calendar, Wi-Fi networks, or the audio output and volume. Rest on Bluetooth for its devices.
- **Scroll** over it to change the volume.

Turn off "Status menus on hover" in Settings → Bars to open menus with a click instead.

## More cays

Edit mode and Settings → Bars can add more cays, each doing one thing (a cay can be on more than one bar):

- **Wi-Fi**, **Bluetooth**, **Sound** and **Battery**: rest on one for its quick menu. Scroll over Sound to change the volume. Battery shows the charge beside its icon (Settings → Bars → Cays → "Charge beside the battery").
- **Clock** can show the time, the date or both (Settings → Bars → Cays, with the date's format); rest on it for the calendar.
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

![Edit mode's Bars section](../../design/mockups/screens/EditBars.png)

### Bars and presets

You can have as many bars as you like, on any edge. Add one from a preset in edit mode's Bars section (or Settings → Bars → Add bar):

- **Bar**: Reef's own (Apps, Home, Spotlight · Clock, Status).
- **Menu Bar**: one backdrop along the top with the System Menu and the focused window on the left, and the tray, Wi-Fi, Bluetooth, Sound, Battery and Clock on the right.
- **Dock**: your apps only, in tall squircle tiles, shown over windows.
- **Panel**: a solid bar with the System Menu, your apps, the tray, Status and Clock.
- **Empty**: nothing yet, for your own cays.

![The Menu Bar and Dock presets](../../design/mockups/screens/MenuBar.png)

### Editing in place

Press `Super + Shift + E` and open **Bars**. Every bar is outlined; drag a cay along its bar, to another bar, or back onto the **Cays** palette (on the left) to remove it, and drag a cay from the palette onto any bar to add it. Click a bar to open its card (on the right) with all its options:

- **Edge**, **Height** (Compact, Regular, Large), **Width** (Full or Fit, then Align), **Style** (Separate pills, Unified on one backdrop, or Dock), **Attach** (floating or attached to the edge), **Surface** (Theme, Solid, Frosted, Clear), **Visibility** (Always, Over windows, Auto-hide), **Reserve space**, and **Remove**.

Click the Island while editing the bars for its own card: style, position and Move out of the way. A bar along the left or right comes first: bars on the top and bottom run between them.

### Right-click

Right-click any cay for its own actions (the clock opens Calendar or Clock, Wi-Fi turns on and off, Sound picks the output…) and **Edit bar**, **Remove from bar** and **Bar settings**. Right-click the empty part of a unified bar to customize it, add another bar or remove it.

### Panels push the bar

When the control center opens, the cays slide aside to make room: the right group moves first, and the middle group follows only as far as it has to. If the bar is too full for everything to fit beside the panel, it doesn't push: the panel covers that end of the bar, and Settings and edit mode show "Not enough room on the bar" until there's room again.

### Per monitor

The bar can be turned off on any monitor (Settings → Displays).

## Keyboard

`Super + B` moves keyboard focus into the bar. Tab and Shift+Tab move between controls, Enter or Space activates, and Escape leaves.
