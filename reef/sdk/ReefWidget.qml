import QtQuick
import qs.theme

// A home widget from a mod (docs/SDK.md, sdk 1). The desktop places it, sizes it and gives it
// edit mode's chrome (modules/home/HomeWidget); the mod draws inside. Its options are the
// ones its mod.json lists for the widget (edit mode's Widget card shows them).
//
//   ReefWidget {
//       implicitWidth: Tokens.widgetDateSize; implicitHeight: Tokens.widgetDateSize
//       StyledText { anchors.centerIn: parent; text: Reef.time }
//   }
//
// Given by the shell: mod, options, size ("small" | "medium" | "large"), interactive (false
// while edit mode moves it, and in previews).
Rectangle {
    property ModContext mod: null
    property var options: ({})
    property string size: "medium"
    property bool interactive: true
    // The outline edit mode draws follows this.
    readonly property real outlineRadius: radius

    radius: Tokens.radius2xl
    color: Colors.surfaceContainer
    Accessible.role: Accessible.Grouping
}
