# Control center

![The control center](../../design/mockups/screens/ControlCenter.png)

The control and notification center is a full-height panel on the right edge of the screen. Open it with `Super + N` (or `Super + A`), or by clicking the Status cay. It slides in and pushes the bar aside rather than covering it. Escape, the Status cay or a click outside closes it.

It has three cards.

## Notifications

Every notification that has left the Island, newest first, with **Clear all** in the header. Click one to run its action. `Ctrl + Alt + C` clears them from anywhere.

## Quick tiles

Sixteen tiles are available:

| Tile | What it does |
| --- | --- |
| Wi-Fi | On or off; right-click for networks |
| Bluetooth | On or off; right-click for devices |
| Do not disturb | Holds back all but critical notifications |
| Night light | Warms the screen (the warmth is in Settings → Displays) |
| Dark theme | Switches between light and dark |
| Mute microphone | |
| Screenshot | Captures a region, saves it and copies it |
| Screen record | Starts recording once the panel has slid away; shows the time while recording |
| Keep awake | Keeps the screen on and stops idle sleep |
| Focus | A focus session with Do not disturb, then a break |
| Power saver | With power profiles |
| Performance mode | Turns off blur, morphs and other heavy effects |
| Color picker | Picks a color from the screen |
| Keyboard | Next keyboard layout (with more than one) |
| Airplane mode | Wi-Fi and Bluetooth off |
| Coral | Starts voice mode |

A tile is a rounded square when off and a pill when on. Each is **small** (just its icon) or **large** (icon, name and status).

The card's header holds four buttons: **Edit** (the tiles), **Edit home** ([edit mode](home.md#edit-mode)), **Settings** and **Power actions**.

### Customizing the tiles

Press **Edit** in the header, `Ctrl + Super + N`, or run `reef control-center edit`:

- **Drag** a tile to move it; the others make room.
- **Click** a tile (or press Enter) to switch it between small and large.
- The **badge** on its corner (or Delete) removes it.
- **Add tiles** below lists the ones you aren't using; click to add.
- **Reset** brings back the defaults. **Done** or Escape finishes.

## Sliders

Volume and brightness (brightness only on screens with a backlight).

## The OSD

When the volume or brightness changes, from a key or any app, a small card slides in at the right edge with a fill bar and an icon. There's no number on purpose. You can drag or scroll it. It stays hidden while the control center is open.

## Toasts

Short confirmations, like "Copied to clipboard · Undo", rise from the bar one at a time.

## Power actions

`Ctrl + Alt + Delete`, `Super + Escape`, the power button, or the power button in the tiles header. The desktop blurs, the Pearl shows the time, and the Navigator becomes Lock, Log out, Sleep, Restart, Power off and Cancel.
