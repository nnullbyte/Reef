import QtQuick
import Quickshell
import qs.theme
import qs.services
import qs.components

// A device picker in Dive's Audio card: a button with the current device that opens a
// context menu of the devices under it (in choice mode: the current one checked), drawn over
// Dive's whole window.
Column {
    id: root

    property string icon: ""
    property string label: ""
    property var current: null
    property var devices: []
    readonly property bool expanded: popup.open
    signal picked(var node)

    spacing: Tokens.spaceHalf

    ToneButton {
        id: button
        width: parent.width
        height: Tokens.chipHeight + Tokens.space1
        radius: Tokens.radiusMd
        label: root.label + ": " + Audio.outputName(root.current) + (root.expanded ? ", " + I18n.tr("open") : "")
        onClicked: {
            if (popup.open) {
                popup.hide();
                return;
            }
            popup.show([root.devices.map(n => ({ text: Audio.outputName(n), checked: n === root.current ? true : undefined, run: () => root.picked(n) }))],
                { beside: button, side: "below" });
        }
        Row {
            x: Tokens.space3
            anchors.verticalCenter: parent.verticalCenter
            width: parent.width - Tokens.space3 * 2
            spacing: Tokens.space2
            Icon {
                id: lead
                anchors.verticalCenter: parent.verticalCenter
                name: root.icon
                size: Tokens.iconSm
            }
            StyledText {
                anchors.verticalCenter: parent.verticalCenter
                width: parent.width - lead.width - chevron.width - parent.spacing * 2
                elide: Text.ElideRight
                style: "bodySm"
                text: Audio.outputName(root.current)
            }
            Icon {
                id: chevron
                anchors.verticalCenter: parent.verticalCenter
                name: root.expanded ? "expand_less" : "expand_more"
                size: Tokens.iconSm
            }
        }
    }

    ContextMenuPopup {
        id: popup
        parent: root.QsWindow.window?.contentItem ?? root
        anchors.fill: parent
        z: 100
        Accessible.name: root.label
        onDismissed: button.forceActiveFocus()
    }
}
