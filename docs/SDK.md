# The Reef SDK (sdk 1)

A **mod** adds pieces to Reef: home widgets, cays, control-center tiles, and later lock-screen faces and apps. It's a folder with a `mod.json` and QML files written against the SDK in `reef/sdk/` (`import qs.sdk`).

Reef finds mods in `~/.local/share/reef/mods/`. Turn one on in **Settings → Mods** or with `reef mods enable <id>`. A mod the Store hasn't signed also needs **Allow unsigned mods**, which is off by default. `services/Mods` loads the ones that are on. A mod that can't be loaded is turned off, with a toast, and Settings → Mods shows the file and line. **Safe mode** (`reef mods safe`, or `reef --safe` to restart in it) keeps every mod off without forgetting which were on or where their pieces were.

## An honest constraint

QML can't be sandboxed: any QML file can make its own `Process`. So the SDK is a **contract**, not a wall. A mod reaches the system only through its `ModContext`, whose calls check the permissions `mod.json` declares. The store's checks (`reef/scripts/mod-check.py`: a static scan for `Process`, `XMLHttpRequest`, `Qt.openUrlExternally`, imports outside the SDK, obfuscation and binaries) refuse mods that go around it. Install a mod from outside the store only if you trust whoever wrote it.

## A mod's folder

```
~/.local/share/reef/mods/<id>/
  mod.json          what it is, what it adds, what it may do
  *.qml             its pieces
  i18n/<lang>.json  its strings in other languages (English is the key), optional
  config.json       its settings (written by ModContext.set; never shipped)
```

Uninstalling removes the folder, and nothing else in Reef changes.

### mod.json

```json
{
  "id": "dev.example.tea-timer",
  "name": "Tea timer",
  "version": "1.0.0",
  "author": "[Your name]",
  "sdk": 1,
  "icon": "emoji_food_beverage",
  "description": "A widget and a cay that count down a cup of tea.",
  "provides": {
    "widgets": [{ "id": "timer", "name": "Tea timer", "file": "TeaWidget.qml",
                  "sizes": ["small", "medium"], "options": [ … ] }],
    "cays": [{ "id": "timer", "name": "Tea timer", "file": "TeaCay.qml" }],
    "tiles": [],
    "lockFaces": [],
    "apps": []
  },
  "permissions": { "notify": true }
}
```

- `id` is reverse-DNS, and also the folder's name.
- `sdk` is the SDK version the mod was written for. Reef loads a mod only when it supports that version.
- A widget's `options` use edit mode's option format, as `services/Home.qml` writes them (`key`, `label`, `type: choice | switch | slider | file`, `default`, `choices`). A choice's values are strings. `"shape": "wide"` gives a widget the wide footprint instead of the square one.
- Any piece may have its own `icon`; otherwise it uses the mod's.

## What a mod may import

| Import | What for |
| --- | --- |
| `QtQuick`, `QtQuick.Shapes`, `QtQuick.Layouts` | drawing |
| `qs.theme` | `Colors`, `Tokens`, `Type`, `Motion`, `Shapes`: use these, never fixed colors or sizes, so the mod follows the scheme, Squared, the text size and Reduce motion |
| `qs.components` | Reef's own pieces: `StyledText`, `Icon`, `Spring`, `ColorSpring`, `PillButton`… |
| `qs.sdk` | `Reef`, `ModContext` and the base components below |

`qs.services`, `Quickshell.Io`, `Quickshell.Hyprland` and the like aren't part of the SDK: the store refuses a mod that imports them.

## Reef (read-only)

| Property | |
| --- | --- |
| `Reef.sdk` | `1` |
| `Reef.now`, `Reef.time`, `Reef.date(d, format)` | the time, as the bar shows it: it moves once a minute, so count seconds with a `Timer` |
| `Reef.language` | the shell's language code |
| `Reef.media` | `{ playing, title, artist }` |
| `Reef.battery` | `{ present, level (0..1), charging }` |
| `Reef.weather` | `{ temperature ("21°"), icon }` |
| `Reef.reduceMotion` | `true` when animations should be skipped |

## ModContext: the mod's door to the system

The shell makes one per enabled mod and sets `mod` on every piece the mod adds before showing it.

