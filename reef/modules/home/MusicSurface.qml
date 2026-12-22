import QtQuick
import qs.theme
import qs.services
import qs.components

// The card the music and lyrics widgets sit on. Unlike the other widgets these lay out
// per size instead of scaling (Home.layoutKinds): Small is a widget-music-small square,
// Medium a widget-music-large × widget-music-small rectangle, Large a widget-music-large
// square; the card springs between them.
// Its Background option: "artwork" tints it a dark tone of the album art's color
// (Media.artTint, on-art-tint text), "theme" puts it on surface-container-high.
//
//   MusicSurface { … uses ink, softInk, accent, accentInk, track … }
Rectangle {
    id: root

    property bool interactive: true
    property var options: ({})
    property string size: "medium"
    readonly property real outlineRadius: radius
    readonly property real padding: Tokens.space4

    readonly property bool wantsTint: (options.background ?? "artwork") === "artwork"
    readonly property bool tinted: wantsTint && Media.artTint !== ""
    readonly property color ink: tinted ? Colors.on.artTint : Colors.on.surface
    readonly property color softInk: tinted ? Qt.alpha(Colors.on.artTint, Tokens.widgetSecondaryOpacity) : Colors.on.surfaceVariant
    readonly property color accent: tinted ? Colors.on.artTint : Colors.primary
    readonly property color accentInk: tinted ? fill.value : Colors.on.primary
    readonly property color track: Qt.alpha(ink, Tokens.widgetTrackOpacity)

    Spring {
        id: w
        spec: Motion.spatialDefault
        target: root.size === "small" ? Tokens.widgetMusicSmall : Tokens.widgetMusicLarge
    }
    Spring {
        id: h
        spec: Motion.spatialDefault
        target: root.size === "large" ? Tokens.widgetMusicLarge : Tokens.widgetMusicSmall
    }
    implicitWidth: w.value
    implicitHeight: h.value
    radius: Tokens.radius2xl
    clip: true
    color: fill.value

    ColorSpring {
        id: fill
        target: root.tinted ? Media.artTint : Colors.surfaceContainerHigh
    }

    // Media reads the art's color only while a widget shows it.
    property bool _counted: false
    function _count(on) {
        if (on === _counted)
            return;
        _counted = on;
        Media.artTintUsers += on ? 1 : -1;
    }
    onWantsTintChanged: _count(wantsTint)
    Component.onCompleted: _count(wantsTint)
    Component.onDestruction: _count(false)
}
