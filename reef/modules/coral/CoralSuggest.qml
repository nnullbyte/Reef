import QtQuick
import qs.theme
import qs.services
import qs.components

// What can go next in the prompt box, listed over it (coral-suggest-width, at most
// coral-suggest-height, then it scrolls): commands after "/", files after "@". Up and Down move,
// Tab or Enter take one, Escape closes it; the prompt box keeps the keyboard and calls these.
//
//   rows: [{ icon, text, detail, value }]
Rectangle {
    id: root

    property var rows: []
    property int current: 0
    readonly property bool open: rows.length > 0
    signal picked(var row)

    onRowsChanged: current = 0
    function move(by) {
        current = (current + by + rows.length) % rows.length;
        list.positionViewAtIndex(current, ListView.Contain);
    }
    function take() {
        if (rows[current])
            picked(rows[current]);
    }

    visible: fade.value > 0.01
    opacity: fade.value
    Spring {
        id: fade
        spec: Motion.effectsFast
        target: root.open ? 1 : 0
    }
    width: Math.min(Tokens.coralSuggestWidth, parent?.width ?? 0)
    height: Math.min(Tokens.coralSuggestHeight, list.contentHeight + Tokens.space1 * 2)
    radius: Tokens.radiusLg
    color: Colors.surfaceContainerHigh
    border.width: 1
    border.color: Colors.outlineVariant
    clip: true
    Accessible.role: Accessible.List
    Accessible.name: I18n.tr("Suggestions")

    ListView {
        id: list
        anchors.fill: parent
        anchors.margins: Tokens.space1
        model: root.rows.length
        clip: true
        boundsBehavior: Flickable.StopAtBounds
        delegate: Item {
            id: row
            required property int index
            readonly property var r: root.rows[index] ?? ({})
            width: list.width
            height: Tokens.coralSideRow
            Accessible.role: Accessible.ListItem
            Accessible.name: (r.text ?? "") + (r.detail ? ", " + r.detail : "")
            Accessible.selected: index === root.current
            Rectangle {
                anchors.fill: parent
                radius: Tokens.radiusMd
                color: Colors.on.surface
                opacity: row.index === root.current ? Tokens.statePressedOpacity : 0
            }
            Icon {
                id: glyph
                x: Tokens.space2
                anchors.verticalCenter: parent.verticalCenter
                name: row.r.icon ?? ""
                size: Tokens.iconXs
            }
            StyledText {
                id: name
                anchors.left: glyph.right
                anchors.leftMargin: Tokens.space2
                anchors.verticalCenter: parent.verticalCenter
                width: Math.min(implicitWidth, row.width - x - Tokens.space2)
                elide: Text.ElideMiddle
                style: "rowLabel"
                color: Colors.on.surface
                text: row.r.text ?? ""
            }
            StyledText {
                anchors.left: name.right
                anchors.leftMargin: Tokens.space3
                anchors.right: parent.right
                anchors.rightMargin: Tokens.space2
                anchors.verticalCenter: parent.verticalCenter
                elide: Text.ElideRight
                style: "bodySm"
                color: Colors.on.surfaceVariant
                text: row.r.detail ?? ""
            }
            MouseArea {
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onPositionChanged: root.current = row.index
                onClicked: root.picked(row.r)
            }
        }
    }
}
