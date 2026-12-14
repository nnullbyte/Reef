# Search, overview and switcher

## Search

![Search](../../design/mockups/screens/Search.png)

**Tap Super** (either one, on its own) to search. The Navigator cay grows up into a results panel, with the search field where the cay was. The Navigator's search button and `reef search` open it too. To have search open in the middle of the screen instead (the field on top, results below), set Settings → Search & tools → **Search position** to Center.

With an empty field it lists every app, recently opened first. Type to narrow it down. Results come in groups:

| Group | What it does |
| --- | --- |
| **Calculator** | Math is worked out as you type. Enter copies the result. Start with `=` to use qalc for units, functions and currencies (needs `libqalculate`). |
| **Run** | Start with `>` to run a command, in the background or in a terminal. |
| **Apps** | Installed apps, including Reef's own Settings and Coral. Right-click (or the Menu key) for the app menu. |
| **Commands** | Things Reef can do: take a screenshot, record the screen, pick a color, Do not disturb, dark theme, keep awake, lock, power off… A bare `/` lists them all. |
| **Settings** | Jump to a setting. |
| **Files** | Files in your home folder. |
| **Coral** | "Ask Coral about …". |

Up and Down (or Tab) move, Enter opens, Escape closes.

Hide an app from search with its app menu or Settings → Apps. The calculator, run, commands and file search can each be turned off in Settings → Search & tools.

## Workspace overview

![The workspace overview](../../design/mockups/screens/Workspaces.png)

`Super + Tab` (or `Super + O`, or the Navigator's grid button). The screen shrinks into a card showing the current workspace with its windows live, and the neighbouring workspaces peek in at the sides.

- Swipe, scroll, Left and Right, or Tab move between workspaces.
- Enter or a click on a card goes there; a click on a window focuses it.
- Escape, `Super + Tab` again, or a click on the background closes it.

Below the card are the workspace number and how many windows it has. Turn off "Live window thumbnails" in Settings → Power & performance to use still pictures instead.

## Window switcher

![The window switcher](../../design/mockups/screens/Switcher.png)

Hold `Alt` and press `Tab`. The switcher opens on the previous window, with thumbnails of your windows, most recently used first. Each further Tab moves on (Shift+Tab goes back), and letting go of Alt switches to the selected window, moving to its workspace if needed. Escape cancels.

## Workspaces in the bar

Hold Super to see your workspaces in the Navigator, with the current one in a sliding pill. Scroll over the Navigator to move between them. To keep them visible all the time, turn on "Workspaces in their own cay" in Settings → Bars.
