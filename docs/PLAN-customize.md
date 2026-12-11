# Plan: Customize II (components, new cays, Island placement, bug fixes)

Status: Phase 1 (bug fixes) shipped on `main` in 1.1.0. The rest is built on the **`customize-ii`** branch and becomes milestone **M19 — Customize II** in `docs/ROADMAP.md`. Each phase lands as its own runnable change.

---

## 0. Goals and the one rule that keeps it simple

The goal is KDE-level control over the edges of the screen (what's there, where, and how it looks) without making edit mode harder to use.

**Design rule for edit mode: "select what you see, edit it in one card."**
Edit mode already works this way for home widgets: click a widget and its card opens above the island with every option it has. Everything new follows the same pattern:

- Click a **component** (a bar, dock, menu bar) on the screen and its card opens with all of its options.
- Click a **cay** on a component to select it; drag it to move it.
- Click the **Island** to get its card (style and position).
- **Add** things by dragging tiles from the edit island onto the screen, the way widgets are added now.

This gives no nested menus and no settings that exist only in a submenu. Every option for a thing is in that thing's card. A card may show more rows when they apply, but it never opens a second level.

---

## Phase 1: Bug fixes (small and independent, shipped first)

### 1.1 The top-left corner of the screen doesn't take clicks. **Cause found.**

`Bar.qml:681` puts `appMenu` in the bar's input mask without a condition:

```qml
Region { item: appMenu }
```

When it's closed, `AppMenu`'s anchor is `Qt.rect(0,0,0,0)`, so it counts as "at the pointer" and clamps itself to `(space-2, space-2)`. It keeps its full size there (`app-menu-width` × its rows) and is only hidden by `opacity`. Quickshell's `Region { item }` uses the item's geometry, not its visibility. The bar surface covers the whole screen, so an invisible app-menu-sized rectangle in the top-left corner takes every click on every monitor that has a bar.

**Fix:**
- `Region { item: appMenu.visible ? appMenu : null }`.
- The same check for the Island's mask items that also stay full-size when hidden: `tabs` (`Island.qml:382`) and `activitiesPill`. Today they hide behind the body, but `tabs` is taller than the resting Island, so it blocks a small strip under the top center.
- A full check of every `mask: Region` (14 windows): each masked item has to be either zero-size or excluded when hidden. I'll add a line to ARCHITECTURE.md → Quickshell notes so this doesn't come back: "a Region follows geometry, not `visible`."

### 1.2 The music/brightness OSD leaves a rectangle behind as it leaves. **Cause found.**

`FrostRegion.qml` documents the failure itself: *"A region reaching past the surface (a surface sliding off the screen edge) makes Hyprland blur the whole surface."* That's why every FrostRegion is supposed to pass `bounds`. `Osd.qml` doesn't. As the card slides out past the right edge, its blur region runs past the surface, Hyprland blurs the whole OSD surface (the "weird rectangle"), and the rectangle disappears when the window unmaps.

**Fix:**
- `bounds: Qt.rect(0, 0, root.width, root.height)` on the OSD's FrostRegion.
- The same audit finds four more FrostRegions without `bounds`: **Toast, ControlCenter, HomeMenu, Switcher**. Toast and ControlCenter slide too, so they can show the same artifact. All five get `bounds`.
- Belt and braces: the OSD fades its card (`effects-fast`) over the last part of the slide, so a frame of shadow can't linger at the edge either.
- If you see the rectangle with **Solid** transparency too (not only Frosted), tell me. That would point to a second cause (the shadow's last frame at unmap), and the fix is to keep the surface mapped with an empty mask instead of unmapping it.

### 1.3 Pushing the cays covers the middle cays. Push turns itself off when there's no room.

**Today** (`Bar.qml:795`): when the control center opens, only the **end** zone moves (`endInset`). The center zone stays centered on the full bar length, so the panel slides over it. `fitNow` also subtracts `endInset`, so opening the panel can **fold** cays away, which is not the same as pushing them.

**New layout while pushed** (one rule, computed in `layout`):
1. The end zone packs from `length − inset`, as today.
2. The center zone stays centered when it can. If its right edge would pass the end zone's left edge minus `space-2`, it slides left exactly that far, and never past the start zone's right edge plus `space-2`.
3. The start zone doesn't move.
4. All three move on the panel's own spring (`spatial-default`), so the motion is the same as today.

**When the bar can't make room:** if `start + center + end + gaps > length − inset`, there's no non-overlapping arrangement, because the start zone would have to move too. Then:
- That bar doesn't push. The panel covers it as it would with the setting off. Cays are never folded because a panel opened (`fit` is measured with `inset = 0`).
- `BarCays.report()` also reports `pushRoom: false` for that screen.
- The "Panels push the bar" toggle (edit mode and Settings) shows as **off and disabled**, with a one-line warning in `error`: *"Not enough room on the bar."* The saved setting isn't changed, so push comes back by itself when you remove a cay or the bar gets room again.

On a side edge the control center doesn't meet the bar, so nothing changes there.

### 1.4 Simple cay names, no descriptions

Only the names you see change. The ids in `config.json` stay the same, so nobody's layout breaks.

| id | Old name · description | New name |
|---|---|---|
| dock | Dock · Apps | **Apps** |
| navigator | Navigator · Home and search | **Home** |
| workspaces | Workspaces | **Workspaces** |
| spotlight | Spotlight · Now playing | **Now Playing** |
| clock | Clock · Time and date | **Clock** |
| status | Status · Network, sound, alerts | **Status** |
| flotsam | Flotsam · Tray apps | **Tray** |
| helm | Helm · Current window | **Window** |
| sonar | Sonar · System graphs | **System Monitor** |
| lagoon | Lagoon · Quick toggles | **Toggles** |
| shanty | Shanty · Lyrics | **Lyrics** |
| spacer | Spacer · Empty gap | **Space** |

- `BarCays.plain` and `BarCays.descriptions` are removed. So are the caption line in `CayOrder`/`CayPicker` and the "Name · description" chip text. Chips show the icon and name only.
- The name stays as each control's `Accessible.name`.
- Settings → Bar & Island and the Spotlight settings group get the same names ("Now Playing").
- SURFACES.md, README and docs/site switch to the new names in the UI copy. The code may keep the old ids.

---

## Phase 2: New single-purpose cays

Today Wi-Fi, Bluetooth, battery and the rest exist only inside the Status cay. Each one can now also be a cay of its own (as on macOS and KDE). **Status stays** as the all-in-one group.

| id | Name | Shows | Click / rest | Hides when |
|---|---|---|---|---|
| `menu` | **System Menu** | Reef logo (or the distro's, per Look → Home logo) | A menu: About this computer, Settings, Edit mode, Lock, Sleep, Restart, Log out, Power off | never |
| `wifi` | **Wi-Fi** | network icon (wired too) | Wi-Fi quick menu | never (shows "off") |
| `bluetooth` | **Bluetooth** | BT icon, with a dot when connected | Bluetooth quick menu | no adapter |
| `battery` | **Battery** | icon + % (option: % on/off) | Battery menu (power profile, % , time left), which also fills the "battery menu isn't built yet" gap | no battery |
| `sound` | **Sound** | volume icon; scroll changes the volume | Audio quick menu | never |
| `notifications` | **Notifications** | bell (filled, with a count dot, or DND) | opens the control center | never |
| `keyboard` | **Keyboard** | layout code | switches layout | one layout |
| `power` | **Power** | power icon | the power actions | never |
| `date` | **Date** | the date, "Wed 10 Dec" | calendar menu | never |

(The Clock cay stays the time cay. Its "date beside the clock" option remains, and the Date cay is for layouts that want them apart, like a menu bar.)

**How they're built, without copying code:**
- A new `modules/bar/MenuCay.qml` (built; it needs PanelState and the menus, so it lives with the bar) holds the "cay grows into its quick menu" behavior that `ClockCay.qml` and `Status.qml` each implement today: grow from the cay, `radius-xl`, rest-to-open with `menu-hover-delay`, close after `menu-close-delay`, the side-edge variant. `ClockCay` is moved onto it first to prove it, then the new cays use it. `Status` keeps its own row re-forming but uses the same host for the card.
- Each new cay is a small file in `modules/bar/cays/` that binds to the services that already exist (`Network`, `BluetoothState`, `Battery`, `Audio`, `Notifications`, `Keyboard`). No new services.
- Each new cay is registered in `BarCays.all/labels/icons`, gets a `foldOrder` rank (single cays fold before Status) and a `CaySlot` loader, so it's built only while it's on a component.
- **Duplicates:** a single Wi-Fi cay next to a Status cay that also shows Wi-Fi is allowed, but Status hides its own copy of anything that has its own cay on the **same component**. You never see two Wi-Fi icons side by side.

---

## Phase 3: Components (the big one)

### 3.1 What a component is

A **component** is one thing along a screen edge that holds cays. Today's bar becomes one component. A monitor can have several, for example a menu bar on top and a dock at the bottom.

Each one has a small set of options, one segmented row each:

| Option | Values | Meaning |
|---|---|---|
| **Edge** | Bottom · Top · Left · Right | which screen edge |
| **Width** | Fit · Full | *Full*: runs the whole edge, cays in three zones (start / middle / end), as today. *Fit*: as long as its cays, one group. |
| **Align** (Fit only) | Start · Center · End | where a Fit component sits on its edge (left/middle/right, or top/middle/bottom on a side) |
| **Attach** | Floating · Attached | *Floating*: `space-2` from the edge, rounded all round, `shadow-float`. *Attached*: flush to the edge, joined by concave `radius-xl` fillets (like a Tide panel; the screen corner rounds a Full one). |
| **Style** | Separate · Unified | *Separate*: cays are pills. *Unified*: one backdrop behind them (today's `bar.unified`). |
| **Surface** | Theme · Solid · Frosted · Clear | *Theme* follows Look → Transparency. *Clear* has no backdrop and no pill fill (see 3.6 for contrast). |
| **Visibility** | Always · Hide over windows · Auto-hide | KDE's "dodge windows" / "auto hide". A hidden component peeks back when the pointer reaches its edge (the Island's reveal pattern, `island-reveal-delay`). |
| **Reserve space** | on/off | whether windows avoid it (exclusive zone). Off by default for Auto-hide. |

Options that don't apply are **dimmed in place, not hidden**. For example, Align is dimmed when Width is Full, and Unified + Clear is shown but explained only by its preview. Nothing appears or disappears, so the card never jumps around.

### 3.2 Presets (what you drag in from the edit island)

| Preset | Defaults | Cays |
|---|---|---|
| **Bar** (today's Reef bar) | Bottom · Full · Floating · Separate · Theme | Apps, Home, Now Playing ‖ ‖ Clock, Status |
| **Menu Bar** (macOS-like) | Top · Full · Attached · Unified · Theme, thinner (`menubar-height`) | System Menu, Window ‖ ‖ Tray, Wi-Fi, Bluetooth, Sound, Battery, Date, Clock |
| **Dock** | Bottom · Fit · Center · Floating · Unified · Frosted · Hide over windows | Apps (large tiles: `dock-tile-large`) |
| **Panel** (KDE/Windows-like) | Bottom · Full · Attached · Unified · Solid | System Menu, Apps ‖ ‖ Tray, Status, Clock |
| **Empty** | Bottom · Fit · Center · Floating · Separate | none |

A preset is only a starting point. After it's dropped, it's an ordinary component with the same card. Cays already used elsewhere on that monitor are left out of a new preset, because a cay exists once per monitor (see 3.4).

### 3.3 Where components can go ("compatible places")

Each edge has **three slots** (start, center, end) plus **Full**:
- A Full component takes all three slots of its edge.
- Fit components can share an edge, one per slot (for example a Fit "Tray" island top-right and a Fit dock bottom-center).
- Left and right edges hold fewer cays. A preset that doesn't fit there (Menu Bar on a side) doesn't offer that drop target.

While you drag a component (new or existing), the free, compatible slots light up as outlined drop targets on the screen. Occupied or incompatible ones don't appear. A drop snaps into the slot with `spatial-default`.

### 3.4 Data model and migration

```jsonc
// config.json
"bar": {
  "layoutVersion": 3,
  "layouts": {                         // per monitor, like home.layouts
    "DP-1": [ { "id": "c1", "preset": "bar", "edge": "bottom", "width": "full",
                "align": "center", "attach": "floating", "style": "separate",
                "surface": "theme", "visibility": "always", "reserve": true,
                "cays": ["dock","navigator","spotlight","|","|","clock","status"] } ]
  },
  "defaultLayout": [ … ],              // used by monitors without their own
  "sameOnAllMonitors": true            // editing one monitor edits the default
}
```

- **Migration (`layoutVersion` 3):** the old `bar.cays`, `bar.unified` and each monitor's `barPosition` become one component per monitor, *Full · Floating · Separate/Unified · Theme*. It looks exactly the same as before, and this runs in one write in `Config._migrate()` like v2.
- `monitors.<name>.barPosition` and `bar.unified` are read once by the migration and then kept only so older builds still work. `Config.monitor().barPosition` keeps working (it reads the first Full component's edge) so the Island, OSD, toasts and search placement keep working without changes.
- **A cay exists once per monitor**, across all of its components (Spaces excepted). This keeps the rule Bar.qml already depends on (one Navigator, so search and power have one home) and means dragging a cay onto another component moves it there.
- A new singleton, `services/BarLayout.qml`, owns all of this: components per screen, validation, presets, slot compatibility, which component holds each cay, `add/remove/move/update`. `BarCays` keeps cay metadata and room reports, now per component.

### 3.5 How it's built

The key problem is that Hyprland **stacks** exclusive zones from layer surfaces on the same edge. Two components each reserving the top edge would push the second one under the first. So:

- **One layer surface per (monitor, edge) that has components**: `modules/bar/EdgeHost.qml`, full-screen like today's bar so cays and menus can grow without resizing the surface. It reserves the **largest** `reserve` among its components.
- Inside it, each component is a `modules/bar/Component.qml` item. Today's `Bar.qml` is split along the lines it already has:
  - `Component.qml`: the zones, the `layout` / `fit` / fold logic (unchanged, per component), `Along` springs, attach/style/surface drawing, and the unified backdrop with bulges and fillets (the existing `canon` frame code moves here as-is).
  - `EdgeHost.qml`: the window, mask, blur region, scrim, keyboard grab, the power actions and Pearl, and floating search. These are things the screen has once.
  - Today's built-in cays (Dock, Navigator, Workspaces, Spotlight, Status) become `CaySlot`s like the newer ones, so any component can host any cay.
- **Navigator-dependent features** (search, the power actions, Super-hold workspaces) follow whichever component holds Home. Without Home, the existing fallbacks still apply (floating search, power actions at the center).
- **Push (1.3)** applies per component: only a component on the edge the panel meets moves aside, and each one has its own room check.
- **Fit + Attached** components draw as a tab hanging off the edge with concave fillets on both sides, like the Notch. That reuses `EdgeFillet` and the notch math.
- **Visibility:** hide over windows reuses `Workspaces.windowCount()` the way the Island does. Auto-hide uses a thin reveal strip in the mask, `spatial-default` in and out, and gives back its reserve while hidden.

### 3.7 As built (differs from 3.4–3.5)
- **One window per component, not an EdgeHost.** Each component is its own full-screen `Bar.qml` window that ignores exclusive zones; a tiny invisible `EdgeReserve` surface per side holds the reservation (the thickest reserving component's). This avoids Hyprland stacking zones with much less restructuring, and the main bar's code path is unchanged.
- **Screen-wide parts** stay in `Bar.qml`, active only in the **primary** component (the one with Home, else the main one).
- **One shared layout** for now (`bar.components`); the main component's edge stays per monitor (`barPosition`). Per-monitor layouts ("Same on all monitors") move to Phase 4.
- **Not yet:** a thinner menu-bar height (cays are `cay-height` everywhere; needs a cay size token), wallpaper-aware text for Clear (3.6), and keeping two fit components on one edge apart (Phase 4's slots).

### 3.6 Clear surface and contrast

A Clear component draws text straight on the wallpaper, so 4.5:1 can't be assumed. **Plan:** sample the wallpaper's average luminance under the component (once per wallpaper change, from the `Scheme`/wallpaper pipeline that already exists). Pick `on-surface` from the light or dark scheme to suit, and give text and icons a soft `shadow-text` halo (new token) as a floor. If a window is under it (hide-over-windows off), it falls back to Solid while windows are there.

---

## Phase 4: Edit mode, redesigned for components

### 4.1 The Bar section becomes **Bars**

The edit-island row stays the same: Home widgets · Control center · **Bars** · Wallpaper · Settings · Done.

Opening **Bars**:
1. As today, the islands move to the edge with no bar (top by default, or the bottom if a component is on top). The Island goes wherever placement (Phase 5) says, and the desktop isn't dimmed.
2. **Every component on this monitor gets the widget treatment:** a dashed `primary` outline `edit-outline-gap` outside it, with a remove badge. Click one and its outline turns solid and its **card** opens above the island.
3. The Bars island holds **two tile rows in one strip**, separated by a divider:
   - **Add:** preset tiles (Bar, Menu Bar, Dock, Panel, Empty). Resting on one grows its card with a mini preview and **Add**. Drag it out, or Add, to place it. Compatible slots light up (3.3).
   - **Cays:** a tile per cay not on this monitor. Drag one onto any component (zones light up as targets). Enter on a tile adds it to the selected component.
   - At the end, the three **global** toggles as today's round toggles: Status menus on hover, Panels push the bar (with the 1.3 warning state), and Same on all monitors (shown with more than one monitor).

### 4.2 The component card

Above the island, the same card as a selected widget (`edit-panel-width`, `radius-xl`, `shadow-menu`):

```
[icon] Menu Bar                                   Remove   ✕
Edge       [ Bottom | Top | Left | Right ]
Width      [ Fit | Full ]        Align [ Start | Center | End ]
Attach     [ Floating | Attached ]   Style [ Separate | Unified ]
Surface    [ Theme | Solid | Frosted | Clear ]
Visibility [ Always | Over windows | Auto-hide ]   Reserve space (switch)
```

That's six rows, no nesting and no "More…". Every change applies live on the real component behind the card. The card uses `SegmentedButtons` and `Switch`, which exist already.

### 4.3 Editing cays directly on the bar

This replaces the abstract three-tray chip editor in edit mode:
- In the Bars section every cay on every component is draggable in place. Pick one up and it follows the pointer (as a widget does). The component's zones show as faint tinted bands, and the others make room live as it moves. Drop it in another zone, on another component, or back on the Cays tray to remove it.
- Click a cay to select it, so its remove badge shows. Delete removes it. Arrow keys move it, and Shift+arrows move it to the next zone or component.
- A cay that's folded away for lack of room shows in the tray with an `error` "Doesn't fit" mark. A cay that wouldn't fit on its target shows the target in `error` while you drag over it ("No room").
- **Keyboard:** Tab moves through components and then their cays. Enter selects, so every action has a key. The old chip editor (`CayOrder`) **stays in Settings**, where a list is the better keyboard and screen-reader experience.

### 4.4 Island card

Clicking the Island in the Bars section opens its card: **Style** [Island | Notch], **Position** [Left | Center | Right], **Move out of the way** (switch, on). "Island as a notch" leaves the toggle row, so the toggles are all bar-wide now.

### 4.6 As built
- The editing layer is drawn in edit mode's own overlay (`BarEditor.qml`) over the bars, from geometry each bar reports while edited; the bars themselves never take the drag. Drops write `BarLayout` once and the real bars spring into place.
- Tiles show their name in the island's name instead of growing (they sit in a wrapping tray).
- **Moved to Phase 5:** the Island's card (4.4), since its Position and "Move out of the way" settings come with the placement work. **Still to do:** per-monitor layouts ("Same on all monitors"), from 3.7.

### 4.5 Settings app parity

Settings → Bar & Island gets a **Bars** group: one row per component (preset icon, name, edge), each expanding into the **same card component** used in edit mode (`settings/ComponentCard.qml`, shared), plus Add bar (a preset menu). The cay editor (CayOrder) is per component. The Island group gets Position and Move out of the way. Per monitor, Settings → Displays shows "Same as other monitors" or "Own layout".

---

## Phase 5: The Island moves out of the way ✓

### 5.1 Settings
- `island.position`: `left | center | right` (default **center**). `monitors.<name>.islandPosition` overrides it per monitor.
- `island.avoid`: bool (default on), "Move out of the way".

### 5.2 Places
- **Center**, as today.
- **Left / Right**: the Island's edge sits `island-corner-gap` from the screen side. That's a new token, `radius-xl + space-4` (28 + 16 = 44px), so it clears the rounded screen corner with the same breathing room the edit islands use.
- **Below** (last resort): at the default position's x, `space-2` under the bottom of whatever obstructs it there.

### 5.3 What counts as "covering something"
A new `services/ScreenOccupancy.qml` singleton collects rects in screen coordinates, per monitor:
- every **top-edge component**'s resting rect (its backdrop if unified, else each cay), reported by `Component.qml`
- **home widgets** whose rect reaches into the top band (`Desktop.qml` reports them)
- the **control center** while open (its side), and **edit mode's islands** while they're at the top. This replaces today's special case `PanelState.editAtTop` → "aside", which becomes ordinary avoidance.
- **pinned Dive cards** on top

The Island's footprint is tested at each place using its **peek** size (`island-peek-width` × `island-peek-height`, plus the secondary circle), not just the resting pill. That way hovering it never covers something either.

### 5.4 Choosing a place
1. Try the default position. If it's free, use it.
2. Otherwise try the other two, nearest first (from Center, the side with more free width; from a corner, Center, then the far corner).
3. If all three are covered, go **below** the default position.
4. **Stability:** placement is recomputed only at rest (no cay menu, search or power actions open, no edit drag), debounced by `island-place-delay` (new token, 300ms). It moves on `spatial-slow` like today's aside, and it doesn't move while the Island is expanded or showing a notification. It moves afterwards, so it never jumps under the pointer.

### 5.5 Notch
- A notch **in a top bar** lives in the bar's line. Its position picks the zone it splits: Center splits the center zone (today), and Left/Right reserves a gap at the start/end of that bar's zone (the `centerGap` logic, generalized to `notchGap{start,center,end}`).
- A notch is never placed "below" (a notch hangs from the edge). If all three places are covered, it falls back to Island style until there's room, and the card shows "No room for the notch" in `error`.

### 5.6 Rendering
The Island surface stays narrow at rest. It's anchored left or right with a margin for corner places, which keeps redraws small as today. During a move it spans the screen, like the current aside animation. `IslandState.bodyRect` and `_bodyRect` learn the offset, so the Pearl, voice mode and the peek still fly from the right place.

### 5.7 As built
- Per monitor: Settings → Displays → Island position (`monitors.<name>.islandPosition`).
- `services/ScreenOccupancy.qml` holds the rects; home widgets (Desktop, once settled), the open control center and edit mode's island row report them. Top bars keep reporting their cays' spans to `IslandState.topSpans`. **Not reported yet:** pinned Dive cards.
- Edit mode's islands no longer shift right for the Island: they stay centered and the Island moves aside like for anything else.
- A notch in a top bar never avoids: it keeps its position and the bar makes room (center split, or `IslandState.notchSides` for Left/Right). The island card (4.4) is in the Bars section, opened from the Island's banner; "Island as a notch" left the toggle row.
- `reef status` → `island` shows each monitor's place, the notch sides, the top spans and the occupancy rects.

---

## Phase 6: Right-click menus everywhere (Pixel-style) ✓

Reef already has **ten** menu-like popups, each drawn its own way. This phase turns them into **one** menu system in the Pixel style, then gives everything else on the desktop a right-click menu through that same system. Nothing that works today is lost or changes what it does. Only the look and the code underneath are unified.

**What exists today, and what happens to each:**

| # | Menu today | Where | Opens on | Becomes |
|---|---|---|---|---|
| 1 | `HomeMenu` | desktop, home widgets | right-click, Menu key, IPC | `ContextMenu` (same items, regrouped) |
| 2 | `AppMenu` | Apps cay tiles, app rows in search | right-click, Menu key | `ContextMenu` with a header |
| 3 | Tray menu (`FlotsamCay`) | Tray items (the app's DBus menu), the "+N" chip | right-click / click | `ContextMenu` with submenus (DBus rows mapped to the model) |
| 4 | Tile quick menus (`QuickTiles.openMenu`) | control-center tiles, Toggles cay | right-click | **kept as quick menus** (Wi-Fi/Bluetooth/Sound panels with lists and switches). Right-click gets a `ContextMenu` whose first group is the tile's quick actions plus "More…" opening the quick menu, so right-click always means the same kind of menu |
| 5 | `FormatMenu` | Notes editor | right-click | `ContextMenu` with two rich row types (below): an icon-button row (Bold, Italic, Strike, Code, Link) and a segmented row (Text/H1/H2/H3), then the list styles, then Cut/Copy/Paste/Select all |
| 6 | Note header menu (`NoteEditor`) | Notes, the ⋮ button | click | `ContextMenu` anchored to the button |
| 7 | Coral conversation menu (`CoralApp.toggleMenu`) | Coral app header | click | `ContextMenu` anchored to the button |
| 8 | `ChoiceMenu` | Calendar's event dialog (Repeat, Reminder) | click | `ContextMenu` in **choice mode**: anchored under its button, with the chosen value checked |
| 9 | `DeviceMenu` | Dive's Audio card | click | `ContextMenu` in choice mode |
| 10 | Status quick menus (calendar, Wi-Fi, Bluetooth, audio) | grown out of a cay / in the control center | hover/click | **not a context menu, so unchanged** (they're panels with live content). They share the card style tokens so they look like part of the same family. |

So the model gains two row types beyond plain rows: `buttons` (a row of icon toggles) and `segmented` (a `SegmentedButtons` row). It also gains a **choice mode**: anchored to a button, one row checked, picking closes it. Menus inside apps (5–9) render inside the app's own window (`AppWindow`) with the same component, so they don't need the layer host. Desktop menus (1–4 and the new ones) use the host.

### 6.1 The look (Pixel / Material 3 Expressive menu)

From the reference: a dark rounded card, roomy rows, an outlined icon then the label, and no dividers.

- **Card:** `surface-container-high` (it follows the scheme, so it's light in the light theme), `context-menu-radius` (new token, 20px), `shadow-menu`, frosted when Look → Transparency is Frosted. Its width fits the longest row, from `context-menu-min-width` up to `context-menu-max-width`.
- **Rows:** `context-menu-row` tall (new, 48px), `space-4` side padding. A `context-menu-icon` (20px) outlined Material Symbol is in `on-surface-variant`, then the label in `body-lg` / `on-surface`, `space-3` apart.
  - Hover and keyboard focus draw a state layer as an inset pill (`radius-md`, `space-1` from the card's sides) rather than a full-width bar.
  - A destructive row (Remove, Close, Forget) uses `error` for its icon and label.
  - A row with a state shows it at the end: a check for a toggle, a chevron for a submenu.
- **Groups instead of dividers:** related rows form a group, and groups are **separate cards `space-1` apart**, stacked as one menu. This is the M3 Expressive grouped menu and matches the global rule "sections sit on cards, not dividers". The reference image is a single group.
- **Optional header:** for a thing with an identity (an app, a widget, a device), a first row with its icon and name in `title-sm` that isn't clickable. That's today's app-menu header.
- **Motion:** it opens from the pointer with `spatial-fast` scale (from 90%, origin at the pointer corner) and `effects-fast` fade. The rows don't stagger. Submenus slide in sideways (`spatial-default`) inside the same card, with a Back row first, as the Tray menu does today. Reduce motion makes it a fade only.
- **No how-to text** in any menu (the global rule).

### 6.2 One component, one host

- **`components/ContextMenu.qml`:** draws a model. `[{ group: [ { icon, text, run, danger?, checked?, submenu?, enabled? } ] }]`, plus an optional `header: { icon, title }`. The keyboard works as in the menus today: Up/Down move, Enter/Space pick, Right/Left go into and out of a submenu, Home/End, Escape closes, and type-ahead jumps to a row by its first letter.
- **`services/ContextMenus.qml` (singleton):** `ContextMenus.show(screen, x, y, model, returnFocusTo)`, `hide()`. There is one menu at a time on the whole desktop.
- **`modules/ContextMenuHost.qml`:** one Overlay-layer surface per monitor (in `ScreenScope`), so a menu is never covered by a window or panel. It fills the screen only while a menu is open, with a click catcher that closes it, and is otherwise unmapped. The menu flips to stay on screen. It opens at the pointer for a mouse, or beside the focused item for the **Menu key / Shift+F10**.
- **Ported onto it:** all of menus 1–9 in the table above. `HomeMenu.qml`, `AppMenu.qml`, `FormatMenu.qml`, `ChoiceMenu.qml`, `DeviceMenu.qml` and the Tray and Coral/Notes popups become thin model builders (or go away), and every menu then looks and behaves the same: keyboard, motion, frosting, flipping at the screen edge.
- **Wayland note:** a click outside closes the menu through the catcher on its own surface. Opening a menu on another surface's right-click goes through `ContextMenus`, so the owner doesn't have to hold a focus grab.

### 6.3 What gets a menu

Each item comes from the owner's existing actions; nothing new is invented behind the menu. **Bold** marks menus that are new.

| Right-click on | Menu |
|---|---|
| Bare desktop | Edit home, Change wallpaper, Wallpaper & style · Widget settings, Display settings · Open terminal (today's items, regrouped) |
| A home widget | header; Size ▸ (Small/Medium/Large); Customize · Remove |
| An app tile (Apps cay, search) | header; Open / New window, the app's actions · Pin/Unpin · Close window(s) |
| **Any cay** | its own actions first (below) · Edit bar · Remove from bar · Bar settings |
| **A bar/dock component's empty part** | Add cays… (opens edit mode → Bars with this component selected), Customize this bar · Add a bar ▸ (presets) · Remove this bar |
| **Clock / Date cay** | Open Calendar, Open Clock · Copy date and time · 24-hour clock (check) |
| **Status cay items** | Wi-Fi: Wi-Fi on (check), Network settings · Bluetooth: Bluetooth on, Bluetooth settings · Sound: Mute (check), Output ▸ (devices), Sound settings · Battery: Power mode ▸, Power settings · Bell: Do not disturb (check), Clear all |
| **Home cay** | Search, Overview, Home screen · Power actions |
| **Workspaces cay / a numeral** | Go to, Move focused window here · Show empty workspaces (check) |
| **Now Playing** | Play/Pause, Next, Previous · Open player · Default view ▸ (Weather/System/None) |
| **Window cay** | Pin, Float, Fullscreen (checks) · Move to workspace ▸ · Close |
| **System Monitor** | Open system monitor · Show ▸ (CPU/Memory/GPU/Temperature, checks) |
| **Toggles** (each) | its tile's quick menu (as today) · Remove from Toggles |
| Tray item | the app's own DBus menu (as today, new look) |
| **The Island** | Open ▸ (Now/Shelf/Clipboard/Tools/Coral) · Style ▸ (Island/Notch), Position ▸ (Left/Center/Right) · Island settings |
| **An Island activity** (collapsed, the circle, a row) | its controls (Stop, Pause…) · Put on the Island / Swap · Don't show this activity (turns its `island.activities.*` off) |
| **A notification** (Island, control center) | Open · Copy text · Mute this app (until tomorrow / always) · Notification settings · Dismiss |
| **Shelf item** | Open, Open folder · Copy · Remove |
| **Clipboard item** | Copy · Pin/Unpin · Delete |
| **Control-center tile** | its quick menu (as today) · Edit tiles · Remove |
| **Quick-menu rows** | Wi-Fi network: Connect/Disconnect, Forget, Copy password (asks polkit) · Bluetooth device: Connect/Disconnect, Forget, Rename · Audio device: Set as default, Sound settings |
| **Search result** (non-app) | Open · Open folder / Copy path (files) · Copy result (calculator) · Hide from search |
| **Overview window** | Go to, Move to workspace ▸, Pin, Float · Close |

**Left out on purpose:** the lock screen and login screen (security: nothing should open there), the OSD and toasts (they're transient), and edit mode's own islands (they're already the editor; right-click there does nothing).

### 6.4 Settings
- Settings → Look → **Menus**: "Icons in menus" (on) and "Compact menus" (`context-menu-row-compact`, 40px rows). `Config.options.menus.{icons, compact}`.
- Every menu is turned on by its owner's existing settings. There's no switch to disable right-click globally (the desktop's menu already exists, and taking it away would strand Edit home).

### 6.5 Order
1. Build `ContextMenu` + `ContextMenus` + `ContextMenuHost`, and port `HomeMenu` onto them, checking it looks and behaves the same except for the new style.
2. Port the rest of the existing menus: `AppMenu`, the Tray, then the in-app ones (`FormatMenu`, the Notes and Coral header menus, `ChoiceMenu`, `DeviceMenu`) and the tile right-click.
3. Add the new menus in the order of the table in 6.3, cays first. Each cay gets a `menuModel()` function, so Phase 4's component card and this phase share the same actions.

---

### 6.6 As built
- `HomeMenu.qml`, `AppMenu.qml` and `FormatMenu.qml` are gone (their models live in `Desktop.qml`, `Menus.qml` and `NoteEditor.qml`); `ChoiceMenu` and `DeviceMenu` are thin adapters over `ContextMenuPopup`. The Tray keeps its DBus stack and feeds a live model (`ContextMenus.update`), so its submenus replace the menu with Back instead of the in-card slide.
- The Notes format menu's marks are a button row and its line style a segmented row that closes; the blocks show a check instead of `secondary-container`.
- A unified bar's backdrop now takes input (right-clicks), so a left click on its empty part no longer passes through.
- New: notification muting (`notifications.muted`) for "Mute this app". `reef menu <name>` opens a menu at the screen's center.
- **Not built yet** from 6.3: the Workspaces numerals, Now Playing, each Toggles (Lagoon) tile, Island activities, quick-menu rows (networks, devices), non-app search results and overview windows. A Status cay item gets the Status cay's generic menu, not its item's own.

---

## Phase 7: Docs, tokens and mockups (alongside each phase) ✓

- **tokens.json** (then regenerate): `island-corner-gap`, `island-place-delay`, `menubar-height`, `dock-tile-large`, `shadow-text`, an `edit-slot-target` outline style, and the context menu's `context-menu-radius`, `context-menu-row`, `context-menu-row-compact`, `context-menu-icon`, `context-menu-min-width` and `context-menu-max-width`. Nothing is inlined.
- **Mockups:** before Phase 4, add `design/mockups/html/desktop-EditBars.html` (the Bars section, a component card, slot targets) `desktop-MenuBar.html` (Menu Bar + Dock + Island at the right corner) and `parts-ContextMenu.html` (a single-group menu, a grouped one with a header, a submenu, the compact density, light and dark), and render their PNGs. CLAUDE.md says the mockup is the reference, and these screens don't have one yet.
- **SURFACES.md:** a new **Context menus** section (6.1–6.3), with Home → Menu and the app menu pointing to it. Bar becomes "Bars and components" (model, presets, options, slots); the new cays; the Island's position and placement; the Edit mode → Bars section; the push rule (1.3); Global rules gets "Island avoids the bar".
- **README / DESIGN.md vocabulary:** add *component* (and the preset names); cays keep their word, with the new names.
- **ARCHITECTURE.md:** `BarLayout`, `ScreenOccupancy`, `EdgeHost`/`Component`, `CayMenuHost`, and the Region-geometry note.
- **ROADMAP.md:** M19 with one checkbox per phase. **CHANGELOG.md**, and docs/site `bar.md` / `home.md`.
- **Every feature has a setting:** all component options, `island.position`, `island.avoid`, `bar.sameOnAllMonitors`, and each new cay's own options (battery %, date format).

---

### 7.1 As built
- Mockups: `html/desktop-EditBars.html`, `html/desktop-MenuBar.html` and `html/parts-ContextMenu.html` (sharing `html/customize.css`), rendered to `screens/EditBars.png`, `screens/MenuBar.png` and `parts/ContextMenu.png` (headless Firefox).
- Tokens added along the way: `island-corner-gap`, `island-place-delay`, `dock-tile-large`, `dock-icon-large`, `dock-magnify(-reach)`, `bar-dock-*`, `bar-scale-*`, `edit-*`, and the `context-menu-*` set. **Not needed:** `menubar-height` (the Menu Bar is a bar at Compact or Regular height), `shadow-text` and an `edit-slot-target` style (the Clear surface uses the scheme's contrast, and slots use `primary` outlines).
- Docs: DESIGN's vocabulary (bars/components, presets, context menu, the plain cay names), the README's feature table, ROADMAP's M19, SURFACES (Context menus, the Island's placement, Bars), ARCHITECTURE, the CHANGELOG and the user guide.

## Order of work and risk

| Phase | Size | Risk | Runnable after? |
|---|---|---|---|
| 1. Bug fixes | S | low | ✅ shipped (1.1.0) |
| 2. New cays + `MenuCay` | M | low–med (ClockCay refactor) | ✅ built on `customize-ii` |
| 3. Components: model + migration + split `Bar.qml` | **L** | **high** (Bar.qml is 1,261 lines of geometry) | ✅ built on `customize-ii` (see 3.7) |
| 4. Edit mode Bars + Settings parity | L | medium | ✅ built on `customize-ii` (see 4.6) |
| 5. Island placement | M | medium (notch/top-bar interplay) | ✅ built on `customize-ii` (see 5.7) |
| 6. Right-click menus | M–L | low–medium (porting three menus; many small owners) | ✅ built on `customize-ii` (see 6.6) |
| 7. Docs/mockups | M | none | ✅ (see 7.1) |

For Phase 3 the split comes first with **no behavior change**: one component, same look, checked against the Bar/BarLeft mockups on all four edges and with unified on and off. New options are added after that.

## Questions before I start (each has a default I'll use if you don't mind)

1. **"Status menu" cay.** I read it as a macOS-style **System Menu** (logo → About, Settings, Lock, Sleep, Restart, Log out, Power off). If you meant the Status group's quick menus as one cay, say so. *Default: System Menu.*
2. **Layouts per monitor.** Each monitor can have its own components, with "Same on all monitors" on by default. *Default: yes.*
3. **Clear surface.** Wallpaper-aware text plus a soft text halo, as in 3.6. *Default: yes.*
4. **UI name.** The section is called "Bars" and presets are "Bar / Menu Bar / Dock / Panel"; "component" is only internal and in the docs. *Default: yes.*
