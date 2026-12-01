import QtQuick
import qs.theme
import qs.services
import qs.components

// Date home widget: the weekday over today's number (numeral-xl, ROND 100) and the month,
// on a radius-2xl squircle in the chosen container color. Options: color, show the year.
Rectangle {
    id: root

    property var options: ({})
    property string size: "medium"
    property bool interactive: true
    readonly property real outlineRadius: radius
    readonly property string tone: options.color ?? "secondary"
    readonly property color ink: tone === "primary" ? Colors.on.primaryContainer
        : tone === "tertiary" ? Colors.on.tertiaryContainer : Colors.on.secondaryContainer

    implicitWidth: Tokens.widgetDateSize
    implicitHeight: Tokens.widgetDateSize
    radius: Tokens.radius2xl
    color: tone === "primary" ? Colors.primaryContainer : tone === "tertiary" ? Colors.tertiaryContainer : Colors.secondaryContainer

    Accessible.role: Accessible.StaticText
    Accessible.name: Qt.formatDate(Time.now, "dddd d MMMM yyyy")

    Column {
        anchors.centerIn: parent

        StyledText {
            anchors.horizontalCenter: parent.horizontalCenter
            style: "labelLg"
            font.capitalization: Font.AllUppercase
            color: root.ink
            text: Qt.formatDate(Time.now, "dddd")
        }
        StyledText {
            anchors.horizontalCenter: parent.horizontalCenter
            style: "numeralXl"
            rond: 100
            color: root.ink
            text: Time.now.getDate()
        }
        StyledText {
            anchors.horizontalCenter: parent.horizontalCenter
            style: "optionLabel"
            color: root.ink
            opacity: Tokens.widgetSecondaryOpacity
            text: Qt.formatDate(Time.now, root.options.year ? "MMMM yyyy" : "MMMM")
        }
    }
}
