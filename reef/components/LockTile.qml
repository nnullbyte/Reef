import QtQuick
import qs.theme

// The base of a lock widget (SURFACES.md → Lock screen → Windowed): a radius-xl tile on the
// side window, `size` cells big (small, wide, tall, large), space-4 inside. `live` is false
// while its window is closed, so it reads nothing then.
Rectangle {
    id: root

    property string size: "small"
    property var options: ({})
    property bool live: true
    readonly property bool wide: size === "wide" || size === "large"
    readonly property bool tall: size === "tall" || size === "large"
    readonly property real pad: Tokens.space4
    // The space inside.
    readonly property real innerW: width - pad * 2
    readonly property real innerH: height - pad * 2

    radius: Tokens.radiusXl
    color: Colors.surfaceContainerHigh
}
