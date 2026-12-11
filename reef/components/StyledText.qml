import QtQuick
import Quickshell
import qs.theme

// Text in one of Reef's type styles.
//
//   StyledText { style: "labelLg"; text: "Do not disturb" }
//   StyledText { style: "numeralXl"; rond: 100; text: "09:41" }
//
// `weight`, `rond` and `wdth` drive the variable axes and can be animated
// (DESIGN.md §5: wght on press, ROND on playful surfaces, wdth for tight numerals).
// A window can enlarge all of its text with a `textScale` property (Settings does).
Text {
    id: root

    property string style: "bodyMd"
    property real weight: Type.spec(style).weight
    // A style can set its own (tokens.json fontWidth, roundness).
    property real rond: Type.spec(style).rond ?? 0
    property real wdth: Type.spec(style).wdth ?? 100
    // The window's own text scale (Settings), else 1.
    readonly property real windowScale: QsWindow.window?.textScale ?? 1

    color: Colors.on.surface
    font.family: Type.family(style)
    font.pixelSize: Type.size(style) * windowScale
    font.letterSpacing: Type.spec(style).letterSpacing * Tokens.textScale * windowScale
    font.weight: Math.max(1, Math.min(1000, Math.round(weight)))
    // Spelled by Type so equal looks share one font instance (see Type.textAxes).
    font.variableAxes: Type.textAxes(style, weight, rond, wdth)
    lineHeight: Type.lineHeight(style) * windowScale
    lineHeightMode: Text.FixedHeight
    verticalAlignment: Text.AlignVCenter
    // Hinted to whole pixels, unless the window scales what it draws (a Compact or Large bar,
    // home widgets): then distance fields, sharp at any scale.
    renderType: QsWindow.window?.scaledContent ? Text.QtRendering : Text.NativeRendering
}
