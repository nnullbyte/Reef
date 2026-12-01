# Surfaces

How every part of Reef looks and behaves. Each section links to its mockup in `design/mockups/`. Token names refer to `design/tokens.json`; motion names refer to [MOTION.md](MOTION.md).

## Global rules

- **The screen is rounded.** Every monitor's corners are masked with `radius-xl` (28px), so the desktop reads as one rounded sheet. This is a permanent overlay layer, not part of the wallpaper.
- **Tide panels are part of the screen.** Panels attached to an edge (control/notification center, edit mode) run the **full height** of the screen with **no shadow**. Their outer corners are the screen's own corners. Where their inner edge meets the top and bottom of the screen, they flare out with **concave 28px fillets**, so the desktop beside them looks like a rounded sheet (Caelestia-style).
- **Sections sit on cards, not dividers.** A Tide panel's background is `surface-container-low`. Every section inside it (notifications, quick toggles, sliders, each edit-mode group) sits on its own `surface-container` card with 24px corners and 10px gaps.
- **Tide panels push the bar.** While a Tide panel is open the cays slide aside by the panel's width (with the panel's own `spatial-default` spring) instead of being covered. Settings → Bar & Island → "Panels push the bar".
- **The OSD floats.** The volume and brightness OSD is a free card `space-4` from the right edge with `radius-xl` on every corner and `shadow-menu`, not attached to the edge.
- **No how-to text in menus.** Panels, switchers and dialogs don't explain gestures or shortcuts. Keybinds live in Settings → Keyboard & shortcuts.
- **Everything is a setting**, including per monitor (see [ARCHITECTURE.md](ARCHITECTURE.md#configuration)).
- **Many monitors.** Things that open "on the focused monitor" (search, power actions, the Island, notifications, toasts, the OSD, the polkit dialog, voice mode) use the first monitor when Hyprland hasn't named one. Search and the power actions live in the bar and the notifications in the Island, so on a monitor with that turned off they open on the first monitor that shows it. Unplugging a monitor closes the panel, menu or Island open on it.

## Bar (four cays)
Mockups: `screens/Home.png`, `screens/Bar.png`, `screens/BarLeft.png`

- Separate pills, called **cays**, sit `space-2` (8px) apart and `space-2` above the bottom edge. Their order is a setting (`bar.cays`; edit mode's Bar card and Settings → Bar & Island, by dragging chips or with the arrow keys): the cays before the gap pack from the start of the bar, the rest from the far end, and a reorder slides into place. By default Dock, Navigator and Spotlight are at the start and Status at the end. Only the cays take clicks; the gaps between them click through. The bar reserves `cay-height` + `space-2`.
  - **Dock**: pinned and running apps, with icons from the user's icon theme (the colored tiles in the mockup stand in for them). A running app has a small dot under its tile; the focused app's tile sits on `secondary-container`. Click launches, focuses, or cycles that app's windows; middle-click opens a new window. Right-click (or the Menu key / Shift+F10 on a focused tile) opens the **app menu**. Until the pins are first edited, Reef pins the first installed terminal, file manager, browser, editor and music app.
  - **App menu** (also from search): an `app-menu-width` `surface-container-high` `radius-xl` card with `shadow-menu`, popping from the tile (above it, or to its right with the bar on the left; at the pointer in search) with `spatial-fast` scale and `effects-fast` fade. The app's icon and name, then Open (New window while it runs), the app's own desktop actions, **Pin to Dock / Unpin from Dock**, **Hide from search** (from search only) and Close window(s). Rows are `app-menu-row` with a hover state layer. Up/Down move, Enter picks, Escape or a click anywhere else closes it, and the keyboard goes back to the tile or the search field. Launching from it closes search; pinning and hiding keep search open.
  - **Navigator**: home (Reef logo), search, workspaces. The home button opens the home screen: the first empty workspace.
  - **Workspaces** (optional, Settings → Bar & Island → "Workspaces in their own cay"): the workspace numerals in their own cay, always shown, with the active one in the sliding `primary` pill; scrolling over it moves between workspaces. The Navigator then stays in its home form, and its grid button opens the overview.
  - **Spotlight**: the "special widget". It shows the first live thing of: **media** (artwork or a note on `tertiary-container`, title, artist, play/pause), a **timer** (remaining, pause/resume), the **stopwatch** (elapsed, pause/resume) and **today's next calendar event** (title and time, or "In 12 min" once it's within `event-soon`). Clicking it opens the Island or the calendar. With none live it shows its **default widget**: the weather (icon, temperature, condition), the **system** (CPU, memory and GPU side by side, each a `cay-item-sm` circle on `secondary-container` with its own icon and its value beside it: their use, or the CPU and GPU temperatures, Settings → Bar & Island → Spotlight → System shows; on the left the values sit under their icons), or nothing, folding away. Each source and the default are in Settings → Bar & Island → Spotlight.
  - **Status**: the clock on the left, then a gap (at least `cay-status-split`), then the controls on the right: the **keyboard layout** (its code in `keyboard-layout`, only with more than one layout; clicking it switches to the next; Settings → Keyboard & shortcuts turns it off), notifications bell, Wi-Fi (or wired), Bluetooth (with an adapter; it opens the Bluetooth menu; Settings → Bar & Island turns it off), volume, battery (hidden without one). **Clicking anywhere on it opens the control center.** The items aren't buttons: resting the pointer on the clock, network or volume icon for `menu-hover-delay` opens its quick menu (calendar, Wi-Fi, audio output) **inside the cay**, which grows up and out into a `radius-xl` card holding the menu above the row (see Quick menus). Scrolling over it changes the volume. The bell fills when there are notifications and turns to `notifications_off` with Do not disturb. With "Status menus on hover" off (Settings → Bar & Island), clicking an item opens its menu instead.
- Each cay is `cay-height` (40px) tall, `radius-full`, on `surface-container`, with `shadow-float`. In Frosted mode it sits on a blurred surface.
- **Unified bar** (Settings → Bar & Island, edit mode's Bar card; `bar.unified`): one `surface-container-low` backdrop runs the whole length of the bar's edge, flush with the screen (the screen's rounded corners round it), with concave `radius-xl` fillets where its inner edge meets the desktop at both ends, like a Tide panel's. The cays stay separate pills on it, `bar-unified-padding` from its edges and without shadows, and the bar reserves the backdrop (`cay-height` + 2 × `bar-unified-padding`). Tide panels push the backdrop with the cays.
- **The Navigator cay re-forms in place** for each mode, using `spatial-default`:
  - **home**: the three icons.
  - **search**: the cay becomes the search field, and the results panel grows upward from it (`screens/Search.png`).
  - **workspaces**: workspace numbers 1–5, with the active one in a `primary` pill that slides between them (`screens/Workspaces.png`). Workspaces with windows use `on-surface` on a subtle `surface-container-high` circle, empty ones `on-surface-variant` with none; workspaces beyond 5 appear while they exist. Scrolling over the Navigator moves between workspaces and switches to this mode. **Holding Super** for `super-hold-delay` shows this mode until Super is let go (only here, not the overview; letting go after a hold doesn't open search).
  - **With the workspace overview open**, this mode shows and drives the overview's selection: the pill follows the overview as it moves, and clicking a numeral or scrolling over the Navigator moves the overview.
  - The **grid button** opens the workspace overview (and closes it again).
  - **power**: Lock, Log out, Sleep, Restart, Power off and Cancel. The Dock and Spotlight cays hide (`screens/PowerActions.png`).
- **Bar on the left** (`screens/BarLeft.png`; per monitor, Settings → Displays or edit mode's "Move bar to left"): the cays stack down the left edge `space-2` from it, with the Status cay at the bottom, and the bar reserves `cay-height` + `space-2` on the left. The Dock's tiles stack (the running dot sits on the edge side), the Navigator's forms stack (power buttons too, with the Power off tooltip to their right), the Spotlight cay is just the artwork over play/pause, and the Status cay is a column: the clock stacked as `09` over `41` in `bar-clock-vertical` with narrowed `wdth` 75 numerals, then network, volume, bell and battery. Search grows the Navigator out to the right and up from its own bottom (the field stays where the cay was), and a Status quick menu grows the cay up and to the right above its column; either is drawn over its neighbours, which stay where they are (the column keeps the cay's resting length), and a grown cay never leaves the screen (it stops `space-2` from the top and bottom edges). Toasts then sit `space-4` above the bottom edge.
- Per monitor, the bar can be turned off on any monitor.
- **Keyboard:** Super+B moves keyboard focus into the bar. Tab and Shift+Tab move between controls, Enter or Space activates, and Escape, Super+B or a click elsewhere leaves.

## The Island
Mockups: `parts/Island-Rest.png`, `parts/Island-*.png`, `screens/Working.png`, `screens/Notifications.png`

- **At rest:** a black pill (`island`, 120×32px) at the top center.
- **On the home screen** (no windows open): always visible. Hover expands it into a peek of the current activity.
- **With an app open:** hidden. Pointing at the top center for 150ms drops it in **over** the app with `shadow-island`. It stays while the pointer is anywhere from the top edge down through the Island (including the gap above it and the circle beside it) and leaves `island-hide-delay` after the pointer does. It never reserves space.
- **Collapsed live activities:** a leading glyph and a readout, each with a peek and a row in the Now tab. The Island shows the highest-priority one:
  1. **Recording**: red dot and elapsed time; Stop.
  2. **Screen sharing**: which app is capturing the screen (Pipewire portal streams).
  3. **Microphone / camera in use**: which apps, read from Pipewire links. Listening to the speakers (cava, system-audio recorders) doesn't count.
  4. **Low battery**: at or below the low level (15%), in `error`; offers Power saver when UPower has power profiles.
  5. **Charging**: a 5-second notice when the charger is plugged in, with the level.
  6. **Bluetooth device connected**: a 5-second notice with the device's icon, name and battery.
  7. **Timer**: remaining time; pause, resume, cancel.
  8. **Stopwatch**: elapsed time with tenths; pause, lap, resume, reset. Started from the Tools tab (M6) or `qs -p ./reef ipc call stopwatch start`.
  9. **Media**: artwork plus a mini waveform.
  10. **Keep awake**: blocks idle and screen blanking while on (Wayland idle inhibitor), with the time left; started from the control center (M3) or `ipc call keepAwake on 30m`.
  Each can be turned off in Settings → Bar & Island → Activities.
  - **A second activity** shows as a small black circle (`island-collapsed-height`) `space-2` to the right of the Island, holding just its glyph (icon, dot or artwork). It slides out from behind the Island and follows it through the hover peek. Clicking it (or Super+Shift+I) puts it on the Island: the Island morphs to its width while the contents crossfade. Reef remembers the choice until that activity ends.
  - **Expanded**, the Island has no circle; every live activity other than media sits in **its own pill under the Island**, `space-2` below it and exactly as wide (the rows follow its width for each tab, the narrower Tools tab too), as rows on `island-container` with their controls.
  - The waveform comes from cava and rests in the mockup's shape when the visualizer is off (Settings → Power & performance).
  - Recording shows any running gpu-screen-recorder, wf-recorder or wl-screenrec (Settings → Bar & Island → Detect screen recording).
  - Timers start from the Tools tab (M6) or `qs -p ./reef ipc call reef timer 5m`. A finished timer shows a toast with **Restart**.
- **Hover peek:** shown only when there's an activity, with its main control (play/pause, pause timer, stop recording). It can be turned off in settings.
- **Opening:** click the Island or press Super+I (or Super+M). Escape, Super+I or a click elsewhere closes it. Tab moves between its controls.
- **Expanded tabs**, chosen from a column of small black circles (`island-tab`) `space-2` to the **left** of the Island, top-aligned, or by scrolling over it. They slide out from behind the Island as it expands, leaving the Island all its room for the tab:
  1. **Now**: media (artwork in an M3E shape, wavy progress bar, controls). The other live activities are in the pill below. The wave travels while playing and flattens when paused. Drag it to seek. The speaker button opens the audio output menu in the control center. With no media, a single "Nothing playing" row.
  2. **Shelf** (Super+Shift+V): drop files, images or text anywhere on the Island to keep them here temporarily, then drag them out to another app.
  3. **Clipboard**: history with search and pinned items. **Super+V** opens the Island straight to this tab.
  4. **Tools** (Super+T): calculator, emoji picker, color picker (Super+Shift+P), screenshot, and **screen record**: Screen, With sound or Region; while a recording runs, Stop with its time on `error-container`.
  5. **Coral**: the AI chat.
- **Notifications** appear inside the Island (440 wide) on the focused monitor, with an inline reply field when the app supports it, otherwise its actions. They stay 6 seconds (longer while hovered or while typing a reply; critical ones until dismissed), then go to the control center. Do not disturb holds back everything but critical notifications. Clicking a notification runs its default action. Escape or the close button dismisses it.
- **Notification progress:** a notification that reports progress (hint `value`) becomes an Island activity with its percentage.
- **Upcoming event:** 15 minutes before a calendar event, it becomes an Island activity ("In 4 min").
- **Focus session:** a focus period (25 min) with Do not disturb on, then a toast offers a break (5 min). Both lengths are settings.
- The Island's accent (`island-accent`: Done, play, progress) follows the scheme: the dark scheme's `primary` in every theme, since the Island is always black.
- Inside the Island, containers use the island grays `island-container` (#1c1c1e) and `island-container-high` (#2c2c2e). Like `island`, they're fixed in every theme.
- Per monitor, the Island can be turned off on any monitor.

## The Pearl
Mockups: `parts/Pearl-States.png`, `parts/Pearl-Lock.png`, `screens/Lock.png`, `screens/CoralVoice.png`

- The Pearl is the round form of the Island: a soft 9-lobed cookie shape filled with `island` black by default. Settings → Lock screen changes its shape (the clock's shapes), its color (black, or the primary, secondary or tertiary container with its on-color) and its face. The same Pearl (`modules/lock/Pearl.qml`) sits on the lock screen and behind the power actions.
- **States:**
  - **Default (the face):** the digital clock face (as the clock widget's: the weather above the time, the date in an accent pill below, all `clock-digital-padding` inside the shape; the date can be turned off), an analog clock whose face is the Pearl (hands, ticks and numbers follow the clock widget's settings), or system stats in mono.
  - **Activity:** with "Show the current activity" on, it shows the Island's main activity instead (paused media too, so it can be resumed), with the time small on top:
    - **Media:** a small player: album art (cookie-12), title, artist, previous / play-pause / next, inside a progress ring in `island-accent` (the color's accent on a tinted Pearl).
    - **Timer:** the readout and its action inside a progress ring in `tertiary-container`.
    - **Anything else:** its icon, readout (or title and subtitle) and first action.
- **Alive:** it hops `pearl-hop` on the minute and when its activity changes (Settings can turn the hop off), stretching as it moves and squashing as it lands (`pearl-squash`), all on `spatial-bouncy`. On the lock screen it rocks `pearl-wobble` on a wrong password; typing leaves it still. Coming out of the Island it starts black and takes its own color on the way.
  - **Coral speaking:** layered outline shapes that morph and pulse with the audio.
- The **Island → Pearl** morph uses `spatial-slow` (see MOTION.md).

## Lock screen
Mockup: `screens/Lock.png`

- Shows **the desktop as it was, blurred** (just before locking `grim` takes a picture of every monitor; locking waits at most `lock-capture-wait` for them; the blur grows to `lock-blur` with `effects-slow` under a `scrim` at `lock-scrim`), or the wallpaper (Settings → Lock screen → Background). The Pearl sits in the center (its face, or the Island's main activity; media plays as a small player in the Pearl). No greeting.
- **Bottom center:** three pills in a row, after end-4's ii: `surface-container-lowest` (they darken from the bar cays' `surface-container` as they grow out of them), `radius-full`, `shadow-float`, `lock-island-height` tall, `space-3` apart, their bottom edge where the bar cays' is (`space-2` above the screen edge, or `bar-unified-padding` with the unified bar). Text is `body-lg`, glyphs `icon-md`, round buttons `lock-island-button`, inset evenly from the pill's edge:
  - **You**: an account glyph (or your picture, AccountsService or `~/.face`, in a small circle) and your name, then a keyboard glyph and the layout's code in lowercase, in a `lock-island-chip` pill that shows on hover; a click switches to the next layout (Settings → Lock screen → You).
  - The **password field**, `lock-password-width` wide, where **each typed character appears as the next M3E shape** (circle, cookie-4, clover, sunny, flower…, `password-shape` each, all in `on-surface`): each new one pops in on its own while the rest stay put, and erasing takes only the last. The shapes (`space-1` apart) sit on the **password backdrop**, a `surface-container-low` pill as tall as the arrow and inset like it; a blinking `password-caret` follows them, and a round `primary` arrow ends the pill.
  - **Sleep, Power off and Restart** as bare glyphs with a circle behind one on hover, Power off turning `error-container` like the power actions'.
- **Out of the bar:** as the lock comes up, the three islands grow out of the bar's cays where they were (You from the Dock, the password from the Navigator, the power buttons from the Status cay), each moving and resizing with `spatial-default`; their contents fade in once they're nearly there. Unlocking sends them back into the cays as the Pearl folds into the Island. Without a bar on that monitor they rise into place.
- **From the power actions:** Lock (and Sleep, which locks first) keeps the power actions up until the lock covers the screen, but hides their scrim, clock, Pearl and the Navigator's power form while the desktop's picture is taken (`lock-capture-settle`), so the blur shows the desktop, not the menu; the Pearl still hands itself on to the lock screen. Any other open panel closes before the picture. Sleep suspends once the lock covers every monitor (at most `lock-secure-wait`).
- **Typing:** each shape pops up from below, spins in from `password-spin` and blooms from a circle into its shape (`spatial-bouncy`); the shapes beside it hop (`password-hop`, less with distance, staggered) on each character typed or erased.
- **Wrong password:** the shapes morph back to circles, shake with `spatial-fast`, and the field tints `error-container`.
- **Bottom-right:** the battery (icon and percentage in `title-md`; and the keyboard layout when You is off) in an island of the same height, `space-2` from the right edge; nothing without a battery. No network icon.
- Use `WlSessionLock` plus PAM. Fingerprint support is optional.
- **Closing the lid locks** (Settings → Lock screen → Lock when the lid closes). The laptop then sleeps the way logind is set (`HandleLidSwitch=suspend`, the default): Reef holds a logind sleep delay so the suspend waits until the lock covers every monitor, and the delay ends with the shell, so a crash never keeps the laptop awake.

## Login greeter
Mockup: `screens/Greeter.png`

- The logo lockup (ring plus the "Reef" wordmark) sits top-left, and the clock and date top-right.
- In the center: the user avatar in a cookie shape (their AccountsService picture, else their initial on `tertiary-container`), the name, and the password field with shapes and a `primary` ring. The other people who can log in appear as small circles below (a guest account, when the system has one, is just another of them).
- **Bottom-left:** a session picker (`/usr/share/wayland-sessions`, Reef first). **Bottom-right:** accessibility (steps the zoom 100 → 125 → 150%), the keyboard layout, and Sleep, Restart, Power off.
- The background is the user's wallpaper under black at `greeter-scrim`; with none, the mockup's composition of large shapes in the surface containers.
- greetd starts a small Hyprland (`greeter/hyprland.lua`) that runs `qs -p /usr/share/reef/reef/greeter.qml` and exits with it. `reef greeter-sync` copies the user's look (colors, scale, wallpaper, keyboard layout) into the greeter's home, so the login screen matches the desktop. The last user and session are remembered.

## Search
Mockup: `screens/Search.png`

- With an empty field it lists **every app** (recently opened first, then A–Z) and a bare `/` lists **every command**; the panel scrolls. Typing narrows each section to its best few.
- Opened by **tapping either Super key on its own** (Super pressed and released with no other key; `hypr/reef.lua` watches Hyprland's `input.keyboard.key` event for the left and right Super keys, since a release bind on the key superHold also binds never fired), the Navigator's search button, or `qs -p ./reef ipc call panel toggle search`.
- The Navigator cay grows up into it (`search-width`, `radius-xl`, `spatial-default`); the field (`search-field-height`, a `primary`-outlined pill) stays at the bottom, where the cay was. The Dock and Spotlight stay on the bar beside it. It grows to `search-max-height`, then the results scroll.
- Results are grouped as **Calculator**, **Run**, **Apps**, **Commands**, **Settings**, **Files**, and **Coral** ("Ask Coral about …").
  - **Calculator**: math is worked out as you type ("= 85", with the expression under it; Enter copies the result). A query starting with `=` goes to `qalc` when the plain parser can't read it (units, functions, currencies). Settings → Bar & Island → "Calculator in search".
  - **Run**: a query starting with `>` runs the rest as a command, in the background or in a terminal (the two rows). Settings → Bar & Island → "Run commands from search".
  - **Apps** include Reef's own **Settings** and **Coral**, listed like any app (Reef's desktop entries put them in other launchers and the Dock too).
  - **Commands**: a short list with names and icons (Settings, Edit home, Customize control center, Control center, Workspace overview, Ask Coral, Take a screenshot, Record the screen / Stop recording, Pick a color, Clipboard history, Emoji, Do not disturb, Night light, Dark theme, Keep awake, Focus session, Next keyboard layout, New colors from the wallpaper, Keyboard shortcuts, Lock, Power off/restart/sleep); toggles show On or Off. The best few that match appear with every search (Settings → Bar & Island → "Commands in search"); `/` lists them all. Every other action is for keys and the `reef` CLI. Apps match by name, generic name, keywords; recently opened ones rank higher and show "last opened …". Settings act in place until the Settings app exists (a toggle flips, a menu opens in the control center). Files come from `find` in the home folder (hidden folders skipped) after `search-file-delay`; Settings → Search → "Search files" turns it off. Coral says it isn't here yet until M8.
- The selected row uses `secondary-container`. Up/Down (or Tab) move it, Enter opens it, Escape or a click elsewhere closes. Right-click an app (or press the Menu key / Shift+F10 on the selected one) for the app menu (see Bar → Dock). Apps hidden from search (the app menu or Settings → Apps) aren't listed. Typing `/` lists every command.
- A light `scrim` (`scrim` at `scrim-light`) dims the desktop behind it.

## Workspaces overview
Mockup: `screens/Workspaces.png`

- Opened with **Super+Tab**, the Navigator's grid button, or `panel toggle overview`.
- Like GNOME's: **the screen collapses into the card.** The overview waits (at most `overview-capture-wait`) until it has the windows' pictures, so its first frame is the screen itself: the card exactly over the screen with the windows live in it right where they are (`ScreencopyView`). Then it shrinks (`spatial-slow`) to the screen at `overview-scale`, a `radius-xl` card with a `primary` ring (`overview-ring`). Behind it the real screen shows through, blurred by the compositor and dimmed by the `scrim` at `scrim-light` as the card settles. Inside the card the wallpaper repeats (or `surface-container-lowest`). Closing grows the card back to the screen, and the overview is gone the moment it fills it (the spring's overshoot is never drawn).
- Going to a workspace or window waits `focus-handoff-delay` after the overview lets go of the keyboard, so Hyprland's refocus of the old window doesn't undo it. The Alt+Tab switcher does the same.
- The neighboring workspaces peek in at the left and right edges, `space-12` away. The bar stays in front, sharp and usable; its strip gets the same blur and scrim behind its cays, so the whole background reads as one layer with the bar over it.
- Going to a workspace grows its card into the screen from wherever it sits: the strip freezes, so nothing slides (clicking a neighbour goes straight there). The workspace switches under the card as it grows, and the card stays over the screen until Hyprland's workspace slide has ended (its length is read from `hyprctl animations`), so the slide is never seen.
- Below the card: the workspace number and its window count ("Empty" when it has none). Swipe, scroll, Left/Right or Tab move between workspaces (the card slides with `spatial-default`). Enter or a click on a card goes there; a click on a window focuses it. Escape, Super+Tab or a click on the background closes.
- Settings → Power & performance → "Live window thumbnails" off shows one still frame per window.

## Window switcher (Alt+Tab)
Mockup: `screens/Switcher.png`

- A `surface-container-low` `radius-xl` card with `shadow-menu` in the center of the focused monitor holds window thumbnails (`switcher-thumb-width` × `switcher-thumb-height`, the window's shape fitted inside), most recently used first, each with its app icon and name. The selected one has a `primary` ring (`overview-ring`). Too many to fit, and the row scrolls to keep the selection in the middle.
- **Alt+Tab** opens it on the previous window; each further Tab moves on (Shift+Tab back), and letting go of Alt switches to the selected window, changing workspace if needed. Enter or a click switches too; Escape or a click elsewhere cancels.

## Control & notification center (Tide panel, right)
Mockup: `screens/ControlCenter.png`

- Full height and 392px wide (`panel-width`), with concave fillets at the top and bottom of its left edge. It slides in from the right with `spatial-default`, pushing the bar aside. Its cards keep the same `space-3` margin on both sides. Escape, the Status cay or a click outside closes it; Tab moves between its controls.
- It has three cards:
  1. **Notifications**: a "N notifications" header with a **Clear all** button. Each notification is an `surface-container-high` item with an app icon, app name, time, title, body, and optional actions. This card grows to fill the free space.
  2. **Quick toggles**: a mixed grid of four columns, one M3E button group per row. Its header holds four icon buttons: **Edit** (the panel's edit state, below), **Edit home** (edit mode), **Settings** and **Power actions**. There are sixteen tiles: Wi-Fi, Bluetooth, Do not disturb, Night light, Dark theme, Mute microphone, Screenshot, Screen record (its time while recording; it starts once the panel has slid away), Keep awake, Focus, Power saver (with power profiles), Performance mode, Color picker, Keyboard (the next layout; with more than one), Airplane mode (Wi-Fi and Bluetooth off) and Coral (voice). Each is **small** (one column: its icon) or **large** (two: its icon, label and status), the Pixel way; by default Wi-Fi, Bluetooth, Screen record, Keep awake and Focus are large. The tiles shown, their order and sizes are `controlCenter.tiles` and `controlCenter.sizes`. A tile is a **squircle when off** and a **pill on `primary-container` when on**. Pressing a tile widens it by `press-grow` while the rest of its row gives up that width (the Pixel press); on release it springs back and morphs to its new shape. Right-click (or the Menu key) on Wi-Fi or Bluetooth opens its menu, floating inside the panel.
     - **Night light** warms the screen with a Hyprland screen shader written from the temperature setting (no extra programs).
     - **Screenshot** captures a region (slurp + grim), saves it to ~/Pictures/Screenshots and copies it, with a toast.
  3. **Sliders**: volume and brightness (brightness only with a backlight), as thick M3E sliders with a gap before the handle. While the control center or audio menu is open, the OSD stays hidden.
- **Edit state** (the Edit button, Ctrl+Super+N, edit mode's "Customize control center", `reef control-center edit`): the cards give way to **Edit tiles** (Reset and Done) holding the tiles at full size with a remove badge on each one's top-left: drag one to a new place (the others make room as it moves), click it (or Enter) to switch it between small and large, the badge (or Delete) takes it out; arrow keys move the focused one. Below, **Add tiles** lists the tiles that aren't shown as pills with a plus; a click adds one at the end. Done or Escape go back to the cards.

## Quick menus
Mockup: `screens/QuickMenus.png`

- A quick menu has two homes:
  - **In the Status cay** (pointer resting on a Status item, no panel open): the cay grows up and out (`spatial-default`, width and height to fit the menu, corners to `radius-xl`) and the menu fades in above the row. The chosen item slides to the right end of the row alone; the others close up on the left after the clock. The clock (calendar) never moves. Resting on another item switches menus; leaving the cay closes it after `menu-close-delay`, unless a field in it is being typed in (then a click elsewhere or Escape closes it). Items sliding under a still pointer don't switch menus.
  - **Inside the control center**: opened from anywhere else (a tile's menu, the Island's output button, a keybind, IPC), the menu opens the control center if needed and floats in it as a `surface-container-high` `radius-xl` card with `shadow-menu`, over a `scrim` on the panel. Escape or a click on the scrim closes just the menu.
- **Calendar:** a month grid where today is a `primary` cookie shape and days with events get a small dot, followed by the next event. Events come from iCalendar sources (.ics files or https links) in Settings → Calendar.
- **Wi-Fi:** an on/off switch, then a list of networks (the connected one on `primary-container`), then a "Network settings" button.
- **Bluetooth** and **audio output** menus follow the same pattern: a switch (Bluetooth), the devices or outputs with the current one on `primary-container`, and a settings button. The Bluetooth menu lists only your paired devices and doesn't scan; new devices are paired in Settings → Bluetooth. The audio menu also has the volume slider. A battery menu isn't built yet.

## Notifications, OSD and toasts
Mockup: `screens/Notifications.png`

- New notifications expand the Island with a reply field.
- **The volume and brightness OSD** floats `space-4` from the right edge, vertically centered: a `surface-container` card with `radius-xl` corners and `shadow-menu`. It shows a vertical fill bar (clipped to the track's rounded ends) and an icon only, **with no number**. It slides in from the right on the focused monitor whenever the level changes (from any app or the media keys), stays while hovered, and can be dragged or scrolled.
- **Toasts** ("Copied to clipboard · Undo") appear centered above the bar on `inverse-surface`, one at a time, rising from the bar. A toast with an action stays a little longer.

## Authentication dialog (polkit)
Mockup: `screens/AuthDialog.png`

- A centered `radius-xl` card over a `scrim`, with a lock icon in a cookie shape and the title "Authentication required".
- It shows the requesting app and the user chip, then a password field with shapes, a "Details" link, and **Cancel** and **Authenticate** buttons.

## Power actions
Mockup: `screens/PowerActions.png`

- Opened with **Ctrl+Alt+Delete**, the power button, or the power button in the header of the control center's Quick toggles card.
- The desktop is blurred by the compositor and covered with the heavy scrim (`scrim-heavy`'s alpha over the scheme's `surface-container`), with the Pearl where the big clock was (its face, or the Island's main activity, e.g. a small media player), the time, and the date and battery level. The Pearl comes out of the Island (which is gone while it's out) and goes back into it; locking from here hands it on to the lock screen.
- The Navigator cay re-forms into the power actions. On hover, **Power off** turns `error-container` and shows a tooltip.

## Home widgets
Mockups: `screens/Home.png`, `screens/BarLeft.png`

- Widgets sit on a bottom-layer surface over the wallpaper (under windows), inside the free desktop (clear of the bar). Each monitor keeps its own layout (`home.layouts.<output>` in Config); a monitor without one shows the default layout from the mockup, starting `widget-inset` from the left and `widget-inset-top` from the top. Settings → Displays → "Home widgets" turns them off per monitor.
- **Clock**: the analog clock, `widget-clock-size`, a `cookie12` on `surface-container-high` by default, drawn chunky so it fills its face: a wide hour hand (`clock-hour-hand`), a primary minute hand over it (`clock-minute-hand`) and a small pin in the face color. Settings → Widgets changes its shape (circle, squircle, cookies, sunny, flower, clover, pentagon), numbers (none, 12 3 6 9, all twelve in `clock-numeral`, or, by default, the current hour large behind the hands in `clock-backdrop` at `clock-backdrop` opacity: decorative, the clock's accessible name gives the time), face color (surface, primary, secondary or tertiary container, with hands and numerals in its on-color), hour ticks, a second hand and the date (the day of the month in a `clock-date-size` accent bubble at three o'clock, in `clock-date`). The Pearl's analog face is the same clock. Its **digital** face (the widget's option) keeps `clock-digital-padding` inside the shape: the weather (icon and temperature) above the time in `clock-digital`, and the date in a `clock-digital-pill` accent pill below; the Pearl's digital face is the same.
- **Weather**: a `widget-weather-size` 12-sided cookie on `tertiary-container` with the condition icon, the temperature in `widget-temperature` (ROND 100) and the description. From wttr.in through `curl` every `weather-refresh` while shown; the place is Settings → Bar & Island → "Weather location" (empty: guessed from the IP address), °C or °F.
- **Media**: a `widget-media-width` × `widget-media-height` `radius-2xl` squircle on `primary-container`: the artwork in a 4-leaf clover, title, artist, wavy progress (seekable) and a `radius-play` play/pause button. "Nothing playing" without media.
- **System**: a `radius-xl` card on `surface-container-high` with CPU, memory and GPU temperature in `widget-stat` mono over thin `primary` meters, read every `stats-refresh` while shown (GPU from nvidia-smi or the GPU's hwmon; the row hides without one).
- **Calendar**: the calendar quick menu's month and next event on the same card as System.
- **Date**: the weekday in `label-lg` caps over today's number in `numeral-xl` (ROND 100) and the month, on a `widget-date-size` `radius-2xl` squircle in a container color.
- **Battery**: a `widget-battery-size` circle on `surface-container-high` with a `widget-battery-ring` ring that fills with the charge (`primary`, `error` when low), the battery icon and the percentage; "Plugged in" without a battery.
- **Note**: a `widget-notes-width` × `widget-notes-height` `radius-xl` sticky note in a container color; type straight into it (the desktop takes the keyboard when clicked). The text is saved `notes-save-delay` after typing stops.
- **Photo**: a picture clipped to a square (`radius-2xl`), a cookie or a circle, `widget-photo-size`.
- **Apps**: up to eight app icons (`widget-apps-icon`) in a 4 × 2 grid on a `radius-xl` card, from the Dock's pins or the most recently opened apps; a click opens one.
- **Sizes and options:** every widget is **Small**, **Medium** or **Large** (`widget-scale-small`, 1, `widget-scale-large`; the whole widget scales, springing between sizes) and has its own options: the clock's face (analog or digital), the weather's condition line, the media artwork's shape, the system widget's use or temperature and GPU row, the calendar's next event, the date's color and year, the battery's percentage, the note's color, the photo's picture and shape, and the apps' source. They're set in edit mode's Widget card; Settings → Widgets → Home screen also sizes, adds and removes them.
- **Clicks:** out of edit mode a click on the clock, date or calendar opens the calendar, the weather its forecast (wttr.in), the system widget a system monitor (btop in the terminal), the battery Power settings and the photo its picture; media, notes and apps keep their own controls.
- **Menu:** a right-click on bare desktop (or `ipc call home menu ""`) opens the home menu at the pointer: **Edit home**, **Change wallpaper** (the file chooser), **Wallpaper & style**, **Widget settings**, **Open terminal** and **Display settings**. A right-click on a widget (or the Menu key on a focused one; `ipc call home menu <id>`) opens its menu: its icon and name, its size (Small / Medium / Large), **Customize** (edit mode with it selected) and **Remove** (in `error`). Drawn like the app menu (`surface-container-high`, `radius-xl`, `shadow-menu`, frosted when that's on) in its own layer above windows; it pops from the pointer and flips where the screen runs out. Up/Down move, Enter picks, Escape or a click elsewhere closes it.
- Reef can also draw the wallpaper itself (Settings → Look → "Draw the wallpaper", off by default so another program can): a background-layer surface with `look.wallpaper`, crossfading on change.

## Edit mode (Tide panel, left)
Mockup: `screens/EditMode.png`

- Opened with **Super+Shift+E**, the control center's Edit home button, Settings → Bar & Island → "Edit home", or `panel toggle editMode`. It shows the home screen: when the monitor's workspace has windows, it goes to the first empty workspace and comes back afterwards (the Navigator's home button does the same). Full height and `edit-panel-width` (320px) wide, with fillets on its right edge; it slides in from the left with `spatial-default`, pushes the bar aside by its width and scales the whole home screen down into the space beside it (about the right edge), so every widget, right edge included, stays in reach and a thumbnail can be dropped anywhere. The edit scrim dims the bar's strip too, at the same opacity. It holds the keyboard; **Done**, Escape or Super+E leave.
- Its cards scroll when they don't fit:
  1. A header with "Edit mode" and a **Done** button.
  2. **The selected widget** (shown while one is selected): its name, Remove and Close; **Size** (Small, Medium, Large); then its own options (segmented buttons, switches, or a picture to choose).
  3. **Home widgets**: thumbnails (`edit-thumb-height`, two columns, Media across both) for Clock, Weather, Media, System, Calendar, Date, Battery, Note, Photo and Apps. Click one (or Enter) to add it near the top-left (it's selected), or drag it onto the desktop to drop it there.
  4. **Control center**: "Customize control center", which opens the control center in its edit state.
  5. **Bar**: "Move bar to left" (or back to the bottom) for this monitor, the cay order, "Unified bar", "Workspaces in their own cay", "Show Spotlight cay", and "Bar on other monitors".
- On the desktop an `edit-scrim` of black dims the wallpaper, and widgets get a dashed `primary` outline `edit-outline-gap` outside their shape, a remove badge on the outline's top-left, and a slight wiggle (`edit-wiggle` degrees over `edit-wiggle-period`; off with Reduce motion or Settings → Bar & Island → "Wiggle while editing"). Drag a widget to move it anywhere inside the free desktop: it follows the pointer, dots show the `home-grid` it snaps to, and a `primary`-tinted outline shows the cell it will land in; let go and it springs there. Click a widget (or Enter on it) to select it: its outline turns solid (`edit-outline-selected`) and the Widget card sets it up; Delete removes it. The Island shows "Editing home · Done" (`island-editing-width` × `island-banner-height`), even over apps.

## Coral (AI assistant)
Mockups: `screens/CoralVoice.png`, `parts/Island-Coral.png`

- **Voice (M8):** Super+C (or the chat's mic and voice buttons, `ipc call coral voice`). The Island leaves the top center as the pill and grows into the Pearl (`pearl-size`, `spatial-bouncy`); the Island hides meanwhile. The Pearl pulses: three `island-accent` outlines (`coral-outline`) grow with the voice's loudness (yours while listening, Coral's while speaking, beat kicks while it writes down or thinks) up to `coral-pulse`, turn and morph between cookie shapes on the beat, and brighten from `coral-outline` opacity to full at the peaks. Coral's mark sits on a dark disc at the center. Below it, on black chips so they read over any wallpaper: "Coral · listening / writing it down / thinking / speaking" in `label-md` caps, the transcript in quotes (`body-lg`, at most `coral-transcript-width`; whisper.cpp writes it down once you stop, so it appears then rather than word by word), and **Type instead** and **Stop** (`error-container`). Listening ends by itself after a pause (Settings → Coral), or with Stop; Escape cancels. The reply is spoken in a voice for the language you used.
- **Wake word (M8):** "Hey Coral" or "Oye Coral" (also "ok", "hola") starts voice mode; anything said after it in the same breath is the request. Off by default (Settings → Coral → Wake word), never while locked or during voice mode. It's checked on this computer (whisper's tiny model, kept loaded) or in the cloud (each short burst of speech goes to the cloud service; Settings says so). Its microphone stream is named "Reef wake word" and is left out of the Island's microphone-in-use activity, which would otherwise never leave the Island.
- **After a reply:** Coral keeps listening a few seconds for a follow-up (Settings → Coral → Keep listening after a reply), then the Pearl folds back into the Island. The Island doesn't open by itself or take the keyboard: the reply waits as Coral's "Replied" activity, and the chat card opens from it, from Type instead, or on its own only when something went wrong. The card shows the reply, action buttons Coral can offer (for example "Switch to Neutral"), and an "Ask a follow-up…" field with mic and send buttons.
- **Chat (built, M8):** the Island's Coral tab (Super+C, search's "Ask Coral…", `ipc call coral ask "…"`). Header: Coral's mark (it hops round on `spatial-bouncy` while Coral thinks or replies), the name in `title-md-emphasized`, the model and where it runs (`local`, or the host) in `mono-sm`, and New conversation and Close. Questions sit right in `island-container-high` bubbles (`coral-bubble-radius`, `coral-bubble-tail` by the edge, at most `coral-bubble-width`); replies on the black in Markdown, at most `coral-reply-width`, with three hopping dots before the first word. Under a reply, the actions Coral offers (the first in `island-accent`); they run only when pressed. The conversation scrolls past `coral-chat-max-height` and follows a streaming reply. The Ask field ("Ask Coral…", then "Ask a follow-up…") ends in a `radius-md` accent send button that becomes Stop while Coral answers. Errors show in `error` with Open Settings.
- **Activity:** while Coral thinks or replies, and when a reply arrives unseen, the Island shows it (Thinking / Replying / Replied; Settings → Bar & Island can turn it off). The peek's action opens the chat.
- **App (M8):** Super+Shift+C, search's "Coral" (an app there, and a desktop entry for other launchers and the Dock), the open button in the Island's Coral tab, `ipc call coral app`. A normal window like Settings (`coral-app-width` × `coral-app-height`, inside the screen). Sidebar on `surface-container` (`settings-nav-width`): New conversation on `primary-container`, Search conversations (titles and messages), then the conversations under Today / Yesterday / Previous 7 days / Older, the current one on `secondary-container`; double-click (or F2) renames, the bin turns to "Delete for good" for 3 s. The conversation on `surface-container-low`, its column at most `coral-app-column`: a header (the title in `card-title`, the model menu: Default or any chat model the endpoint lists, with where it runs, in `mono-sm`), then the messages: questions on the right in `surface-container-high` bubbles (at most `coral-app-bubble-width`) with their images (`coral-app-thumb` squircles) and file chips above; replies in Markdown, selectable, with what the model thought folded above ("Thought it through"), the actions Coral offers, and Copy / Regenerate / the model under them; questions get Copy and Edit (edit asks again from there). Empty: Coral's mark, "What can I help with?" and four starting points. The composer (`radius-xl` card): attachments (thumbnails or chips, removable), the question (grows to `coral-composer-max`; Enter asks, Shift+Enter a new line), Attach, Speak and Send / Stop. Files can be dropped anywhere on the window. Ctrl+N starts a new conversation, Escape stops a reply. Conversations are shared with the Island's Coral tab and voice mode, and the model names each one after its first reply.
- **Settings → Coral:** where each part runs (Chat, Listening, Speaking: "This computer" or "Cloud", segmented buttons); the cloud (endpoint, API key in a hidden field that's saved privately and never shown back, with Forget the key; or an environment variable; chat, speech-to-text and text-to-speech models and the voice); this computer (local server and model); Offer actions; and voice (on/off, Speak replies, listening language Detect / Español / English, what's missing, Look again). Coral works with any OpenAI-compatible service, local or cloud; with no model set it uses the service's first chat model.

## Settings app
Mockup: `screens/Settings.png`

- A normal window (`settings-width` × `settings-height` times the zoom, kept inside the screen; `hypr/reef.lua` floats and centers it, and Hyprland draws its rounding and border) with a `settings-nav-width` sidebar on `surface-container` listing the pages in Pixel-style groups, each a card of rows on `surface-container-low` (outer corners `radius-xl`, inner ones `radius-xs`, `space-half` between rows, `space-2` between cards) with every icon on a `settings-nav-icon` circle in its group's tint: **Personalize** (Look, Widgets, Bar & Island, Lock screen), **Connections** (Network, Bluetooth), **Device** (Displays, Sound, Keyboard & shortcuts, Power & performance), **Apps & Coral** (Apps, Coral) and **System** (Accessibility, About). Settings draws all its text and icons `settings-text-scale` times the shell's (the window's `textScale`, which StyledText and Icon read), so nothing looks small in the big window. Pages have room to breathe: `settings-page-padding` at the sides, `settings-gap` between sections, and section cards with `settings-card-padding` inside and `settings-card-gap` between rows. The sidebar scrolls when it doesn't fit. Changing the zoom while Settings is open resizes the window to match, and two-column choices stack into one below `settings-two-column-min`. The current page's row turns into a `secondary-container` pill (`spatial-fast`). Above them, "Search settings" lists the matching settings across pages; picking one opens its page. A close button sits top-right.
- Opened with **Super+,**, "Settings" in search (an app there, and a desktop entry for other launchers and the Dock), the control center's Settings button, `reef settings [page]`, and the quick menus' "… settings" buttons (which open the matching page). Inside Settings those menus' buttons open the advanced tools instead (nm-connection-editor, blueman, pavucontrol).
- Pages put their settings on `surface-container-high` `radius-xl` cards under `settings-section` labels; every change is saved to Config at once.
- **Look page:**
  - A wallpaper card with a preview, seed color swatches (the wallpaper's most colorful colors), "Change wallpaper" (the file chooser: Nautilus's picker through the desktop portal, a small floating window centered on the screen and themed like every libadwaita app; Reef's other pickers, the home logo, the photo widget and Coral's attachments, use it too), and "Use static color" (or "Use wallpaper colors" while a static color is set).
  - **Palette**: `settings-palette-card` option cards: Wallpaper (its seed colors as dots) and each classic palette (its accents on its own surface, in the current mode).
  - Button groups for **Colorfulness** (Mono / Neutral / Tinted / Vivid / Deep; with the Wallpaper palette only), **Theme** (Auto / Light / Dark), and **Transparency** (Solid / Frosted: the frosted material in DESIGN.md → Color; a note says it stays solid while Blur is off). The selected option is a filled `primary` pill with a check.
  - **Home logo**: Reef / Distro logo / Custom image (`radius-option` cards, the chosen one ringed in `primary`). The choice shows on the Navigator's home button and the lock screen.
  - **Tint app icons** (Apps card; `look.tintIcons`, off by default): app icons in the Dock, its app menu, search, the switcher, the overview's empty windows, the apps widget and Settings → Apps are drawn only in the scheme's colors, with none of their own left: each pixel's brightness maps onto a ramp from a dark `primary` tone (`on-primary` in the dark theme, `on-primary-container` in the light one) to a light one (`on-primary-container` / `primary-container`), so the shading stays (`components/AppIcon`, `assets/shaders/icontint.frag`). The tint eases in and out on `effects-default`. Notification images stay as they are.
  - "Draw the wallpaper".
  - "Color Hyprland's borders" (on by default): with Reef's Hyprland config, window borders, shadows and groupbars follow the scheme live.
- **Displays:** every monitor Hyprland knows, turned-off ones included: **Use this display** (off turns it off in Hyprland, `monitors.<name>.disabled`, applied at start and after every config reload; on again reloads Hyprland's config, which brings it back with its own rule; the last display in use can't be turned off), then, while it's in use, bar (and its position), Island, home widgets, rounded corners; Night light and its warmth.
- **Bar & Island:** the bar's switches, workspace count and clock format; the Island's peek, hiding over apps, recording detection and drops; each activity; home (Edit home, Reset widgets, wiggle, weather location and unit); notifications, OSD and toasts; clipboard size, file search, focus lengths and calendars.
- **Apps:** **Default apps**: one row per kind (web browser, files, terminal, email, text editor, images, videos, music, PDF) with the current app; a row opens the apps that can handle it as pills, the chosen one on `primary-container`. **Dock**: the pins in order, each with move earlier / later and unpin. **Apps in search**: a filter field, then every app with a pin button and a "Show in search" switch (the first 40 until "Show all").
- **Widgets:** **Home screen**: the widgets on the focused monitor, each with a Small / Medium / Large picker (`settings-size-picker`) and Remove, chips that add each kind, Edit home and Reset widgets; then the clock's live preview, hour ticks, second hand, numbers, face color and shape.
- **Lock screen:** the Pearl's live preview on the wallpaper (show the current activity, date, hop on the minute, Preview lock screen), then its face (clock, analog, system), color (black, primary, secondary, tertiary) and shape; the background (Blurred desktop or Wallpaper), You, the status and power buttons; locking (when the lid closes, before sleep).
- **Bluetooth:** the switch, then **Paired devices** first (connected ones on `primary-container`; a click connects or disconnects, a trailing button forgets one), then **Pair new device**, which opens the pairing view inside the page: a back button, and the devices nearby while it scans (a click pairs; once paired a device moves up to the list). **Advanced Bluetooth settings** opens blueman or bluetoothctl.
- **Sound, Network:** the matching quick menu, plus the microphone on Sound and a **Sounds** card: the master switch, Sound volume, and one switch per sound (turning one on plays it once).
- **Coral:** endpoint, model, the environment variable holding the API key (the key itself is never stored), voice. Coral arrives in M8.
- **Keyboard & shortcuts:** **Keyboard layouts**: the layouts Super+Space cycles through, each with its code (on `primary-container` for the current one), name, move up/down and remove; "Add a layout" narrows every xkb layout and variant (`evdev.lst`) as you type, and a row adds it; "Show the layout in the bar". Reef applies them to Hyprland live (`hyprctl eval`) and again after a config reload (`keyboard.layouts`; empty leaves Hyprland's `input.layout` alone). Then the default shortcuts.
- **Power & performance:** the authentication dialog, the low-battery level; **Performance mode** (Off / On battery / On; "On battery" also counts Power saver, and it's only offered with a battery), which while on turns off blur, shape morphs, the visualizer, live thumbnails, the edit-mode wiggle and the Pearl's hop, with a line saying whether it's on now; then blur, shape morphs, the visualizer and its frame rate, and live thumbnails for the rest of the time.
- **Accessibility:** Reduce motion, animation speed, **Zoom** (75–150%: the whole shell, sizes, spacing, corners and text together), text size, spacing and corner roundness.
- **About:** the Reef lockup, the system, Quickshell and Hyprland versions, and where the settings file lives.

## Keybinds (defaults)

Super plus a letter reaches every part of the shell; the window manager keeps Super+Return, W, E, Q, F, P, G, J, S, the arrows and the numbers. Reef's keys live in `hypr/reef.lua`, the window manager's in `hypr/config/reef/binds.lua`; both can be moved or freed from `~/.config/hypr/user/variables.lua` (`shellKeys`, `keys`), and `reef doctor` (`hypr/check-binds.lua`) fails if two binds share a key. The editor, the hyprpicker app, and the music, chat and to-do special workspaces no longer have keys (search opens apps; Reef has its own color picker).

| Keys | Action |
| --- | --- |
| `Super` (left or right, tapped alone) | Search |
| `Super` (held) | Show the workspaces in the bar |
| `Super + H` or `Super + D` | Home (an empty workspace) |
| `Super + O` or `Super + Tab` | Workspace overview |
| `Super + N` or `Super + A` | Control / notification center |
| `Ctrl + Super + N` | Customize the control center |
| `Super + Shift + N` | Do not disturb |
| `Super + C` / `Super + Shift + C` | Coral (voice; the Island chat until voice is set up) / the Coral app |
| `Super + ,` | Settings |
| `Super + /` | Settings → Keyboard & shortcuts |
| `Super + Space` | Next keyboard layout |
| `Super + I` or `Super + M` | Open or close the Island (Tab between controls, Escape to close) |
| `Super + Shift + I` | Put the activity in the circle beside the Island on the Island |
| `Super + V` (or `Super + Alt + V`) | Island → Clipboard |
| `Super + Shift + V` | Island → Shelf |
| `Super + T` | Island → Tools |
| `Super + .` | Island → Tools (emoji) |
| `Super + Shift + P` | Pick a color from the screen |
| `Alt + Tab` (hold Alt) | Window switcher; `Alt + Shift + Tab` steps back |
| `Super + Shift + E` | Edit mode (Done, Escape or the same keys again to leave) |
| `Super + B` | Keyboard focus to the bar (Tab between controls, Escape to leave) |
| `Super + L` / `Super + Shift + L` | Lock / sleep |
| `Super + Escape` or `Ctrl + Alt + Delete` | Power actions |
| `Ctrl + Alt + C` | Clear notifications |
| `Print` / `Alt + Print` / `Super + Shift + S` | Screenshot of the screen / the window / a region |
| `Super + R` (or `Ctrl + Alt + R`), `Super + Alt + R`, `Super + Shift + Alt + R` | Record the screen, with sound, a region (again to stop) |
| `Ctrl + Super + Space / = / - / Backspace` | Play or pause, next, previous, stop |
| `Super + Shift + M` | Mute |
| Volume, brightness and media keys | Change the level and show the OSD |
| `Super + Return`, `W`, `E` | Terminal, browser, files |
| `Super + Q` / `Super + Shift + Q` | Close / kill the window |
| `Super + F` / `Super + Alt + F` / `Super + Alt + Space` | Fullscreen / maximize / float |
| `Super + 1…0`, `Super + Alt + 1…0`, `Super + Shift + 1…0` | Go to a workspace, move the window there, send it there and stay |
| `Super + Alt + O` / `Super + Shift + O` | Focus the other monitor / move the window there |
| `Super + S`; `Ctrl + Shift + Escape` | Scratchpad; system monitor (special workspaces) |

## The `reef` command

`bin/reef` (in `/usr/local/bin` after `reef install`) drives the running shell as well as installing it; each shell command calls one of the IPC targets in `modules/Commands.qml` (`qs -c reef ipc call …`, or `qs -p $REEF_SHELL` for a checkout). `reef help` lists them all:

- Surfaces: `reef search ["text"]`, `overview`, `home`, `island [tab]`, `edit`, `power`, `lock [preview]`, `control-center [edit]`, `settings [page]`, `coral [ask "…" | app | voice | stop | new]`, `clipboard`, `emoji`, `shelf`, `tools`, `color-picker`.
- Capture: `reef screenshot [region|screen|window]`, `reef record [screen|sound|region|stop|status]`.
- Levels and media: `reef volume [N|+N|-N|mute]`, `mic-mute`, `brightness [N|+N|-N]`, `media [toggle|next|previous|stop|status]`.
- Keyboard: `reef layout [next|list|current|add <code> [variant]|remove <n>]`.
- Toggles and time: `reef dnd`, `night-light`, `dark-mode`, `keep-awake [30m|off]`, `focus [minutes|stop]`, `timer <5m|stop>`, `calc <expression>`.
- Look and home: `reef wallpaper [image]`, `theme [auto|light|dark]`, `colors`, `widget [list|add <kind>|remove <id>|size <id> <size>|reset]`.
- Anything else: `reef config get [key]`, `reef config set <key> <json>` (e.g. `bar.unified true`), `config edit|path`, `reef action <name>` with `reef actions` listing every action, `reef notifications clear`, `reef status`, `reef keys`.
