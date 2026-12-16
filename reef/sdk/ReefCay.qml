import QtQuick

// A cay from a mod (docs/SDK.md, sdk 1): a face in the bar. The bar gives it its pill, hover
// and focus, and lays it out on any edge; the mod draws the face (at most bar-cay-height tall,
// or wide on a side edge) and says what it is (label, for screen readers and the tooltip).
//
//   ReefCay {
//       label: mod.tr("Coffee timer")
//       implicitWidth: face.implicitWidth; implicitHeight: face.implicitHeight
//       StyledText { id: face; style: "barTitle"; text: "☕ 4:00" }
//       onActivated: mod.notify(mod.tr("Started"))
//   }
//
// Given by the shell: mod, vertical (a side edge), edge ("top" | "bottom" | "left" | "right").
// The cay sends: activated (a click, Enter or Space), scrolled(direction: 1 up, -1 down).
Item {
    property ModContext mod: null
    property bool vertical: false
    property string edge: "bottom"
    property string label: ""
    signal activated
    signal scrolled(int direction)

    Accessible.role: Accessible.Button
    Accessible.name: label
}
