import QtQuick

// A control-center tile from a mod (docs/SDK.md, sdk 1). The control center draws it like its
// own tiles (QuickTiles: icon, title, subtitle, on or off, the M3E shape); the mod only says
// what it shows and what a press does.
//
//   ReefTile {
//       icon: "coffee"; title: mod.tr("Coffee"); subtitle: on ? mod.tr("Brewing") : ""
//       onToggled: on = !on
//   }
//
// The tile sends: toggled (a press), held (a long press or right click: a mod opens its own
// settings or app here).
QtObject {
    property ModContext mod: null
    property string icon: "extension"
    property string title: ""
    property string subtitle: ""
    property bool on: false
    property bool available: true
    signal toggled
    signal held
}
