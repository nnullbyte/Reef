# Reef

**A desktop that moves like it's alive and looks like it was made with care.**

Reef is a full desktop environment built on Quickshell and Hyprland. It takes its motion and shapes from Material 3 Expressive and its restraint from Apple: playfulness goes into **how things move and what shape they take**; **color and density stay calm**. Everything is a setting, so a user can make Reef louder, quieter, or lighter on weak hardware.

This book is the source of truth for anyone (person or agent) building a Reef surface. Tokens live in [`design/tokens.json`](../design/tokens.json). Motion is in [MOTION.md](MOTION.md), surface-by-surface behavior in [SURFACES.md](SURFACES.md), and the implementation plan in [ARCHITECTURE.md](ARCHITECTURE.md).

---

## 1. Vocabulary

Reef's components are named after the sea. Use these names in code, settings and UI copy.

| Name | What it is | Notes |
| --- | --- | --- |
| **Reef** | The desktop environment | Always capitalized, never "ReefDE" in UI. |
| **The Island** | The black pill at the top center | Reef's take on the Dynamic Island: live activities, the Shelf, quick tools, and Coral. |
| **The Pearl** | The round form the Island morphs into | Lock screen centerpiece and Coral's voice mode. Shows the current activity or a default display (clock, weather, performance). |
| **Coral** | The AI assistant | Lives in the Island. Speaks through the Pearl's wave pulse. Endpoint and model are chosen in Settings. |
| **Cays** | The separate pill segments of the bar | *Proposed name* (a cay is a small island on a reef). By default **Dock**, **Navigator** (home, search, workspaces), **Spotlight** (the special widget), **Clock** and **Status** (controls); any can be added, removed or moved, along with **Workspaces**, **Helm** (the focused window), **Flotsam** (background apps), **Sonar** (live system graphs), **Lagoon** (quick toggles), **Shanty** (synced lyrics) and **Spacers**. In the UI they have plain names (Apps, Home, Window, Tray, System Monitor, Toggles, Lyrics…), and single-purpose ones exist too: **System Menu**, **Wi-Fi**, **Bluetooth**, **Sound**, **Battery**, **Notifications**, **Keyboard** and **Power**. |
| **Bars** (components) | The bars a screen has | In code and docs a **component**; in the UI a **bar**. Each starts from a preset (**Bar**, **Menu Bar**, **Dock**, **Panel**, **Empty**) and has its own edge, height, width, style (Separate, Unified, Dock), surface and visibility, and its own cays. |
| **Context menu** | The right-click menu | One Pixel-style menu everywhere (SURFACES.md → Context menus). |
| **The Notch** | The Island's other style | The Island hanging from the top edge as a notch (in a top bar, in the bar's line), its tabs as pills along its top. |
| **The Shelf** | A tab of the Island | Temporary holding area for dropped files, images and text. |
| **Tide panels** | Panels that hug a screen edge | Control/notification center and edit mode. |

## 2. Principles

1. **Alive.** Something always responds. Hover, press, drag and state changes all get spring motion or a shape morph, never a hard cut (unless Reduce motion is on).
2. **Premium.** Color is used like Apple uses it: one accent does the work, surfaces stay quiet, text is high-contrast, and spacing is generous and consistent. Nothing glows unless it is live.
3. **Sharp.** Hierarchy reads at a glance. Every element sits on the 4px grid, corners are concentric, and type has clear steps. Playful never means sloppy.
4. **Playful in the right places.** Shapes from the M3E library appear where a moment benefits from character: password dots, toggles, the Pearl, home widgets, loading states. Body text, lists and settings stay calm.
5. **Everything is a choice.** Colorfulness, transparency, motion, sounds, which monitors get the bar or the Island, and the logo are all settings. Defaults are opinionated; overrides are first-class.

## 3. Color

### Source
The **Palette** setting picks where colors come from:
- **Wallpaper** *(default)*: every role is generated in Reef (`services/schemegen.js`, no external tool) from the wallpaper's main colors, read with Quickshell's `ColorQuantizer` and grouped into hue families; the most prominent family seeds the scheme. A **static seed color** replaces the wallpaper's. Roles follow the M3 tone recipe (primary tone 80 on dark, 40 on light, surfaces 4–22 / 90–100), so contrast matches M3; hue and chroma are CIE LCh. The values in `tokens.json` are the **reference scheme** from seed `#4a7aa5` (lagoon blue, with a `#5fa89a` seafoam tertiary) at calm chroma (primary 22, secondary 10, tertiary 20 LCh: a quiet blue, never vivid), used with no wallpaper and no seed. Reef's default wallpaper is drawn in the same lagoon blues, so a fresh install's scheme is blue too. (The mockups in `design/mockups/` predate this and still show the old coral reference; their layout and sizes still hold.)
- **A classic palette**: Gruvbox, Catppuccin, Nord, Tokyo Night, Rosé Pine, Everforest, Solarized or Dracula, each with a dark and a light variant (`color.palettes` in tokens). Reef derives the container and on-* roles from each palette's surfaces and four accents and raises any text below 4.5:1 (accents below 3:1 against the cays) until it passes. Colorfulness doesn't apply.

