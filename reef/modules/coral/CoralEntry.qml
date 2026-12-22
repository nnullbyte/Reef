import QtQuick
import qs.theme
import qs.services
import qs.components

// A row of the Coral app's Extensions and Scheduled pages (coral-entry at its shortest): an icon, a name
// with a quiet tag beside it, and what it is under it; its children (a switch, buttons) go at its end.
// Rows of a group sit together, the outer corners radius-lg.
Rectangle {
    id: root

    property string icon: ""
    property string name: ""
    property string tag: ""
    property string detail: ""
    property bool mono: false             // the name is code (a rule, a command)
    property bool bad: false
    property bool dimmed: false
    property bool first: true
    property bool last: true
    property bool pressable: false
    default property alias trailing: trail.data
    signal clicked

    width: parent?.width ?? 0
    height: Math.max(Tokens.coralEntry, words.implicitHeight + Tokens.space2 * 2)
    topLeftRadius: first ? Tokens.radiusLg : Tokens.radiusXs
    topRightRadius: topLeftRadius
    bottomLeftRadius: last ? Tokens.radiusLg : Tokens.radiusXs
    bottomRightRadius: bottomLeftRadius
    color: Colors.surfaceContainerLow
    activeFocusOnTab: pressable
    Accessible.role: pressable ? Accessible.Button : Accessible.ListItem
    Accessible.name: name + (detail !== "" ? ", " + detail : "")
    Keys.onReturnPressed: if (pressable) clicked()
    Keys.onSpacePressed: if (pressable) clicked()
    border.width: activeFocus ? 2 : 0
    border.color: Colors.primary

    MouseArea {
        anchors.fill: parent
        enabled: root.pressable
        cursorShape: enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
        onClicked: root.clicked()
    }
    Icon {
        id: glyph
        visible: root.icon !== ""
        x: Tokens.space3
        anchors.verticalCenter: parent.verticalCenter
        name: root.icon
        size: Tokens.iconXs
        color: root.bad ? Colors.error : Colors.on.surfaceVariant
    }
    Column {
        id: words
        x: Tokens.space3 + (glyph.visible ? glyph.width + Tokens.space3 : 0)
        anchors.verticalCenter: parent.verticalCenter
        width: parent.width - x - trail.width - Tokens.space3 * 2
        opacity: root.dimmed ? Tokens.disabledOpacity : 1
        Row {
            spacing: Tokens.space2
            StyledText {
                id: nameText
                width: Math.min(implicitWidth, words.width - (tagText.visible ? tagText.width + parent.spacing : 0))
                elide: Text.ElideRight
                style: root.mono ? "monoSm" : "tileLabel"
                textFormat: Text.PlainText
                color: Colors.on.surface
                text: root.name
            }
            StyledText {
                id: tagText
                anchors.baseline: nameText.baseline
                visible: root.tag !== ""
                style: "labelSm"
                color: Colors.on.surfaceVariant
                text: root.tag
            }
        }
        StyledText {
            width: parent.width
            visible: root.detail !== ""
            wrapMode: Text.Wrap
            maximumLineCount: 3
            elide: Text.ElideRight
            style: "bodySm"
            textFormat: Text.PlainText
            color: root.bad ? Colors.error : Colors.on.surfaceVariant
            text: root.detail
        }
    }
    Row {
        id: trail
        anchors.right: parent.right
        anchors.rightMargin: Tokens.space2
        anchors.verticalCenter: parent.verticalCenter
        spacing: Tokens.space1
    }
}
