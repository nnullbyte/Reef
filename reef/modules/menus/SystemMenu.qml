import QtQuick
import qs.theme
import qs.services
import qs.components
import qs.modules

// System quick menu (the System Menu cay): the system's name, then About this computer,
// Settings and Edit home; then Lock, Sleep, Restart, Log out and Power off (in `error`).
// Each acts first and then closes the menu (closing unloads it).
Column {
    id: root

    property real minHeight: 0
    width: Tokens.menuWifiWidth - Tokens.space4 * 2
    spacing: Tokens.space2_5

    readonly property var groups: [
        [
            { icon: "info", title: "About this computer", run: () => Actions.openSettings("about") },
            { icon: "settings", title: "Settings", run: () => Actions.openSettings("") },
            { icon: "edit", title: "Edit home", run: () => Actions.run("editMode") }
        ],
        [
            { icon: "lock", title: "Lock", run: () => Session.lock() },
            { icon: "bedtime", title: "Sleep", run: () => Session.suspend() },
            { icon: "restart_alt", title: "Restart", run: () => Session.reboot() },
            { icon: "logout", title: "Log out", run: () => Session.logout() },
            { icon: "power_settings_new", title: "Power off", danger: true, run: () => Session.poweroff() }
        ]
    ]

    Row {
        spacing: Tokens.space3
        HomeLogo {
            anchors.verticalCenter: parent.verticalCenter
            size: Tokens.iconMd
        }
        StyledText {
            anchors.verticalCenter: parent.verticalCenter
            style: "cardTitle"
            text: OsInfo.name || "Reef"
        }
    }

    Repeater {
        model: root.groups
        Column {
            required property var modelData
            width: root.width
            spacing: Tokens.spaceHalf
            Repeater {
                model: parent.modelData
                ListRow {
                    required property var modelData
                    width: root.width
                    icon: modelData.icon
                    title: modelData.title
                    danger: modelData.danger ?? false
                    Accessible.name: modelData.title
                    onClicked: {
                        const run = modelData.run;
                        PanelState.closeAll();
                        run();
                    }
                }
            }
        }
    }
}
