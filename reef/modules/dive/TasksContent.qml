import QtQuick
import qs.theme
import qs.services
import qs.components

// Dive's Tasks card: the heaviest processes by CPU or memory; Force quit asks first.
Column {
    id: root
    property bool live: false
    width: parent?.width ?? 0
    spacing: Tokens.space2

    onLiveChanged: live ? Tasks.hold() : Tasks.release()
    Component.onDestruction: if (live) Tasks.release()

    property var confirm: null           // the task Force quit is asking about

    SegmentedButtons {
        width: parent.width
        label: I18n.tr("Sort tasks by")
        options: [{ value: "cpu", label: I18n.tr("CPU") }, { value: "memory", label: I18n.tr("Memory") }]
        current: Tasks.sort
        onSelected: v => Tasks.sort = v
    }

    // Asking first.
    Rectangle {
        visible: !!root.confirm
        width: parent.width
        height: ask.implicitHeight + Tokens.space3 * 2
        radius: Tokens.radiusLg
        color: Colors.errorContainer
        Column {
            id: ask
            x: Tokens.space3
            y: Tokens.space3
            width: parent.width - Tokens.space3 * 2
            spacing: Tokens.space2
            StyledText {
                width: parent.width
                wrapMode: Text.Wrap
                style: "bodySm"
                color: Colors.on.errorContainer
                text: I18n.tr("Force quit %1? Unsaved work in it is lost.", root.confirm?.name ?? "")
            }
            Row {
                spacing: Tokens.space2
                ToneButton {
                    text: I18n.tr("Cancel")
                    neutralColor: Colors.surfaceContainerLow
                    onClicked: root.confirm = null
                }
                ToneButton {
                    text: I18n.tr("Force quit")
                    tone: "accent"
                    onClicked: {
                        Tasks.forceQuit(root.confirm.pid);
                        root.confirm = null;
                    }
                }
            }
        }
    }

    Repeater {
        model: Tasks.items
        Row {
            id: task
            required property var modelData
            width: root.width
            spacing: Tokens.space2
            StyledText {
                anchors.verticalCenter: parent.verticalCenter
                width: parent.width - value.width - quit.width - parent.spacing * 2
                elide: Text.ElideRight
                style: "bodySm"
                text: task.modelData.name
            }
            StyledText {
                id: value
                anchors.verticalCenter: parent.verticalCenter
                width: Tokens.diveStatValue
                horizontalAlignment: Text.AlignRight
                style: "monoSm"
                color: Colors.on.surfaceVariant
                text: Tasks.sort === "memory" ? (task.modelData.mem / 1048576).toFixed(1) + " GB" : task.modelData.cpu.toFixed(0) + "%"
            }
            CayButton {
                id: quit
                anchors.verticalCenter: parent.verticalCenter
                icon: "dangerous"
                iconSize: Tokens.iconSm
                label: I18n.tr("Force quit %1", task.modelData.name)
                onClicked: root.confirm = task.modelData
            }
        }
    }
}
