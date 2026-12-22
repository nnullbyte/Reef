import QtQuick
import qs.theme
import qs.services
import qs.components

// A quiet text button of the Coral app (coral-control tall): an icon, a few words and, for one that
// opens a menu, a small arrow; nothing behind it until it's hovered. Under the prompt box (the mode,
// the model), on its folder tab, and in the side pane.
//
//   CoralQuiet { icon: "folder"; text: "Reef"; menu: true; onClicked: … }
Item {
    id: root

    property string icon: ""
    property string text: ""
    property string label: text
    property bool menu: false
    property bool active: false            // its menu is open, or it's the chosen one
    property bool enabledState: true
    property string style: "rowLabel"
    property color ink: Colors.on.surfaceVariant
    property real maxText: Tokens.coralMenuWidth / 2
    property real size: Tokens.coralControl
    readonly property alias hovered: mouse.containsMouse
    signal clicked

    implicitWidth: row.implicitWidth + Tokens.space2 * 2
    implicitHeight: size
    opacity: enabledState ? 1 : Tokens.disabledOpacity
    activeFocusOnTab: enabledState && visible
    Accessible.role: menu ? Accessible.ButtonMenu : Accessible.Button
    Accessible.name: label
    Keys.onReturnPressed: if (enabledState) clicked()
    Keys.onSpacePressed: if (enabledState) clicked()

    Rectangle {
        anchors.fill: parent
        radius: Tokens.radiusSm
        color: root.active ? Colors.surfaceContainerHigh : Qt.alpha(Colors.surfaceContainerHigh, 0)
        border.width: root.activeFocus ? 2 : 0
        border.color: Colors.primary
        Rectangle {
            anchors.fill: parent
            radius: parent.radius
            color: Colors.on.surface
            opacity: !root.enabledState ? 0 : mouse.pressed ? Tokens.statePressedOpacity : mouse.containsMouse ? Tokens.stateHoverOpacity : 0
        }
    }
    Row {
        id: row
        anchors.centerIn: parent
        spacing: Tokens.space1
        Icon {
            anchors.verticalCenter: parent.verticalCenter
            visible: root.icon !== ""
            name: root.icon
            size: Tokens.iconXs
            color: root.ink
        }
        StyledText {
            anchors.verticalCenter: parent.verticalCenter
            visible: root.text !== ""
            width: Math.min(implicitWidth, root.maxText)
            elide: Text.ElideMiddle
            style: root.style
            color: root.active ? Colors.on.surface : root.ink
            text: root.text
        }
        Icon {
            anchors.verticalCenter: parent.verticalCenter
            visible: root.menu
            name: "expand_more"
            size: Tokens.iconXs
            color: root.ink
        }
    }
    MouseArea {
        id: mouse
        anchors.fill: parent
        hoverEnabled: true
        cursorShape: root.enabledState ? Qt.PointingHandCursor : Qt.ArrowCursor
        onClicked: if (root.enabledState) {
            Sounds.click();
            root.clicked();
        }
    }
}
