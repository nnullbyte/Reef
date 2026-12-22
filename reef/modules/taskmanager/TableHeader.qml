import QtQuick
import qs.theme
import qs.services
import qs.components

// Task Manager: a list's column headings. Each column is { key, label, width } (width -1
// fills what's left; one column may). A column with `sortable` sorts on click, again to
// reverse; the sorted one shows an arrow and reads in primary.
//
//   TableHeader { columns: […]; sortKey: TaskManager.sortKey; descending: …; onSort: k => … }
Item {
    id: root

    property var columns: []
    property string sortKey: ""
    property bool descending: true
    signal sort(string key)

    implicitHeight: Tokens.taskmanRow
    readonly property real _fixed: columns.reduce((n, c) => n + (c.width > 0 ? c.width : 0), 0)
    function widthOf(c) {
        return c.width > 0 ? c.width : Math.max(0, width - Tokens.space4 * 2 - _fixed);
    }

    Row {
        x: Tokens.space4
        height: parent.height
        Repeater {
            model: root.columns
            Item {
                id: col
                required property var modelData
                readonly property bool current: root.sortKey === modelData.key
                width: root.widthOf(modelData)
                height: parent.height
                activeFocusOnTab: modelData.sortable ?? false
                Accessible.role: Accessible.ColumnHeader
                Accessible.name: modelData.label + (current ? (root.descending ? ", " + I18n.tr("sorted descending") : ", " + I18n.tr("sorted ascending")) : "")
                Keys.onReturnPressed: if (modelData.sortable) root.sort(modelData.key)
                Keys.onSpacePressed: if (modelData.sortable) root.sort(modelData.key)

                Row {
                    anchors.verticalCenter: parent.verticalCenter
                    anchors.right: col.modelData.align === "right" ? parent.right : undefined
                    anchors.rightMargin: Tokens.space3
                    spacing: Tokens.space1
                    StyledText {
                        anchors.verticalCenter: parent.verticalCenter
                        style: "labelLg"
                        color: col.current ? Colors.primary : Colors.on.surfaceVariant
                        text: col.modelData.label
                    }
                    Icon {
                        anchors.verticalCenter: parent.verticalCenter
                        visible: col.current
                        name: root.descending ? "arrow_downward" : "arrow_upward"
                        size: Tokens.iconSm
                        color: Colors.primary
                    }
                }
                Rectangle {
                    anchors.fill: parent
                    anchors.margins: Tokens.spaceHalf
                    radius: Tokens.radiusSm
                    color: Colors.on.surface
                    opacity: tap.hovered && (col.modelData.sortable ?? false) ? Tokens.stateHoverOpacity : 0
                }
                Rectangle {
                    anchors.fill: parent
                    anchors.margins: Tokens.spaceHalf
                    radius: Tokens.radiusSm
                    color: "transparent"
                    visible: col.activeFocus
                    border.width: 2
                    border.color: Colors.primary
                }
                HoverHandler {
                    id: tap
                    cursorShape: (col.modelData.sortable ?? false) ? Qt.PointingHandCursor : Qt.ArrowCursor
                }
                TapHandler {
                    enabled: col.modelData.sortable ?? false
                    onTapped: {
                        Sounds.click();
                        root.sort(col.modelData.key);
                    }
                }
            }
        }
    }
}
