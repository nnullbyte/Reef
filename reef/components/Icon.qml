import QtQuick
import Quickshell
import qs.theme

// A Material Symbols Rounded glyph (DESIGN.md §6).
//
//   Icon { name: "wifi"; filled: Network.enabled }
//
// FILL 0 → 1 means active. It crossfades an outlined glyph into a filled one with
// effects-fast instead of animating the FILL axis: every new axis value makes Qt build a
// new font instance from the variable font, which stalls the GUI thread for well over a
// frame (the Island's tab circles ran at ~5 fps) and costs about 30 MB while it's used.
// The two glyphs come from static instances of the font, one per fill and optical size
// (Type.iconFamily), shared by every icon of that size.
// opsz follows the size (snapped to Material's optical sizes), and a window's `textScale`
// (Settings) enlarges it. Icons are decorative to screen readers; the control that holds
// one carries the label.
Item {
    id: root

    property string name: ""
    property bool filled: false
    property real size: Tokens.iconMd
    property real weight: 400
    property real grade: 0
    property color color: Colors.on.surfaceVariant
    readonly property real fill: fillSpring.value
    readonly property real shownSize: size * (QsWindow.window?.textScale ?? 1)

    implicitWidth: shownSize
    implicitHeight: shownSize
    Accessible.ignored: true

    Spring {
        id: fillSpring
        spec: Motion.effectsFast
        target: root.filled ? 1 : 0
    }

    // Each glyph is built only while it shows: a glyph that is laid out loads its font
    // (shared by every icon with the same fill and optical size), so an
    // icon that never fills never asks for the filled one, and an icon that isn't on screen
    // (hidden, or in a part of a surface that isn't showing) holds no glyph at all. Its size
    // doesn't depend on the glyph, so nothing moves when one is built. opsz snaps to
    // Material's optical sizes (Type.iconAxes).
    readonly property real _filledShare: Math.max(0, Math.min(1, fill))
    readonly property bool _drawn: visible && name !== ""

    component Glyph: Text {
        property real fillAxis: 0
        text: root.name
        color: root.color
        font.family: Type.iconFamily(fillAxis, root.weight, root.grade, root.shownSize)
        font.pixelSize: root.shownSize
        font.variableAxes: Type.iconAxes(fillAxis, root.weight, root.grade, root.shownSize)
        horizontalAlignment: Text.AlignHCenter
        verticalAlignment: Text.AlignVCenter
        // (Distance fields where the window scales what it draws, as StyledText.)
        renderType: QsWindow.window?.scaledContent ? Text.QtRendering : Text.NativeRendering
        Accessible.ignored: true
    }

    Loader {
        anchors.fill: parent
        active: root._drawn && 1 - root._filledShare > 0.001
        opacity: 1 - root._filledShare
        sourceComponent: Glyph { fillAxis: 0 }
    }
    Loader {
        anchors.fill: parent
        active: root._drawn && root._filledShare > 0.001
        opacity: root._filledShare
        sourceComponent: Glyph { fillAxis: 1 }
    }
}
