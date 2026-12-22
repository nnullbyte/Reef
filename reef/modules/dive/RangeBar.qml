import QtQuick
import qs.theme

// A range on a timeline (Dive's Clips card trims with it): the kept part in primary between
// two handles. Drag a handle, or focus it and use the arrow keys.
Item {
    id: root

    property real from: 0        // 0..1
    property real to: 1
    property string label: ""
    signal moved(real from, real to)

    implicitHeight: Tokens.chipHeight
    readonly property real handle: Tokens.space2
    readonly property real usable: width - handle

    Rectangle {
        anchors.verticalCenter: parent.verticalCenter
        width: parent.width
        height: parent.height / 2
        radius: Tokens.pill(height)
        color: Colors.surfaceContainerHighest
    }
    Rectangle {
        anchors.verticalCenter: parent.verticalCenter
        x: root.from * root.usable
        width: (root.to - root.from) * root.usable + root.handle
        height: parent.height / 2
        radius: Tokens.radiusXs
        color: Colors.primaryContainer
    }

    Repeater {
        model: ["from", "to"]
        Rectangle {
            id: knob
            required property string modelData
            readonly property bool start: modelData === "from"
            x: (start ? root.from : root.to) * root.usable
            width: root.handle
            height: root.height
            radius: Tokens.pill(width)
            color: Colors.primary
            border.width: activeFocus ? 2 : 0
            border.color: Colors.on.surface
            activeFocusOnTab: true
            Accessible.role: Accessible.Slider
            Accessible.name: root.label + ", " + (start ? I18n.tr("start") : I18n.tr("end"))
            function set(v) {
                v = Math.max(0, Math.min(1, v));
                if (start)
                    root.moved(Math.min(v, root.to - 0.01), root.to);
                else
                    root.moved(root.from, Math.max(v, root.from + 0.01));
            }
            Keys.onLeftPressed: set((start ? root.from : root.to) - 0.01)
            Keys.onRightPressed: set((start ? root.from : root.to) + 0.01)
            MouseArea {
                anchors.fill: parent
                anchors.margins: -Tokens.space2
                cursorShape: Qt.SizeHorCursor
                onPositionChanged: mouse => {
                    if (pressed)
                        knob.set(mapToItem(root, mouse.x, 0).x / root.usable);
                }
            }
        }
    }
}
