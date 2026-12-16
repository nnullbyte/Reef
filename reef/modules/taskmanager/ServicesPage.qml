import QtQuick
import qs.theme
import qs.services
import qs.components

// Task Manager → Services: systemd services for the user or the whole system (the header's
// segmented switch), running ones first. A row shows the unit, its description and its
// state; Start, Stop and Restart sit at its end (a system service asks through polkit).
FocusScope {
    id: root

    property string filter: ""
    readonly property var items: {
        const q = filter.trim().toLowerCase();
        return TaskManager.services.filter(s => q === "" || s.unit.toLowerCase().includes(q) || s.description.toLowerCase().includes(q))
            .sort((a, b) => (a.active === "active" ? 0 : 1) - (b.active === "active" ? 0 : 1) || a.unit.localeCompare(b.unit));
    }
    readonly property string subtitle: I18n.tr("%1 running", TaskManager.services.filter(s => s.active === "active").length) + " · " + I18n.trn("%1 service", "%1 services", TaskManager.services.length)
    readonly property Component tool: SegmentedButtons {
        width: Tokens.taskmanColWide * 2
        label: I18n.tr("Services of")
        options: [{ value: "user", label: I18n.tr("User") }, { value: "system", label: I18n.tr("System") }]
        current: TaskManager.serviceScope
        onSelected: v => TaskManager.serviceScope = v
    }

    ListView {
        id: list
        anchors.fill: parent
        anchors.leftMargin: Tokens.appPagePadding
        anchors.rightMargin: Tokens.appPagePadding
        clip: true
        spacing: Tokens.spaceHalf
        bottomMargin: Tokens.appPagePadding
        boundsBehavior: Flickable.StopAtBounds
        model: root.items
        Accessible.role: Accessible.List
        Accessible.name: I18n.tr("Services")
        delegate: Rectangle {
            id: row
            required property var modelData
            required property int index
            readonly property bool running: modelData.active === "active"
            readonly property bool failed: modelData.active === "failed"
            width: list.width
            height: Math.max(Tokens.taskmanRow, info.height + Tokens.space3 * 2)
            radius: index === 0 ? Tokens.radiusCard : Tokens.radiusSm
            color: Colors.surfaceContainer
            Accessible.role: Accessible.ListItem
            Accessible.name: modelData.unit + ", " + modelData.active
            Rectangle {
                id: dot
                x: Tokens.space4
                anchors.verticalCenter: parent.verticalCenter
                width: Tokens.space2
                height: width
                radius: Tokens.pill(width)
                color: row.failed ? Colors.error : row.running ? Colors.primary : Colors.outlineVariant
            }
            Column {
                id: info
                anchors.left: dot.right
                anchors.leftMargin: Tokens.space3
                anchors.verticalCenter: parent.verticalCenter
                width: parent.width - x - stateLabel.width - actions.width - Tokens.space4 * 3
                StyledText {
                    width: parent.width
                    elide: Text.ElideRight
                    style: "monoMd"
                    color: Colors.on.surface
                    text: row.modelData.unit
                }
                StyledText {
                    width: parent.width
                    elide: Text.ElideRight
                    style: "bodySm"
                    color: Colors.on.surfaceVariant
                    text: row.modelData.description
                }
            }
            StyledText {
                id: stateLabel
                anchors.right: actions.left
                anchors.rightMargin: Tokens.space4
                anchors.verticalCenter: parent.verticalCenter
                width: Tokens.taskmanColWide
                horizontalAlignment: Text.AlignRight
                style: "labelLg"
                color: row.failed ? Colors.error : row.running ? Colors.primary : Colors.on.surfaceVariant
                text: row.modelData.active + " · " + row.modelData.sub
            }
            Row {
                id: actions
                anchors.right: parent.right
                anchors.rightMargin: Tokens.space3
                anchors.verticalCenter: parent.verticalCenter
                spacing: Tokens.space1
                ToneButton {
                    icon: row.running ? "stop" : "play_arrow"
                    label: (row.running ? I18n.tr("Stop ") : I18n.tr("Start ")) + row.modelData.unit
                    tone: row.running ? "error" : "primary"
                    onClicked: TaskManager.service(row.modelData.unit, row.running ? "stop" : "start")
                }
                ToneButton {
                    icon: "restart_alt"
                    label: I18n.tr("Restart %1", row.modelData.unit)
                    onClicked: TaskManager.service(row.modelData.unit, "restart")
                }
            }
        }
    }

    EmptyState {
        anchors.centerIn: parent
        visible: root.items.length === 0
        icon: "settings_applications"
        text: TaskManager.services.length === 0 ? I18n.tr("No services") : I18n.tr("No services match")
        tint: "primary"
    }
}