| Call | Needs | |
| --- | --- | --- |
| `mod.get(key, fallback)`, `mod.set(key, value)` | nothing | the mod's settings, in `config.json` in its folder |
| `mod.tr("Hello %1", name)` | nothing | its strings, from `i18n/<lang>.json` |
| `mod.notify(text)` | `"notify": true` | a toast with the mod's name |
| `mod.open(url)` | `"open": true` | opens a link or file in its app |
| `mod.fetch(url, (ok, body) => …)` | `"network": ["api.example.com"]` | an https GET to one of those hosts (or their subdomains) |
| `mod.run(["cmd", "arg"], (ok, out) => …)` | `"process": true` | runs a command; the store reviews every mod that asks for this by hand |
| `mod.allowed(name)` | | whether a permission was declared |

A call the mod didn't declare returns `false`, passes `ok = false` to its callback and logs a warning. Installing shows the permissions first, and an update that adds one asks again (Phase 4).

## The extension points

### ReefWidget: a home widget

A `Rectangle` (by default radius-2xl on surface-container) that the desktop places, sizes and gives edit mode's chrome.
- **The shell gives it:** `mod`, `options` (its options' values), `size` (`small | medium | large`) and `interactive` (false while it's being moved, and in previews).
- **It sets:** `implicitWidth` and `implicitHeight` (its size at medium; the desktop scales it into its footprint), and its own `radius` and `color`. `outlineRadius` follows `radius`.

### ReefCay: a cay in the bar

An `Item` whose face the bar puts in its pill.
- **The shell gives it:** `mod`, `vertical` (on a side edge) and `edge`.
- **It sets:** `label` (for screen readers and the tooltip) and its implicit size: at most bar-cay-height tall, or that wide on a side edge.
- **It sends:** `activated` (a click, Enter or Space) and `scrolled(direction)`.

### ReefTile: a control-center tile

A plain object: the control center draws it like its own tiles.
- **It sets:** `icon`, `title`, `subtitle`, `on` and `available`.
- **It sends:** `toggled` (a press) and `held` (More… in its right-click menu, or the Menu key), only for a tile whose `mod.json` entry has `"held": true`.

### Later

- **Lock-screen faces** (`ReefLockFace`).
- **Apps** on `AppWindow` (`ReefApp`).
- **Bars and Island tabs.**

Each is added as an SDK version: sdk 1 stays as it is, so mods written for it keep working.

## Rules a mod is held to

These are the same rules as the shell's own CLAUDE.md:
- No fixed colors, sizes or fonts: everything comes from `qs.theme`.
- Motion goes through `Spring` and `ColorSpring` with `Motion`'s specs, so Reduce motion and the speed setting apply.
- Text keeps 4.5:1 contrast, controls can be reached with the keyboard, and icon-only buttons are labelled (`Accessible.name`).
- Menus contain no how-to text.

## Try the template

```bash
mkdir -p ~/.local/share/reef/mods
```

```bash
cp -r docs/sdk/template-mod ~/.local/share/reef/mods/dev.example.tea-timer
```

```bash
reef mods enable dev.example.tea-timer
```

Turn on Settings → Mods → Allow unsigned mods first. The widget is then in edit mode's Home widgets, and the cay in its bar editor. After you change a mod's files, `reef restart` loads them again.

## Have Coral write it

Edit mode → **Make your own**: describe a widget or a cay, and Coral writes it with this SDK while you watch it run. Saved, it's a mod in the same folder. If you edit its files yourself, it needs Allow unsigned mods, like any other.

## Send it to the Store

The Store also needs a `description` and a `license` in `mod.json`, and a `preview.jpg` (960 × 600, under 400 KB) in the folder. File names are letters, digits, `-`, `_` and `.`.

```bash
reef mod check <folder>
```

```bash
reef mod publish <folder>
```

`check` runs the Store's rules. `publish` shows what it will send, asks, and opens a pull request on [ReefStore](https://github.com/nnullbyte/ReefStore) with `gh`; hidden files and the mod's `config.json` stay here. `reef mod pack <folder>` only makes the zip. The repo's owner reads every mod before it's listed. Raise `version` for an update; one that asks for a new permission is shown to people again before it's installed.
