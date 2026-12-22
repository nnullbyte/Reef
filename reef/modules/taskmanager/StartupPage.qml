import QtQuick
import qs.theme
import qs.services
import qs.components

// Task Manager → Startup apps: the session's XDG autostart entries, on or off (the switch
// writes the user's own copy; system files are never touched), with what each runs.
FocusScope {
    id: root

    property string filter: ""
    readonly property var items: {
        const q = filter.trim().toLowerCase();
        return TaskManager.startup.filter(s => q === "" || s.name.toLowerCase().includes(q) || s.exec.toLowerCase().includes(q));
    }
    readonly property string subtitle: I18n.tr("%1 of %2 start with the session", TaskManager.startup.filter(s => s.enabled).length, TaskManager.startup.length)
    readonly property Component tool: ToneButton {
        icon: "refresh"
        label: I18n.tr("Refresh")
        onClicked: TaskManager.refreshStartup()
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
        Accessible.name: I18n.tr("Startup apps")
        delegate: Rectangle {
            id: row
            required property var modelData
            required property int index
            width: list.width
            height: Math.max(Tokens.taskmanRow, info.height + Tokens.space3 * 2)
            radius: index === 0 ? Tokens.radiusCard : Tokens.radiusSm
            color: Colors.surfaceContainer
            Accessible.role: Accessible.ListItem
            Accessible.name: modelData.name + (modelData.enabled ? ", " + I18n.tr("on") : ", " + I18n.tr("off"))
            Column {
                id: info
                x: Tokens.space4
                anchors.verticalCenter: parent.verticalCenter
                width: parent.width - x - sw.width - Tokens.space4 * 2
                StyledText {
                    width: parent.width
                    elide: Text.ElideRight
                    style: "bodyLg"
                    color: Colors.on.surface
                    text: row.modelData.name
                }
                StyledText {
                    width: parent.width
                    elide: Text.ElideMiddle
                    style: "monoSm"
                    color: Colors.on.surfaceVariant
                    text: row.modelData.exec + (row.modelData.system ? "  ·  system" : "")
                }
            }
            Switch {
                id: sw
                anchors.right: parent.right
                anchors.rightMargin: Tokens.space4
                anchors.verticalCenter: parent.verticalCenter
                checked: row.modelData.enabled
                label: row.modelData.name
                onToggled: TaskManager.setStartup(row.modelData.id, !row.modelData.enabled)
            }
        }
    }

    EmptyState {
        anchors.centerIn: parent
        visible: root.items.length === 0
        icon: "rocket_launch"
        text: TaskManager.startup.length === 0 ? I18n.tr("No startup apps") : I18n.tr("No startup apps match")
        tint: "primary"
    }
}
