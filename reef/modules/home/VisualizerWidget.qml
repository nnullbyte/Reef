import QtQuick
import qs.theme
import qs.services
import qs.components

// Visualizer home widget: cava's bands as see-through bars, a mirror or a wave straight on the
// wallpaper (no card). Sized by a strip footprint (Home.spans), or freely in home-grid steps
// with its corner handle in edit mode (Home.freeKinds); it fills the size it's given, unscaled.
// Its options: style, color, how see-through it is, and a rotation (any angle, in steps of
// rotation's slider): turned more than 45° the drawing swaps its length and height, so a tall
// widget gets upright bars along its length. Drag it against the bar to sit it under the bar,
// or turn on the strip that runs along the whole bar (Settings → Widgets → Visualizer).
Item {
    id: root

    property var options: ({})
    property string size: "medium"
    property bool interactive: true
    readonly property real outlineRadius: Tokens.radiusXl

    // The size it's first drawn at before the desktop sizes it.
    implicitWidth: Home.footprint("visualizer", size).width
    implicitHeight: Home.footprint("visualizer", size).height

    readonly property real angle: Number(options.angle ?? 0)
    readonly property bool turned: Math.abs(Math.sin(angle * Math.PI / 180)) > Math.abs(Math.cos(angle * Math.PI / 180))
    Spring {
        id: spin
        spec: Motion.spatialDefault
        target: root.angle
    }

    function colorOf(name) {
        return name === "secondary" ? Colors.secondary : name === "tertiary" ? Colors.tertiary : name === "surface" ? Colors.on.surface : Colors.primary;
    }

    VisualizerBars {
        anchors.centerIn: parent
        width: root.turned ? root.height : root.width
        height: root.turned ? root.width : root.height
        rotation: spin.value
        style: root.options.style ?? "bars"
        color: root.colorOf(root.options.color ?? "primary")
        fromArtwork: root.options.color === "artwork"
        opacity: root.options.opacity === "soft" ? Tokens.widgetTrackOpacity * 2 : Tokens.widgetSecondaryOpacity
    }
}