### The Colorfulness setting
| Setting | Surfaces | Accents | Feels like |
| --- | --- | --- | --- |
| **Monochrome** | Neutral grays | Grays too | E-ink: no color at all |
| **Neutral** | Slightly tinted by the accent's hue | **One** muted accent (low chroma): secondary and tertiary are quiet tones of its hue | macOS: quiet glass with one color |
| **Tinted** *(default)* | Tinted (TonalSpot-like) | Wallpaper accent; a second wallpaper color, when there is one, becomes tertiary | Reef's signature: surfaces that echo the wallpaper |
| **Vivid** | More tint | Stronger; keeps a vivid wallpaper's own strength; tertiary from the wallpaper | Pixel at full volume |
| **Deep** | **Pure black** on dark (pure white on light) | **One** muted accent, a touch more color than Neutral; the rest quiet tones of its hue | OLED: black glass with one bright color |

Light/dark: **Auto** (follows sunset/sunrise or a schedule), Light, or Dark.

### Rules
- **One accent per view.** `primary` marks the active thing: the selected workspace, an ON toggle, focus. If two things are `primary`, one of them is wrong.
- Containers carry state: `secondary-container` for hover and selection, `primary-container` for the main action in a group.
- `tertiary` is for delight: Coral's wave, timers, the Shelf badge. Never more than one tertiary element on screen at rest.
- **The Island is black** (`island`) with `on-island` text, in every theme. It should look like there is no screen there. Its live accent is `island-accent`: the scheme's dark `primary` (the token is the reference value). Settings → Island → Island color can swap the whole island family for Graphite, Tinted or Light when black disappears into a dark wallpaper (SURFACES.md → Island); it's never frosted either way.
- Text: `on-surface` for primary, `on-surface-variant` for secondary. Every pair meets 4.5:1 in all four themes (checked: lowest is on-surface-variant on surface-container-high, 5.2:1 in light).
- Transparency is a setting: **Solid** *(default)*, or **Frosted**. Frosted is one material across the shell's chrome: the bar's cays (solid on the unified bar, whose backdrop is the glass there, at the lighter `frosted-backdrop`, 0.9) and unified backdrop, the app menu, Tide panels (control center, edit mode), edge OSDs, toasts, the switcher and the lock screen's pills. Each is its own container color at `frosted` opacity (0.78) over the compositor's blur of what's behind, which is cut to exactly its shape (rounded ends, and the concave fillets' curves), with a `frosted-edge` hairline (on-surface at 0.12) in place of its shadow, since a shadow would show through the glass. Cards and controls on a frosted panel stay solid, so text keeps its contrast; the Island is never frosted. Switching eases on `effects-default`, and with Blur off (Power & performance) everything stays solid. **Frosted apps** (on by default with Frosted) carries it to every window: Hyprland draws them at 0.9 opacity (0.84 unfocused; `look.frosted_apps` in Reef's Hyprland variables) over its blur, through `reef_frost_apps` in look.lua, which Reef calls live; fullscreen windows, video and image viewers, games and kitty (it has its own opacity) stay solid.

## 4. Shape

Reef uses shape the way M3 Expressive does: **shape signals state and personality**.

- **Corner scale** comes from `radius-*`. Cays, buttons and ON toggles use `radius-full`, cards use `radius-lg`, and panels and widgets use `radius-xl`.
- **Concentric corners.** An inner element's radius = the outer radius minus the padding between them. Example: a `radius-xl` (28px) widget with `space-3` (12px) padding holds children at 16px (`radius-lg`). This single rule does most of the "Apple elegance" work.
- **Hyprland matches.** Window rounding uses `radius-lg`; `gaps_in` = `space-2`, `gaps_out` = `space-4`, so windows and cays share one rhythm.
- **The screen itself is rounded.** Reef masks the display corners with `radius-xl` (28px), so the desktop reads as one rounded sheet.
- **Rounded or Squared.** Settings → Look → Shape. Squared caps every corner (tokens, pills, the screen, the fillets, the windows) at `radius-squared` (4px) without changing anything else; the concentric rule still holds below that cap.
- **Tide panels are part of the screen.** The control/notification center and edit mode run the full height of the screen with no shadow. Their outer corners are the screen's own corners, and where their inner edge meets the top and bottom of the screen they flare out with **concave 28px fillets**, so the desktop beside them reads as a rounded sheet. The panel itself is `surface-container-low`, and every section inside it (notifications, quick toggles, sliders, each edit-mode group) sits on its own `surface-container` card (24px corners, 10px gaps), never on dividers.
- **Tide panels push the bar** aside rather than covering it.
- **The OSD floats.** The volume and brightness OSD is a free `radius-xl` card a `space-4` gap from the edge, with `shadow-menu`. It shows only the bar and icon, no number.
- **The M3E shape library is used almost everywhere**, with purpose:
  - **Password field:** each typed character appears as the next shape in a fixed sequence (circle, 4-sided cookie, clover, sunny, pentagon, gem…) and pops in with a fast spatial spring. A wrong password morphs them all back to circles and shakes.
  - **Toggles and tiles:** at rest a squircle (`radius-lg`); ON morphs to a pill (`radius-full`) and fills with `primary-container`.
  - **Pressed buttons** squash their corners toward the next smaller radius, then spring back. In a button group (quick toggles), the pressed button also widens and its neighbours make room, then it settles into its on or off shape. A segmented row (one choice of several) never squeezes its labels: when they don't fit side by side it wraps into rows of equal buttons, and the selected one drops its check where there's no room for it.
  - **Home widgets** choose their container shape from the library: circle for the clock, 12-sided cookie for weather, squircle for media. Edit mode lets users change it.
  - **The Pearl** rests as a soft cookie shape and morphs between shapes with the audio (see Motion).
  - **Loading:** the M3E loading indicator, which morphs through shapes instead of spinning a ring.
- **Not here:** list rows, text fields and notification cards keep plain rounded rectangles, so reading stays calm.

## 5. Type

- **Google Sans Flex** for everything in the UI. Use its axes, not just weights:
  - `wght` animates on interaction: a pressed label goes from 500 to 700 with a fast effects spring.
  - `ROND` (roundness) at 0 for body text (sharp), raised to about 50–100 on playful surfaces (the Pearl, home widget numerals, Coral's name).
  - `wdth` narrows numerals in tight spots, such as the vertical clock when the bar is on the left.
- **Google Sans Code** (mono) for keybind hints, the calculator, clipboard entries, IPs, performance stats and Coral's code blocks.
- **Settings → Look → Font** swaps the UI font: Google Sans (the design's, above), **Space Grotesk**, **Space Mono** (which also takes over the mono styles), or any installed family by name. All are bundled but the last. Every style keeps its size, weight and spacing; the roundness and width axes only apply to Google Sans Flex.
- **Emphasized** styles (`*-emphasized`) are for the moment something changes: a confirmation title, the Island's primary line, the selected item.
- **Numerals** styles are for clocks and big readings only; they never hold words.
- Global **Text size** scale in Settings multiplies every style.

## 6. Iconography

- **Material Symbols Rounded**, variable. Defaults: `wght 400`, `GRAD 0`, `opsz` matching the size (20 in cays, 24 in the Island and panels), snapped to the nearest of Material's optical sizes (20, 24, 40, 48). The shell draws them from static instances of the font at those axes (one per fill and optical size), which look the same and cost a fraction of the memory.
- **FILL 0 → 1 means active.** An inactive Wi-Fi icon is outlined; when it's on, it fills, animated over the fast effects spring.
- Icons sit on `on-surface-variant` at rest and `on-surface` or `on-primary-container` when active.
- No other icon sets in shell chrome. App icons come from the user's icon theme.

## 7. Logo

**The Reef mark is an atoll.** A single ring whose outer edge is a 6-lobed M3E cookie shape and whose inner edge (the lagoon) is a perfect circle, with a channel cut through it at the upper right. The soft outside against the precise inside is Reef in one glyph: playful shape, sharp structure. The channel echoes the gaps between the bar's cays.

Files are in [`design/logo/`](../design/logo/):
| File | Use |
| --- | --- |
| `reef-mark-color.svg` | Light backgrounds. Ring `#3f6182`, the reference light `primary` (6.2:1 on the light surface). |
| `reef-mark-on-dark.svg` | Dark backgrounds and the Island. Ring white. |
| `reef-mark-mono.svg` | One ink (black). For print, stencils, and recoloring in code. |

Rules:
- **It's one color.** In the shell, color it with a token rather than the files' fixed colors: `primary` on surfaces, `on-island` inside the Island, `on-primary-container` on the Navigator cay's home button. That way the mark follows the wallpaper.
- **Minimum size 16px.** It was checked at 20px in the Navigator cay.
- **Clear space** around it is at least the channel's width (about a quarter of the mark).
- **The channel stays at the upper right.** Don't rotate, mirror or outline the mark, and don't put anything in the lagoon.
- **Lockup:** the mark plus the "Reef" wordmark in Google Sans Flex 600, with letters 0.9× the mark's height and a gap of half the mark's width between them. Use it on the boot splash and in Settings → About.
- **Motion:** at boot the ring draws itself clockwise from the channel with `spatial-slow`, then its lobes "breathe" once (an M3E shape morph). With Reduce motion on, it simply fades in.

Setting: **Home logo** = Reef mark *(default)* · distro logo (from `/etc/os-release` `LOGO`) · custom image. The choice applies to the Navigator cay, the lock screen and the boot splash.

## 8. Sound

Sounds are **very subtle**, short (under 150 ms) and soft, at low volume, with one master toggle, a volume and per-category toggles. The sounds: lock and unlock, power menu open, Island expand (when you open it), a file landing on the Shelf, Coral starting to listen, Coral finishing a reply, notification (only when Do not disturb is off), a **mechanical switch click** on every press of the shell's controls (buttons, cays, rows, tiles, menu items, chips: `click-1…4` in turn; `toggle-on` / `toggle-off` for switches; a light `tick` for slider steps and segmented buttons), and a **mechanical key** for each character typed into the shell's text fields (`keystroke-1…3` in turn, `keystroke-erase` for erasing; peak 0.2). Clicks and Typing are categories of their own (Settings → Sound). Never a sound on hover.

They are synthesized, not recorded. Alarms are soft sine notes with gentle overtones. Everything but the alarms is mechanical instead, built from band-passed noise clicks and clacks and short pure-sine thocks gliding down, with no lasting tones: the keys a bright switch with a release about 70 ms later; the clicks a rounder, deeper tactile clack, their four variants within a few percent of each other; toggles a press and a latch; lock and unlock two latches falling or rising; power one deep thock; the Island a soft pop; the Shelf a drop; Coral two light taps; notifications two soft knocks. The notes live in `tokens.json` → `sound`, and `reef/scripts/gen-sounds.py` renders them to `reef/assets/sounds/`.

## 9. Voice (UI copy)

- Short, plain and friendly. Use sentence case everywhere ("Do not disturb", not "Do Not Disturb").
- Address the user by name only on the lock screen greeting.
- Buttons are verbs: "Power off", "Restart", "Add to Shelf".
- Coral speaks in the first person, briefly, without emoji.
- **No how-to text in menus.** Don't explain gestures or shortcuts inside panels, switchers or dialogs ("release to switch", "drag a widget here"). Keybinds live in Settings → Keyboard & shortcuts.

## 10. Settings that shape the design

| Area | Settings |
| --- | --- |
| Look | Palette (Wallpaper or a classic palette), Colorfulness (Mono / Neutral / Tinted / Vivid / Deep), Light/Dark/Auto, Transparency (Solid / Frosted), Static seed color, Font (Google Sans / Space Grotesk / Space Mono / any installed), Home logo |
| Apps | Default apps (browser, files, terminal, mail, text, images, video, music, PDF), the Dock's pins and their order, which apps search lists |
| Widgets | Clock: shape, numbers (none / 12 3 6 9 / all / big hour), face color, hour ticks, second hand, date bubble |
| Scale | Text size, Spacing, Corner roundness (multipliers on the tokens) |
| Motion | Reduce motion, Animation speed multiplier, Island hover reveal on/off |
| Bars | The bars (components) from presets, each with edge, height, width, align, style, attach, surface, visibility and reserve; their cays in three zones; each cay's options |
| Island | Style (Island / Notch), Position (Left / Center / Right), Move out of the way, color, peek, activities |
| Presets | Save, load, import and export the whole setup with its wallpaper |
| Menus | Icons in menus, Compact menus |
| Per monitor | Show bar, show Island, bar position (bottom / top / left / right), Island style and position |
| Performance | Performance mode (Off / On battery / On: everything below off at once), disable blur, disable shape morphs (use crossfades), lower Pearl frame rate, disable the audio visualizer, still window thumbnails |
| Sound | Master toggle, per-category toggles (Clicks and Typing among them) |
| Coral | Local or cloud for chat, listening and speaking; local server and cloud service (endpoint, key, models, voice); voice on/off |
