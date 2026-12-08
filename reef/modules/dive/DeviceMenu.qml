import QtQuick
import qs.theme
import qs.services
import qs.components

// A device picker in Dive's Audio card: a button with the current device that opens the
// list in place, under it.
Column {
    id: root

    property string icon: ""
    property string label: ""
    property var current: null
    property var devices: []
    property bool expanded: false
    signal picked(var node)

    spacing: Tokens.spaceHalf

    ToneButton {
        id: button
        width: parent.width
        height: Tokens.chipHeight + Tokens.space1
        radius: Tokens.radiusMd
        label: root.label + ": " + Audio.outputName(root.current) + (root.expanded ? ", open" : "")
        onClicked: root.expanded = !root.expanded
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

    Repeater {
        model: root.expanded ? root.devices : []
        ToneButton {
            required property var modelData
            width: root.width
            height: Tokens.chipHeight
            radius: Tokens.radiusSm
            tone: modelData === root.current ? "secondary" : "neutral"
            neutralColor: Colors.surfaceContainerLow
            label: Audio.outputName(modelData)
            onClicked: {
                root.picked(modelData);
                root.expanded = false;
            }
            StyledText {
                x: Tokens.space3
                anchors.verticalCenter: parent.verticalCenter
                width: parent.width - Tokens.space3 * 2
                elide: Text.ElideRight
                style: "bodySm"
                color: parent.content
                text: Audio.outputName(parent.modelData)
            }
        }
    }
}
