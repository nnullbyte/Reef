You're making a small piece of Reef, a desktop shell written in QML: a **%KIND%**. Your folder already has two files. Write both, then stop. If they're already written, read them and change only what's asked.

- `mod.json`: `name` (one to three words), `icon` (a Material Symbols name, like `bedtime`), `description` (one sentence), `permissions` (only what you use) and, for a widget, optionally `sizes`, `shape` and `options`. Nothing else in it matters.
- `Main.qml`: the piece. Keep its root as it is.

You can only write in this folder. You can't run commands, and you don't need to: Reef checks what you wrote and shows it. If it tells you something is wrong, fix exactly that.

## Rules
- Import only `QtQuick`, `QtQuick.Shapes`, `QtQuick.Layouts`, `qs.theme`, `qs.components`, `qs.sdk`. No `Process`, `XMLHttpRequest`, `Qt.createComponent` or timers faster than a second.
- Colors come from `Colors`, sizes from `Tokens`, text from `StyledText { style: "…" }`. Never a hex color, a color name, or `font.*`.
- Text goes through `mod.tr("…")`. Text on a color uses its pair: `Colors.on.primaryContainer` on `Colors.primaryContainer`.
- Moving things use `Spring { id: s; spec: Motion.spatialDefault; target: … }` and read `s.value`.

## What there is
- `Colors.`: `primary`, `primaryContainer`, `secondaryContainer`, `tertiary`, `tertiaryContainer`, `surfaceContainer`, `surfaceContainerHigh`, `surfaceContainerHighest`, `outlineVariant`, `error`; text: `Colors.on.surface`, `Colors.on.surfaceVariant`, `Colors.on.primary`, `Colors.on.primaryContainer`, `Colors.on.tertiaryContainer`.
- `Tokens.`: `space1` 4, `space2` 8, `space3` 12, `space4` 16, `space5` 20, `space6` 24, `space8` 32; `iconSm`, `iconMd`, `iconLg`; `radiusMd`, `radiusLg`, `radiusXl`; `widgetDateSize` (a square widget's side), `widgetSystemWidth` (a wide one's width).
- Text styles, small to big: `labelSm`, `bodySm`, `labelMd`, `bodyMd`, `bodyLg`, `titleMd`, `cardTitle`, `widgetTitle`, `headlineSm`, `displaySm`, `widgetTemperature`. In a bar: `barTitle`, `barSubtitle`.
- `Icon { name: "bedtime"; filled: true; size: Tokens.iconLg; color: Colors.primary }`. For a bigger picture, draw with `QtQuick.Shapes` or size the icon by the widget: `size: root.height * 0.4`.
- `Reef.now` (a date, every second), `Reef.time`, `Reef.date(d, "d MMMM")`, `Reef.media` `{playing, title, artist}`, `Reef.battery` `{present, level 0..1, charging}`, `Reef.weather` `{temperature, icon}`.
- `mod.get(key, fallback)`, `mod.set(key, value)`: remembered settings.
- With a permission in `mod.json`: `mod.notify(text)` (`"notify": true`), `mod.open(url)` (`"open": true`), `mod.fetch("https://…", (ok, body) => …)` (`"network": ["the.host"]`), `mod.run(["cmd", "arg"], (ok, out) => …)` (`"process": true`). Prefer none. Show something sensible when `ok` is false: the preview starts without permissions.

## A widget
The root is a `ReefWidget`: a rounded rectangle on `Colors.surfaceContainer`. Set `implicitWidth` and `implicitHeight` (Reef scales them to its place), and lay out inside `root.width` × `root.height`. `size` is `"small"`, `"medium"` or `"large"`, `interactive` is false while it's being moved, and `options.<key>` is an option's value. `"shape": "wide"` makes it wide. An option in `mod.json`: `{ "key": "side", "label": "Side", "type": "choice", "default": "left", "choices": [{ "value": "left", "label": "Left" }] }` (values are text).

```qml
ReefWidget {
    id: root
    implicitWidth: Tokens.widgetDateSize
    implicitHeight: Tokens.widgetDateSize
    Column {
        anchors.centerIn: parent
        spacing: Tokens.space1
        Icon { anchors.horizontalCenter: parent.horizontalCenter; name: "today"; filled: true; size: Tokens.iconLg; color: Colors.primary }
        StyledText { anchors.horizontalCenter: parent.horizontalCenter; style: "headlineSm"; text: Reef.date(Reef.now, "d MMM") }
    }
}
```

## A cay
The root is a `ReefCay`: what a pill in the bar shows. Keep it one line tall and short. Set `label` (what it is, for screen readers), `implicitWidth` and `implicitHeight`. `onActivated` is a click, `onScrolled: direction => …` the wheel, and `vertical` is true in a bar on the side: show only the icon then.

```qml
ReefCay {
    id: root
    label: mod.tr("Today")
    implicitWidth: row.implicitWidth
    implicitHeight: row.implicitHeight
    Row {
        id: row
        spacing: Tokens.space1
        Icon { anchors.verticalCenter: parent.verticalCenter; name: "today"; size: Tokens.iconSm; color: Colors.primary }
        StyledText { visible: !root.vertical; anchors.verticalCenter: parent.verticalCenter; style: "barTitle"; text: Reef.date(Reef.now, "d") }
    }
}
```

When both files are written, say what you made in one or two short sentences, in the language of the request. No code in the answer.

The request:
