# Brief: bar styles, new cays, edges and behavior

A prompt for an agent (or a person) building this in the Reef repo. The design was settled in a brainstorm; the mockups in `design/mockups/` show it. Where this brief and the mockups disagree, the brief wins; where it's silent, follow `docs/DESIGN.md`, `docs/MOTION.md` and `docs/SURFACES.md`.

---

## Prompt

You're working on **Reef**, a Quickshell (Qt 6 / QML) desktop shell for Hyprland. Read `CLAUDE.md` first and follow it exactly: no hardcoded design values (everything from the `theme/` singletons, generated from `design/tokens.json`), all motion through `Motion` (spatial springs for position, size and shape, effects springs for opacity and color, interruptible, respecting Reduce motion and the speed multiplier), every feature behind a `Config` setting (per monitor where it makes sense), services apart from UI, Quickshell APIs checked against the installed version, and 4.5:1 text contrast with every control keyboard-reachable and labelled.

Today the bar offers little customization: one look (separate cays), an optional unified backdrop, bottom or left, and a reorderable cay list with one `|` gap. Your job is to turn it into a system of **three independent settings plus a cay layout**:

| Setting | Values | Scope |
| --- | --- | --- |
| **Style** | Cays, Atoll, Sandbar, Harbor, Shoreline, Jetty, Strait, Buoys | global default, per-monitor override |
| **Edge** | bottom, top, left, right (Strait: a pair) | per monitor |
| **Behavior** | Always, Dodge, Auto-hide (+ an optional handle) | global default, per-monitor override; per edge for Strait |
| **Cay layout** | three zones (start · center · end) holding any of 12 cays | per style until edited, then the user's own |

Keep the shell runnable after every step (`qs -p ./reef`). Work in the order of **Steps** below, one roadmap item at a time.

### Read first

1. `README.md`, `docs/DESIGN.md`, `docs/MOTION.md`, `docs/SURFACES.md` (Bar, Island, Control center, Edit mode), `docs/ARCHITECTURE.md` (bar notes, layer-shell gotchas), `docs/ROADMAP.md`.
2. The current bar: `reef/modules/bar/` (`Bar.qml`, `BarCays.qml`, `CayOrder.qml`, `Dock.qml`, `Navigator.qml`, `Spotlight.qml`, `Status.qml`, `StatusItem.qml`, `WorkspacesCay.qml`, `WorkspaceNumbers.qml`), `reef/components/Cay.qml`, the `bar` block in `reef/services/Config.qml`, `reef/modules/editmode/`, and how the left bar and the unified backdrop (fillets, bulges, `FilletRegion`, `FrostRegion`) work today.
3. The mockups (open the HTML for exact sizes; the PNGs are renders of it):

