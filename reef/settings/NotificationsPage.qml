import QtQuick
import Quickshell
import Quickshell.Hyprland
import qs.theme
import qs.services
import qs.components
import qs.modules
import qs.modules.bar
import qs.modules.controlcenter

// Settings → Notifications: Do not disturb, the volume and brightness OSD, and toasts.
Column {
    id: root

    spacing: Tokens.settingsGap

    readonly property var bar: Config.options.bar
    readonly property var island: Config.options.island

    // A pill that is on or off, for picking several of a list (Sonar metrics, Lagoon tiles).
    component PickChip: Item {
        id: pick
        property string text: ""
        property string icon: ""
        property bool on: false
        property bool canTurnOn: true
        signal toggled
        width: pickRow.implicitWidth + Tokens.space3 * 2
        height: Tokens.chipHeight
        opacity: on || canTurnOn ? 1 : 0.5
        activeFocusOnTab: true
        Accessible.role: Accessible.CheckBox
        Accessible.checked: on
        Accessible.name: text
        Keys.onReturnPressed: if (on || canTurnOn) toggled()
        Keys.onSpacePressed: if (on || canTurnOn) toggled()
        Rectangle {
            anchors.fill: parent
            radius: Tokens.pill(height)
            color: pick.on ? Colors.secondaryContainer : pickMouse.containsMouse ? Qt.tint(Colors.surfaceContainerHighest, Qt.alpha(Colors.on.surface, Tokens.stateHoverOpacity)) : Colors.surfaceContainerHighest
            border.width: pick.activeFocus ? 2 : 0
            border.color: Colors.primary
            Behavior on color { ColorAnimation { duration: Motion.duration(Motion.effectsFast) } }
        }
        Row {
            id: pickRow
            anchors.centerIn: parent
            spacing: Tokens.space1
            Icon {
                anchors.verticalCenter: parent.verticalCenter
                name: pick.on ? "check" : pick.icon
                size: Tokens.iconXs
                color: pick.on ? Colors.on.secondaryContainer : Colors.on.surfaceVariant
            }
            StyledText {
                anchors.verticalCenter: parent.verticalCenter
                style: "chipLabel"
                color: pick.on ? Colors.on.secondaryContainer : Colors.on.surface
                text: pick.text
            }
        }
        MouseArea {
            id: pickMouse
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: pick.on || pick.canTurnOn ? Qt.PointingHandCursor : Qt.ArrowCursor
            onClicked: if (pick.on || pick.canTurnOn) pick.toggled()
        }
    }
    function toggleIn(list, id, max) {
        const l = Array.from(list);
        const i = l.indexOf(id);
        if (i >= 0)
            l.splice(i, 1);
        else if (l.length < max)
            l.push(id);
        return l;
    }







    SettingsSection {
        width: parent.width
        title: I18n.tr("Notifications")
        SwitchRow {
            width: parent.width
            text: I18n.tr("Do not disturb")
            checked: Notifications.dnd
            onToggled: Notifications.setDnd(!Notifications.dnd)
        }
        SwitchRow {
            width: parent.width
            text: I18n.tr("Volume and brightness OSD")
            checked: Config.options.osd.enabled
            onToggled: Config.options.osd.enabled = !checked
        }
        SwitchRow {
            width: parent.width
            text: I18n.tr("Toasts")
            checked: Config.options.toasts.enabled
            onToggled: Config.options.toasts.enabled = !checked
        }
    }

    // Apps muted from a notification's menu: they still reach the control center.
    SettingsSection {
        width: parent.width
        visible: Notifications.mutedApps.length > 0
        title: I18n.tr("Muted apps")
        Repeater {
            model: Notifications.mutedApps
            Item {
                required property string modelData
                width: parent.width
                height: Tokens.settingsButtonHeight
                StyledText {
                    anchors.verticalCenter: parent.verticalCenter
                    width: parent.width - unmute.width - Tokens.space3
                    style: "rowLabel"
                    elide: Text.ElideRight
                    text: modelData + ((Config.options.notifications.muted[modelData] ?? 0) > 0 ? " · until tomorrow" : "")
                }
                PillButton {
                    id: unmute
                    anchors.right: parent.right
                    height: Tokens.settingsButtonHeight
                    neutralColor: Colors.surfaceContainerHighest
                    text: I18n.tr("Unmute")
                    Accessible.name: I18n.tr("Unmute %1", modelData)
                    onClicked: Notifications.unmute(modelData)
                }
            }
        }
    }

}
