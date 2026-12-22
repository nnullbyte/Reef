import QtQuick
import qs.theme
import qs.components

// A pill button with an icon and a label, for the Coral app's pages (Load, the download
// size, Unload, Allow…). tone: "primary", "tonal" (secondary-container) or "neutral"
// (surface-container-high). Pressing squashes the corners (spatial-fast). At coral-control or less its
// text and icon are smaller too.
//
//   CoralPill { icon: "play_arrow"; text: I18n.tr("Load"); tone: "primary"; onClicked: … }
Item {
    id: root

    property string icon: ""
    property string text: ""
    property string tone: "neutral"
    property real size: Tokens.appTool
    property bool enabledState: true
    property string label: text            // for screen readers when the text is a number
    signal clicked

    implicitHeight: size
    readonly property bool small: size <= Tokens.coralControl
    implicitWidth: row.implicitWidth + (text !== "" ? (small ? Tokens.space3 : Tokens.space4) * 2 : 0) + (text === "" ? size - row.implicitWidth : 0)
    opacity: enabledState ? 1 : Tokens.disabledOpacity

    readonly property color fill: tone === "primary" ? Colors.primary
        : tone === "tonal" ? Colors.secondaryContainer : Colors.surfaceContainerHigh
    readonly property color ink: tone === "primary" ? Colors.on.primary
        : tone === "tonal" ? Colors.on.secondaryContainer : Colors.on.surface

    activeFocusOnTab: enabledState
    Accessible.role: Accessible.Button
    Accessible.name: label
    Keys.onReturnPressed: if (enabledState) clicked()
    Keys.onSpacePressed: if (enabledState) clicked()

    Spring {
        id: corner
        spec: Motion.spatialFast
        target: mouse.pressed ? Tokens.radiusMd : Tokens.pill(root.height)
    }
    Rectangle {
        anchors.fill: parent
        radius: corner.value
        color: root.fill
        border.width: root.activeFocus ? 2 : 0
        border.color: root.tone === "primary" ? Colors.on.primary : Colors.primary
        Rectangle {
            anchors.fill: parent
            radius: parent.radius
            color: root.ink
            opacity: mouse.pressed ? Tokens.statePressedOpacity : mouse.containsMouse ? Tokens.stateHoverOpacity : 0
        }
    }
    Row {
        id: row
        anchors.centerIn: parent
        spacing: root.small ? Tokens.space1 : Tokens.space2
        Icon {
            anchors.verticalCenter: parent.verticalCenter
            visible: root.icon !== ""
            name: root.icon
            size: root.small ? Tokens.iconXs : Tokens.iconSm
            color: root.ink
        }
        StyledText {
            anchors.verticalCenter: parent.verticalCenter
            visible: root.text !== ""
            style: root.small ? "labelMd" : "buttonLabel"
            color: root.ink
            text: root.text
        }
    }
    MouseArea {
        id: mouse
        anchors.fill: parent
        enabled: root.enabledState
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        onClicked: root.clicked()
    }
}
