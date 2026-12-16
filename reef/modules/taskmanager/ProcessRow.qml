import QtQuick
import qs.theme
import qs.services
import qs.components

// Task Manager: one process in Processes. Its icon (an app's window or a gear), its name
// (an app's window title under it), then CPU, memory, PID and user; the CPU and memory
// cells tint toward primary-container as they get busy (the "heat" Windows shows).
// Selected rows sit on secondary-container.
Item {
    id: root

    required property var process
    property var columns: []
    property var widthOf: c => 0
    property bool selected: false
    signal picked
    signal menu(point at)

    implicitHeight: Tokens.taskmanRow
    Accessible.role: Accessible.Row
    Accessible.name: I18n.tr("%1, CPU %2 percent, memory %3", process.name, process.cpu.toFixed(1), TaskManager.bytes(process.mem))

    // How warm a cell is, 0..1: CPU against a quarter of the machine, memory against 2 GiB.
    function heat(key) {
        return key === "cpu" ? Math.min(1, process.cpu / 25) : key === "mem" ? Math.min(1, process.mem / 2147483648) : 0;
    }
    function text(key) {
        switch (key) {
        case "cpu": return process.cpu.toFixed(1) + "%";
        case "mem": return TaskManager.bytes(process.mem);
        case "pid": return String(process.pid);
        case "user": return process.user;
        }
        return process.name;
    }

    Rectangle {
        anchors.fill: parent
        anchors.topMargin: Tokens.spaceHalf / 2
        anchors.bottomMargin: Tokens.spaceHalf / 2
        radius: Tokens.radiusMd
        color: rowFill.value
        ColorSpring {
            id: rowFill
            target: root.selected ? Colors.secondaryContainer : hover.hovered ? Qt.alpha(Colors.on.surface, Tokens.stateHoverOpacity) : "transparent"
        }
    }

    Row {
        x: Tokens.space4
        height: parent.height
        Repeater {
            model: root.columns
            Item {
                id: col
                required property var modelData
                width: root.widthOf(modelData)
                height: parent.height
                Rectangle {
                    visible: col.modelData.key === "cpu" || col.modelData.key === "mem"
                    anchors.fill: parent
                    anchors.margins: Tokens.spaceHalf
                    radius: Tokens.radiusSm
                    color: Colors.primaryContainer
                    opacity: root.heat(col.modelData.key) * Tokens.widgetSecondaryOpacity
                }
                Row {
                    visible: col.modelData.key === "name"
                    anchors.verticalCenter: parent.verticalCenter
                    width: parent.width - Tokens.space3
                    spacing: Tokens.space3
                    Icon {
                        anchors.verticalCenter: parent.verticalCenter
                        name: root.process.app ? "web_asset" : "settings"
                        size: Tokens.iconMd
                        color: root.process.app ? Colors.primary : Colors.on.surfaceVariant
                    }
                    Column {
                        anchors.verticalCenter: parent.verticalCenter
                        width: parent.width - Tokens.iconMd - parent.spacing
                        StyledText {
                            width: parent.width
                            elide: Text.ElideRight
                            style: "bodyMd"
                            color: root.selected ? Colors.on.secondaryContainer : Colors.on.surface
                            text: root.process.name
                        }
                        StyledText {
                            visible: root.process.window !== ""
                            width: parent.width
                            elide: Text.ElideRight
                            style: "labelSm"
                            color: Colors.on.surfaceVariant
                            text: root.process.window
                        }
                    }
                }
                StyledText {
                    visible: col.modelData.key !== "name"
                    anchors.verticalCenter: parent.verticalCenter
                    anchors.left: parent.left
                    anchors.right: parent.right
                    anchors.rightMargin: Tokens.space3
                    anchors.leftMargin: Tokens.space2
                    horizontalAlignment: col.modelData.align === "right" ? Text.AlignRight : Text.AlignLeft
                    elide: Text.ElideRight
                    style: col.modelData.key === "user" ? "bodyMd" : "monoMd"
                    color: root.selected ? Colors.on.secondaryContainer : Colors.on.surface
                    text: root.text(col.modelData.key)
                }
            }
        }
    }

    HoverHandler {
        id: hover
    }
    TapHandler {
        acceptedButtons: Qt.LeftButton
        onTapped: {
            Sounds.click();
            root.picked();
        }
    }
    TapHandler {
        acceptedButtons: Qt.RightButton
        onTapped: (point) => root.menu(point.position)
    }
}
