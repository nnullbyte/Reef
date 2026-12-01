import QtQuick
import Quickshell
import qs.theme
import qs.services
import qs.components

// Settings → Bluetooth: the switch, then your paired devices first (a click connects or
// disconnects, the trailing button forgets one), then "Pair new device", which opens the
// pairing view inside this page: it scans while shown and lists the devices nearby (a click
// pairs; a paired device moves up to the list). A button opens the advanced tools.
Column {
    id: root

    spacing: Tokens.settingsGap

    // The pairing view, instead of the list.
    property bool pairing: false
    onPairingChanged: BluetoothState.scan(pairing)
    Component.onDestruction: if (pairing) BluetoothState.scan(false)
    Connections {
        target: BluetoothState
        function onEnabledChanged() {
            if (!BluetoothState.enabled)
                root.pairing = false;
        }
    }

    // ── the list ────────────────────────────────────────────────
    SettingsSection {
        width: parent.width
        visible: !root.pairing

        SwitchRow {
            width: parent.width
            text: "Bluetooth"
            description: !BluetoothState.available ? "No Bluetooth adapter" : BluetoothState.label
            enabled: BluetoothState.available
            checked: BluetoothState.enabled
            onToggled: BluetoothState.toggle()
        }
    }

    SettingsSection {
        width: parent.width
        visible: !root.pairing && BluetoothState.enabled
        title: "Paired devices"

        Repeater {
            model: BluetoothState.enabled ? BluetoothState.paired : []

            Item {
                id: device
                required property var modelData
                width: parent.width
                height: Tokens.listRowHeight

                ListRow {
                    width: parent.width - forget.width - Tokens.space2
                    icon: BluetoothState.icon(device.modelData)
                    title: device.modelData.name || device.modelData.address
                    subtitle: BluetoothState.status(device.modelData)
                    selected: device.modelData.connected
                    trailingIcon: device.modelData.connected ? "check" : ""
                    onClicked: BluetoothState.activate(device.modelData)
                }
                CayButton {
                    id: forget
                    anchors.right: parent.right
                    anchors.verticalCenter: parent.verticalCenter
                    icon: "delete"
                    label: "Forget " + (device.modelData.name || device.modelData.address)
                    filled: false
                    onClicked: BluetoothState.forget(device.modelData)
                }
            }
        }

        StyledText {
            visible: BluetoothState.paired.length === 0
            width: parent.width
            height: Tokens.listRowHeight
            verticalAlignment: Text.AlignVCenter
            style: "bodyMd"
            color: Colors.on.surfaceVariant
            text: "No paired devices yet"
        }

        ListRow {
            width: parent.width
            icon: "add"
            title: "Pair new device"
            trailingIcon: "chevron_right"
            onClicked: root.pairing = true
        }
    }

    // ── pairing ─────────────────────────────────────────────────
    Row {
        visible: root.pairing
        spacing: Tokens.space3

        CayButton {
            anchors.verticalCenter: parent.verticalCenter
            icon: "arrow_back"
            label: "Back to paired devices"
            filled: false
            contentColor: Colors.on.surface
            onClicked: root.pairing = false
        }
        StyledText {
            anchors.verticalCenter: parent.verticalCenter
            style: "settingsSection"
            text: "Pair new device"
            Accessible.role: Accessible.Heading
        }
    }

    SettingsSection {
        width: parent.width
        visible: root.pairing

        StyledText {
            width: parent.width
            style: "bodyMd"
            color: Colors.on.surfaceVariant
            wrapMode: Text.Wrap
            text: "Looking for devices nearby. Put yours in pairing mode."
        }

        Repeater {
            model: root.pairing ? BluetoothState.nearby : []
            ListRow {
                required property var modelData
                width: parent.width
                icon: BluetoothState.icon(modelData)
                title: modelData.name
                subtitle: BluetoothState.status(modelData)
                trailingIcon: "add"
                onClicked: BluetoothState.activate(modelData)
            }
        }
    }

    SettingsSection {
        width: parent.width
        visible: !root.pairing

        MenuButton {
            width: parent.width
            text: "Advanced Bluetooth settings"
            onClicked: Quickshell.execDetached(["sh", "-c", "blueman-manager || $TERMINAL -e bluetoothctl || kitty bluetoothctl || foot bluetoothctl"])
        }
    }
}
