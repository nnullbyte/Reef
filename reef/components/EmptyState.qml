import QtQuick
import qs.theme
import qs.services

// An app's empty or error state (SURFACES.md → Apps (shared window)): an M3E shape
// (settings-option-glyph × 2) in the app's tint holding the icon, one title-md line, and at
// most one button. No how-to text.
//
//   EmptyState { icon: "alarm"; text: "No alarms"; tint: "tertiary"; buttonText: "Add a city"; onClicked: … }
Column {
    id: root

    property string icon: ""
    property string text: ""
    property string tint: "tertiary"
    property string buttonText: ""
    signal clicked

    spacing: Tokens.space4

    ShapeItem {
        anchors.horizontalCenter: parent.horizontalCenter
        width: Tokens.settingsOptionGlyph * 2
        height: width
        radii: Shapes.sample("cookie9", width, height)
        color: root.tint === "primary" ? Colors.primaryContainer : root.tint === "secondary" ? Colors.secondaryContainer : Colors.tertiaryContainer
        Icon {
            anchors.centerIn: parent
            name: root.icon
            size: Tokens.iconLg
            color: root.tint === "primary" ? Colors.on.primaryContainer : root.tint === "secondary" ? Colors.on.secondaryContainer : Colors.on.tertiaryContainer
        }
    }
    StyledText {
        anchors.horizontalCenter: parent.horizontalCenter
        style: "titleMd"
        text: root.text
    }
    ToneButton {
        visible: root.buttonText !== ""
        anchors.horizontalCenter: parent.horizontalCenter
        icon: "add"
        text: root.buttonText
        tone: "accent"
        onClicked: {
            Sounds.click();
            root.clicked();
        }
    }
}
