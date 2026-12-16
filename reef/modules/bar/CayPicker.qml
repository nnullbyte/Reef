import QtQuick
import qs.theme
import qs.services
import qs.components

// Add cays (edit mode's Bar section, Settings → Bar & Island): a pill with a plus for every
// cay that isn't on the bar, with its icon and name, as the control center's "Add tiles" does. Clicking one puts it at the end of the bar's left (top)
// zone (the clock docks before Status); a Spacer can be added up to BarCays.maxSpacers times.
// A cay that wouldn't fit on every bar (BarCays.fits) can't be added: its pill reads
// "No room" until something else comes off.
Flow {
    id: root

    spacing: Tokens.space2
    // The pills' fill; hovered, a state layer of on-surface over it.
    property color pillColor: Colors.surfaceContainerHigh
    // The pill pointed at or focused, for a caption line elsewhere ("" for none).
    readonly property string hot: hovered !== "" ? hovered : focused
    property string hovered: ""
    property string focused: ""
    Accessible.role: Accessible.List
    Accessible.name: I18n.tr("Add cays")

    Repeater {
        model: BarCays.absent

        Item {
            id: pill
            required property string modelData
            readonly property bool room: BarCays.fits(modelData)
            width: row.implicitWidth + Tokens.space3 * 2
            height: Tokens.chipHeight
            opacity: room ? 1 : Tokens.disabledOpacity

            function add() {
                if (room)
                    BarCays.add(modelData);
            }

            activeFocusOnTab: true
            onActiveFocusChanged: {
                if (activeFocus)
                    root.focused = modelData;
                else if (root.focused === modelData)
                    root.focused = "";
            }
            Accessible.role: Accessible.Button
            Accessible.name: room ? I18n.tr("Add %1", BarCays.labels[modelData]) : I18n.tr("%1: no room on the bar", BarCays.labels[modelData])
            Keys.onReturnPressed: add()
            Keys.onSpacePressed: add()

            Rectangle {
                anchors.fill: parent
                radius: Tokens.pill(height)
                color: mouse.containsMouse && pill.room ? Qt.tint(root.pillColor, Qt.alpha(Colors.on.surface, Tokens.stateHoverOpacity)) : root.pillColor
                border.width: pill.activeFocus ? 2 : 0
                border.color: Colors.primary
                Behavior on color { ColorAnimation { duration: Motion.duration(Motion.effectsFast) } }
            }
            Row {
                id: row
                anchors.centerIn: parent
                spacing: Tokens.space1
                Icon {
                    anchors.verticalCenter: parent.verticalCenter
                    name: pill.room ? "add" : "block"
                    size: Tokens.iconXs
                    color: Colors.primary
                }
                Icon {
                    anchors.verticalCenter: parent.verticalCenter
                    name: BarCays.icons[pill.modelData] ?? ""
                    size: Tokens.iconXs
                    color: Colors.on.surfaceVariant
                }
                StyledText {
                    anchors.verticalCenter: parent.verticalCenter
                    style: "chipLabel"
                    text: BarCays.labels[pill.modelData] ?? ""
                }
                StyledText {
                    anchors.verticalCenter: parent.verticalCenter
                    style: "labelSm"
                    color: Colors.on.surfaceVariant
                    visible: !pill.room
                    text: I18n.tr("No room")
                }
            }
            MouseArea {
                id: mouse
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: pill.room ? Qt.PointingHandCursor : Qt.ArrowCursor
                onClicked: pill.add()
                onContainsMouseChanged: {
                    if (containsMouse)
                        root.hovered = pill.modelData;
                    else if (root.hovered === pill.modelData)
                        root.hovered = "";
                }
            }
        }
    }
}
