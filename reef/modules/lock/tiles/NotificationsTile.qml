import QtQuick
import Quickshell
import qs.theme
import qs.services
import qs.components

// The notifications lock widget: "Notifications" and how many, Silent (Do not disturb) and
// Clear, then the latest ones (app icon, summary, app and when), as many as fit. With
// lock.notificationContent off, each shows only its app and "New notification".
LockTile {
    id: root

    readonly property bool content: Config.options.lock.notificationContent
    readonly property real rowH: Tokens.listRowHeight
    readonly property int fits: Math.max(1, Math.floor((innerH - head.height - Tokens.space2) / (rowH + Tokens.spaceHalf)))
    readonly property var shown: Notifications.list.slice(0, fits)

    Accessible.role: Accessible.List
    Accessible.name: Notifications.count === 0 ? I18n.tr("No notifications") : I18n.trn("%1 notification", "%1 notifications", Notifications.count)

    // Times only while it shows.
    property real now: Date.now()
    Timer {
        running: root.live && Notifications.count > 0
        interval: 60000
        repeat: true
        onTriggered: root.now = Date.now()
    }

    Item {
        id: head
        x: root.pad
        y: root.pad - Tokens.space1
        width: root.innerW
        height: Tokens.lockIslandChip
        Row {
            anchors.verticalCenter: parent.verticalCenter
            spacing: Tokens.space2
            StyledText {
                anchors.verticalCenter: parent.verticalCenter
                style: "labelLg"
                text: root.wide ? I18n.tr("Notifications") : I18n.tr("Alerts")
            }
            Rectangle {
                anchors.verticalCenter: parent.verticalCenter
                visible: Notifications.count > 0
                width: Math.max(height, countText.implicitWidth + Tokens.space2)
                height: Tokens.iconSm
                radius: Tokens.pill(height)
                color: Colors.primary
                StyledText {
                    id: countText
                    anchors.centerIn: parent
                    style: "labelSm"
                    color: Colors.on.primary
                    text: Notifications.count
                }
            }
        }
        Row {
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            spacing: Tokens.spaceHalf
            CayButton {
                size: Tokens.lockIslandChip
                iconSize: Tokens.iconSm
                icon: "notifications_off"
                label: Notifications.dnd ? I18n.tr("Turn off Silent") : I18n.tr("Silent")
                selected: Notifications.dnd
                filled: Notifications.dnd
                onClicked: Notifications.setDnd(!Notifications.dnd)
            }
            CayButton {
                visible: Notifications.count > 0
                size: Tokens.lockIslandChip
                iconSize: Tokens.iconSm
                icon: "clear_all"
                label: I18n.tr("Clear notifications")
                filled: false
                onClicked: Notifications.clearAll()
            }
        }
    }

    Column {
        x: root.pad
        y: head.y + head.height + Tokens.space2
        width: root.innerW
        spacing: Tokens.spaceHalf
        Repeater {
            model: root.shown
            Rectangle {
                id: row
                required property var modelData
                readonly property string appIcon: modelData?.appIcon ? Quickshell.iconPath(modelData.appIcon, true) : ""
                width: parent.width
                height: root.rowH
                radius: Tokens.radiusLg
                color: Colors.surfaceContainerHighest

                Rectangle {
                    id: badge
                    x: Tokens.space2
                    anchors.verticalCenter: parent.verticalCenter
                    width: Tokens.iconLg
                    height: width
                    radius: Tokens.pill(width)
                    color: Colors.secondaryContainer
                    Image {
                        anchors.centerIn: parent
                        visible: status === Image.Ready
                        width: Tokens.iconMd
                        height: width
                        sourceSize.width: width
                        sourceSize.height: height
                        source: row.appIcon
                        asynchronous: true
                    }
                    Icon {
                        anchors.centerIn: parent
                        visible: row.appIcon === ""
                        name: "notifications"
                        size: Tokens.iconSm
                        color: Colors.on.secondaryContainer
                    }
                }
                Column {
                    anchors.left: badge.right
                    anchors.leftMargin: Tokens.space2
                    anchors.right: parent.right
                    anchors.rightMargin: Tokens.space2
                    anchors.verticalCenter: parent.verticalCenter
                    StyledText {
                        width: parent.width
                        elide: Text.ElideRight
                        style: "labelLg"
                        text: root.content ? (row.modelData.summary || row.modelData.appName) : (row.modelData.appName || "App")
                    }
                    StyledText {
                        width: parent.width
                        elide: Text.ElideRight
                        style: "bodySm"
                        color: Colors.on.surfaceVariant
                        text: root.content ? (row.modelData.appName || "App") + " · " + Notifications.ago(row.modelData, root.now) : I18n.tr("New notification")
                    }
                }
            }
        }
    }

    Column {
        visible: Notifications.count === 0
        anchors.centerIn: parent
        anchors.verticalCenterOffset: head.height / 2
        spacing: Tokens.space1
        Icon {
            anchors.horizontalCenter: parent.horizontalCenter
            name: "notifications_paused"
            size: Tokens.iconLg
            color: Colors.on.surfaceVariant
        }
        StyledText {
            anchors.horizontalCenter: parent.horizontalCenter
            style: "bodySm"
            color: Colors.on.surfaceVariant
            text: I18n.tr("All caught up")
        }
    }
}