| Mockup | Shows |
| --- | --- |
| `screens/BarStyle-Cays.png` | Cays (the default, unchanged) |
| `screens/BarStyle-Atoll.png` | Atoll (today's unified bar as a style) |
| `screens/BarStyle-Sandbar.png`, `screens/BarStyle-Sandbar-Beached.png` | Sandbar floating, and beached under a window |
| `screens/BarStyle-Harbor.png` | Harbor with a hovered tile and its label |
| `screens/BarStyle-Shoreline.png` | Shoreline on top, the Island as a notch |
| `screens/BarStyle-Jetty.png` | Jetty with a window open |
| `screens/BarStyle-Strait.png` | Strait, top + bottom |
| `screens/BarStyle-Buoys.png` | Buoys, the Dock bloomed under the pointer |
| `screens/BarTop.png` | Cays on top, the Island in its slot with a second activity |
| `screens/BarTop-Peek.png` | Atoll on top, the Island's peek flaring out under the bar |
| `screens/BarRight.png` | Cays on the right, the control center on the left |
| `parts/Cays-New.png` | The new cays, horizontal and vertical |
| `parts/Bar-Behavior.png` | Auto-hide (hidden with handle, revealed) and Dodge |

The mockups were drawn with Reef's dark tinted reference values. Their few new sizes are listed under **Tokens**; add those to `tokens.json` and regenerate the theme. Don't copy hex values or pixel sizes from the HTML into QML.

### Step 0: spec before code

Before writing QML, make the docs true for what you're about to build (CLAUDE.md: docs change in the same change as the design):

- `docs/DESIGN.md`: vocabulary (the eight style names, the new cays, the Island slot), §10's settings table (Style, Edge, Behavior per monitor; Cays layout).
- `docs/SURFACES.md`: rewrite **Bar** around style, edge, behavior and zones; add "Bar on top" and "Bar on the right" next to "Bar on the left"; add the Island-slot exception to the Island's "never reserves space"; the control center's side rule; the OSD's offset rule; edit mode's Bar section and island placement.
- `docs/ARCHITECTURE.md`: the new config keys, new files, and new services (Tray, Helm's window source).
- `docs/ROADMAP.md`: a new milestone, **M11 — Bar styles**, with one unticked item per step below.
- `design/tokens.json`: the tokens below, then regenerate.

### Locked decisions

#### Zones and the cay registry

- `bar.cays` (one list, `|` as the gap) becomes **three zones**: `start`, `center`, `end`. Start packs from the bar's start, end from its far end, center is truly centered on the bar (not between its neighbours). Migrate: items before `|` go to `start`, after it to `end`, `center` empty.
- **Cays (12):** `dock`, `navigator`, `workspaces`, `spotlight`, `status`, `clock`, `flotsam`, `helm`, `sonar`, `lagoon`, `shanty`, `spacer`. No duplicates, except `spacer`.
- **Clock splits out of Status.** By default it's docked: placed immediately before `status` in the same zone, it renders inside the Status cay exactly as today (clock, `cay-status-split`, controls). Placed anywhere else it's its own cay. Clicking it opens the calendar menu either way.
- **Any cay can be removed**, using fallbacks that already exist: no Navigator → search opens as the floating bottom panel (today's left-bar search), power actions as the Pearl centered; no Status → quick menus open inside the control center, and the control center opens from its keybind; no Dock → nothing replaces it.
- **Each style has a default layout** (below). Until the user edits the layout (`bar.layoutEdited`), switching style switches layout. After that, switching style keeps the user's zones.

#### The eight styles

Each style is data: a token set (`bar-style-*`), a flush/floating flag, whether cays are separate pills or bare items on one surface, and a default layout. Avoid one QML file per style with its own magic numbers; share the cay components and give them the few variants a style needs (bare, compact, buoy, vertical).

| Style | Shape | Default layout (start / center / end) | Signature motion |
| --- | --- | --- | --- |
| **Cays** *(default)* | Separate floating pills, `cay-height`, `space-2` apart, `shadow-float` | dock, navigator, spotlight / — / clock, status | Reordering slides cays into place |
| **Atoll** | The same pills, no shadows, on a flush `surface-container-low` backdrop with concave `radius-xl` fillets (today's unified bar) | as Cays | The backdrop bulges around a cay that grows (exists) |
| **Sandbar** | One floating `radius-full` pill along the whole edge; groups separated by space, never dividers | navigator, dock / spotlight / clock, status | **Beaching**: when a window on the monitor's active workspace touches the bar's area (its edge within `gaps_out` of the bar), the pill springs flush to the edge, its ends reach the screen corners and fillets grow (`spatial-default`, one spring); it floats again when none does. Beached, it looks exactly like an Atoll backdrop with bare items. |
| **Harbor** | Everything centered: Navigator and a compact Status flank a taller Dock (`bar-harbor-tile`, `bar-harbor-dock-height`) | — / navigator, dock, clock, status (compact) / — | A hovered tile grows to `bar-harbor-tile-hover`, its neighbours to `bar-harbor-tile-near`, the others make room (the quick toggles' button-group motion); the label pops above it. Opening an app pops its tile in and the group re-centers on a spring. |
| **Shoreline** | A slim flush strip (`bar-shoreline-height`) along the whole edge, items bare on `surface-container-low` | navigator (inline numerals), helm / clock / flotsam, status | On top, the Island hangs from the strip's center as a notch (`bar-notch-depth` below the strip, `bar-notch-fillet` concave fillets) and expands down out of it |
| **Jetty** | A flush full-length backdrop (`cay-height` + 2 × `bar-unified-padding`) with bare items and hover state layers; Status is one `radius-full` pod | spotlight / navigator, dock / flotsam, clock, status | The centered group stays centered as apps open and close; the focused app's indicator (`bar-jetty-indicator`) stretches as it slides between tiles; running apps get a short dot |
| **Strait** | Two edges: the Dock alone on edge A, centered and floating; everything else on edge B | A: — / dock / —; B: navigator / — / spotlight, clock, status | Opening search or the power actions sinks edge A into its edge |
| **Buoys** | Every cay rests as a `cay-height` circle with one glyph: Reef mark, the active workspace numeral, artwork in an M3E cookie, the clock stacked `09`/`41`, a battery ring | navigator, workspaces, dock / spotlight / clock, status | Hover (or focus) blooms a buoy into its full cay (`spatial-default`, width and corners), neighbours move aside; it folds back `menu-close-delay` after the pointer leaves. The Dock buoy's glyph is the focused app's icon. |

- **Migration:** `bar.unified: true` becomes `bar.style: "atoll"`; remove `bar.unified` after migrating.
- **Frosted:** floating styles (Cays, Sandbar floating, Harbor, Buoys, Strait's Dock) frost each pill; flush styles (Atoll, Sandbar beached, Shoreline, Jetty) frost the backdrop and keep the cays on it solid, as the unified bar does today. The Island is never frosted.
- **Strait edge pairs:** top + bottom (default: controls on top, Dock at the bottom) or left + right. Store it as `strait.controlsEdge`, with the Dock on the opposite edge.

#### Edges

- **Bottom** and **left** work as today, for every style. On a side edge Shoreline becomes a thin rail and Jetty a centered column, and the vertical forms in `parts/Cays-New.png` apply.
- **Right** mirrors left: tiles stack with the running dot on the right (edge) side, the app menu and Power off label open to the left, Status menus grow leftward beside the column, search opens as the bottom panel.
  - **The control center opens from the left** on a monitor whose bar (or Strait's controls edge) is on the right: it slides in from the left, its fillets on its right edge, its outer corners the screen's left corners. "Panels push the bar" doesn't apply there (they never meet), except in Strait left + right, where the panel opens away from the controls edge and pushes (or covers) the Dock edge.
  - The volume/brightness OSD stays on the right but floats `space-4` from the bar's inner edge instead of the screen's.
  - In edit mode's Control center section the edit islands go to the bottom-right corner instead of bottom-left.
- **Top:** the bar's center zone becomes the **Island slot**:
  - The Island keeps its resting size (`island-collapsed-*`, its activity widths) and sits in the middle of the center zone; center-zone cays split around it, half on each side. It's a locked chip in the zones editor: it can't be moved or removed.
  - Floating styles: it sits in line with the cays, centered on the cay line. Flush styles: it hangs from the backdrop as a notch with concave fillets (`screens/BarStyle-Shoreline.png`).
  - It's always visible there; it doesn't hide over apps, because it lives inside the bar's exclusive zone. Write this exception into SURFACES.md.
  - **Peek and expanded:** the part in the bar stays the slot's width (the neck); the body flares out below the bar with concave fillets and grows to the tab's size. Neighbouring cays never move. The tab circles sit left of the body, top-aligned with its first row below the bar. Notifications drop out of the slot the same way (`screens/BarTop-Peek.png`).
  - **The second-activity circle** slides out to the right inside the bar line; the center cays on that side spring aside by its width (`screens/BarTop.png`).
  - **Spotlight** skips whatever the Island is showing right now and falls back to its default (weather or system); the top-edge default layouts leave Spotlight out.
  - The Island leaves the slot (back to its usual hover-drop at top center) when: the Island is off on that monitor (no slot, the center cays close up), the bar's behavior is Dodge or Auto-hide, or the bar is on another edge. Strait top + bottom puts the slot in the controls edge.
  - Search, quick menus and power actions grow downward from their cays.
  - Moving the bar to the top: the cays fly up on `spatial-slow` and the Island drops into its slot on the same spring; Reduce motion crossfades both.
- **Edit mode:** the edit islands sit on the edge opposite the bar, or at the bottom when the bar is on a side. In the Bar section with the bar on top, the Island stays in its slot instead of stepping aside to the top-left.

#### Behavior

| Value | Reserves space | Shown when |
| --- | --- | --- |
| **Always** *(default)* | yes | always, except over fullscreen windows |
| **Dodge** | no | no window on the monitor's active workspace overlaps the bar's rect; it slides off when one does, and comes back when it leaves or the pointer reaches the edge |
| **Auto-hide** | no | the pointer rests on the edge for `bar-reveal-delay`; it leaves `bar-hide-delay` after the pointer does |

- **Handle** (`bar.handle`, on by default): while hidden, a `bar-handle-width` × `bar-handle-height` pill in `on-surface-variant` at `bar-handle-opacity`, centered on the edge.
- **Reveal** also on: holding Super (`super-hold-delay`), Super+B, opening search or the power actions, a quick menu opened by keybind, edit mode's Bar section. It stays while a menu that grew out of it is open or a field in it is being typed in.
- **Motion:** slide along the edge's normal on `spatial-default` plus an `effects-default` fade; Reduce motion fades only.
- **Sandbar** beaches whenever a window is under or against it, whatever the behavior: a revealed Sandbar over a window is always flush.
- **Strait** has a behavior per edge (`strait.dockBehavior` and the main one); the classic combination is controls Always, Dock Auto-hide.
- Note for the docs and Settings: Hyprland's tiled windows fill the work area, so on a workspace with tiled windows Dodge behaves like Auto-hide. Say it once in the user guide (`docs/site/bar.md`), not in Settings (no how-to text in menus).

#### The new cays

| Cay | Holds | Interaction | Vertical form | Service |
| --- | --- | --- | --- | --- |
| **Flotsam** | Background apps (StatusNotifierItem); the first `bar.flotsam.visible` (default 3), the rest in a `+N` chip | Click activates, right-click opens the app's menu (as a Reef menu, `surface-container-high`, `radius-xl`); `+N` grows into a menu listing the rest | icons stacked, `+N` last | new `services/Tray.qml` over `Quickshell.Services.SystemTray` (check the installed version; menus via its menu opener) |
| **Helm** | The focused window's app icon, title (`bar-helm-text-max`) and secondary text | Hover (or focus) reveals Pin, Float, Fullscreen, Close; the cay grows to fit them | app icon only, title in a tooltip | Hyprland's active window (`Quickshell.Hyprland`; check what 0.3.2 exposes, else `hyprctl activewindow -j` through `Process`); actions via Hyprland dispatches |
| **Sonar** | CPU, memory, GPU, each as a label, a sparkline (`bar-sonar-spark-*`) and a value; which metrics is a setting | Click opens the system monitor (default app) | icon over value | `services/SystemStats` plus a short history ring buffer; while Sonar is shown, the Spotlight's System default hides |
| **Lagoon** | 3–5 quick toggles chosen from the control center's tiles; ON is a `primary-container` pill, OFF a squircle (the tiles' own morph) | Click toggles; right-click opens the tile's menu where it has one | stacked | reuses the control center's tile definitions and actions; no duplicates of their logic |
| **Shanty** | The current synced lyric line over the next (`bar-shanty-text-max`, faded at the end) | Click opens the Island's Now tab | the lyrics glyph only | `services/Lyrics` |
| **Clock** | Time, optional date (`bar.clockDate`) | Click: calendar menu | `09`/`41` stacked, `wdth` 75 (as the left bar's clock) | `services/Time` |
| **Spacer** | Nothing; pushes cays apart within a zone. Visible only in edit mode (a dashed `primary` outline with a remove badge) | — | same, vertical | — |

Every new cay folds away (width to 0 on `spatial-default`, its gap with it) when it has nothing to show: Flotsam with no tray apps, Helm with no window, Shanty with nothing playing or no lyrics.

Spares, not to be built now: Logbook (a sticky note line), a Coral cay (a prompt field), Anchor (power, profile and battery). List them under "Later" in the roadmap.

#### Editing

- **Edit mode → Bar section:** replace "Bar on the left" with an **Edge** control (four positions, this monitor) and add a **Style** control (the eight names; hover grows each to its name, as the section's toggles do); remove "Unified bar". **Reorder cays** becomes the zones editor: the cays get a remove badge, drag (or arrow keys) moves them within and between zones, the Island slot shows as a locked chip on the top edge, and an **Add cays** row lists the absent cays as pills with a plus (the control center edit state's pattern). Changes apply live.
- **Settings → Bar & Island:** Style (option cards with a small preview of each), Edge per monitor (also in Settings → Displays), Behavior and Handle, the zones editor, and each cay's options (Flotsam visible count; Helm secondary text on/off; Sonar metrics; Lagoon's toggles, picked from the tile list; Clock format and date). No how-to text.
- **CLI:** `reef config set bar.style harbor` and friends work through the existing `reef config`; add `reef bar style|edge|behavior <value> [--monitor NAME]` only if the existing CLI has a pattern for shortcuts like it.

### Tokens

Add to `design/tokens.json` (values are the mockups'; adjust only with a reason, and say why in the doc):

| Token | Value | Usage |
| --- | --- | --- |
| `bar-shoreline-height` | 32px | Shoreline's strip |
| `bar-notch-depth` | 12px | how far the Island notch hangs below a flush top strip |
| `bar-notch-fillet` | 6px | concave fillets where the notch leaves the strip |
| `island-neck-fillet` | 8px | concave fillets where the Island's peek or body leaves its neck under the bar |
| `bar-harbor-tile` | 44px | Harbor's Dock tiles (radius from the concentric rule: `radius-harbor-tile` 14px) |
| `bar-harbor-tile-near` | 50px | a hovered tile's neighbours |
| `bar-harbor-tile-hover` | 56px | the hovered tile |
| `bar-harbor-dock-height` | 60px | Harbor's Dock cay |
| `bar-jetty-indicator` | 16 × 3px | the focused app's indicator in Jetty (running: 6 × 3px) |
| `bar-handle-width` / `bar-handle-height` | 72px / 4px | the hidden bar's handle |
| `bar-handle-opacity` | 0.6 | the handle (in `opacity`) |
| `bar-reveal-delay` | 250ms | Auto-hide: pointer rest on the edge before it shows |
| `bar-hide-delay` | 600ms | Auto-hide and Dodge: delay before it leaves |
| `bar-helm-text-max` | 220px | Helm's title before it elides |
| `bar-shanty-text-max` | 190px | Shanty's line before it fades |
| `bar-sonar-spark-width` / `-height` | 32px / 14px | Sonar's sparklines |

Buoys use `cay-height` for their circles; Sandbar and Atoll use `cay-height` and `bar-unified-padding`. Lagoon's toggles are `cay-button`.

### Steps (one roadmap item each, the shell runnable after each)

1. **Spec and tokens** (Step 0 above).
2. **Config model and migration:** `bar.style`, `bar.behavior`, `bar.handle`, `bar.zones` (+ `bar.layoutEdited`), per-monitor `edge`/`style`/`behavior` overrides, `bar.strait.*`; migrate `bar.cays` and `bar.unified` and `monitors.<output>.barPosition` (bottom | left today) into the per-monitor edge. A cay registry (id → component, its vertical form, whether it's present) replacing the hardcoded order in `BarCays`/`CayOrder`. No visual change yet.
3. **Edges:** generalize the left bar to any edge: anchors, exclusive zone, vertical forms mirrored for the right, menus and search growing the right way, the control center's side rule, the OSD offset, the edit islands' placement. Check the input-mask and blur-region notes in ARCHITECTURE.md (surfaces created at full size; `FrostRegion` bounds inside the window).
4. **Island slot** on the top edge, including peek/expanded flaring, the second-activity circle, Spotlight skipping the Island's activity, and the fallbacks when it leaves the slot.
5. **Clock split and Spacer.**
6. **Styles, one at a time:** Atoll (rename the unified bar), Sandbar (with beaching), Harbor, Buoys, Jetty, Shoreline, Strait. Each matches its mockup before the next starts.
7. **New cays:** Flotsam (with the Tray service), Helm, Sonar, Lagoon, Shanty.
8. **Behavior:** Always, Dodge, Auto-hide, the handle, the reveal triggers, Strait's per-edge behavior.
9. **Editors:** edit mode's Bar section (Edge, Style, the zones editor with Add cays), Settings → Bar & Island, the CLI; then `docs/site/bar.md` and `docs/site/settings.md`.

### Checking your work

- Compare each style and edge against its mockup by screenshot (`grim`), at the mockup's 1280×800 where you can.
- **Never send synthetic keyboard or pointer input to the live shell** (it once suspended the machine). Drive it with IPC (`qs -p ./reef ipc call …`, `reef config set …`) and screenshots; use a temporary second shell for anything interactive, as M10 did.
- Run `reef/scripts/check-contrast.py` after adding colors; every new pair must pass 4.5:1 (3:1 for non-text).
- Check with Reduce motion on (crossfades, no slides or blooms), Frosted on, Performance mode on, two monitors with different edges and styles, the Island off on one monitor, and the bar off on one monitor.
- Every new control is reachable with Super+B and Tab, and every icon-only control has a label.
- Keep everything inside the repo: don't install packages or write outside it, and ask before adding a dependency not in ARCHITECTURE.md.
- Tick an M11 item only when it matches its mockup and you've checked it by hand.

### Out of scope

- The spare cays (Logbook, Coral, Anchor), corner placements (a "Lighthouse" style) and a drawer rail ("Riptide"). List them under "Later".
- Any change to the Island's design beyond the slot, or to the control center beyond its side.
