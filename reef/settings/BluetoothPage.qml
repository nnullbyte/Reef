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
            text: I18n.tr("Bluetooth")
            description: !BluetoothState.available ? I18n.tr("No Bluetooth adapter") : BluetoothState.label
            enabled: BluetoothState.available
            checked: BluetoothState.enabled
            onToggled: BluetoothState.toggle()
        }
    }

    SettingsSection {
        width: parent.width
        visible: !root.pairing && BluetoothState.enabled
        title: I18n.tr("Paired devices")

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
                    label: I18n.tr("Forget %1", device.modelData.name || device.modelData.address)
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
            text: I18n.tr("No paired devices yet")
        }

        ListRow {
            width: parent.width
            icon: "add"
            title: I18n.tr("Pair new device")
            trailingIcon: "chevron_right"
            onClicked: root.pairing = true
        }
    }

    // ── the pairing agent's question ────────────────────────────
    // A device being paired asks to compare a code, for a PIN or passkey, or shows one to
    // type on it (BluetoothState's agent).
    readonly property var request: BluetoothState.request
    readonly property string requestName: request?.device?.name ?? "the device"
    SettingsSection {
        width: parent.width
        visible: root.request !== null
        title: I18n.tr("Pairing with %1", root.requestName)

        StyledText {
            width: parent.width
            style: "bodyMd"
            color: Colors.on.surface
            wrapMode: Text.Wrap
            text: {
                const r = root.request;
                if (!r)
                    return "";
                return r.kind === "confirm" ? I18n.tr("Does %1 show this code?", root.requestName)
                    : r.kind === "accept" ? I18n.tr("Pair with %1?", root.requestName)
                    : r.kind === "display" ? I18n.tr("Type this code on %1, then press Enter on it.", root.requestName)
                    : r.kind === "pin" ? I18n.tr("PIN for %1", root.requestName)
                    : I18n.tr("Passkey for %1", root.requestName);
            }
        }
        StyledText {
            visible: ["confirm", "display"].includes(root.request?.kind ?? "")
            style: "numeralLg"
            color: Colors.primary
            text: root.request?.code ?? ""
            Accessible.name: "Code " + (root.request?.code ?? "").split("").join(" ")
        }
        TextFieldRow {
            id: codeField
            width: parent.width
            visible: ["pin", "passkey"].includes(root.request?.kind ?? "")
            text: root.request?.kind === "pin" ? "PIN" : I18n.tr("Passkey")
            placeholder: root.request?.kind === "pin" ? "0000" : "123456"
            property string typed: ""
            onEdited: v => typed = v
        }
        Row {
            spacing: Tokens.space2
            PillButton {
                height: Tokens.settingsButtonHeight
                neutralColor: Colors.surfaceContainerHighest
                text: root.request?.kind === "display" ? I18n.tr("Cancel pairing") : I18n.tr("Cancel")
                onClicked: BluetoothState.answer(false)
            }
            PillButton {
                visible: root.request?.kind !== "display"
                height: Tokens.settingsButtonHeight
                accent: true
                text: I18n.tr("Pair")
                onClicked: BluetoothState.answer(["pin", "passkey"].includes(root.request?.kind) ? codeField.typed.trim() : true)
            }
        }
    }

    // ── pairing ─────────────────────────────────────────────────
    Row {
        visible: root.pairing
        spacing: Tokens.space3

        CayButton {
            anchors.verticalCenter: parent.verticalCenter
            icon: "arrow_back"
            label: I18n.tr("Back to paired devices")
            filled: false
            contentColor: Colors.on.surface
            onClicked: root.pairing = false
        }
        StyledText {
            anchors.verticalCenter: parent.verticalCenter
            style: "settingsSection"
            text: I18n.tr("Pair new device")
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
            text: I18n.tr("Looking for devices nearby. Put yours in pairing mode.")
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
            text: I18n.tr("Advanced Bluetooth settings")
            onClicked: Quickshell.execDetached(["sh", "-c", "blueman-manager || $TERMINAL -e bluetoothctl || kitty bluetoothctl || foot bluetoothctl"])
        }
    }
}
