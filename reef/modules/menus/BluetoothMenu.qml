import QtQuick
import Quickshell
import qs.theme
import qs.services
import qs.components
import qs.modules

// Bluetooth quick menu (the Status cay, the control center's Bluetooth tile): the switch,
// your paired devices (connected ones on primary-container; a click connects or
// disconnects) and Bluetooth settings, where new devices are paired. It doesn't scan.
Column {
    id: root

    property bool active: false
    // Stretches a taller menu (minHeight) so the button sits at its bottom.
    property real minHeight: 0
    readonly property real natural: {
        let h = 0, n = 0;
        for (const c of children)
            if (c !== stretch && c.visible) {
                h += c.height;
                n++;
            }
        return h + Math.max(0, n - 1) * spacing;
    }

    width: Tokens.menuWifiWidth - Tokens.space4 * 2
    spacing: Tokens.space2_5

    Row {
        width: parent.width
        spacing: Tokens.space3
        StyledText {
            anchors.verticalCenter: parent.verticalCenter
            width: parent.width - toggle.width - parent.spacing
            style: "cardTitle"
            text: I18n.tr("Bluetooth")
        }
        Switch {
            id: toggle
            visible: BluetoothState.available
            label: I18n.tr("Bluetooth")
            checked: BluetoothState.enabled
            onToggled: BluetoothState.toggle()
        }
    }

    Column {
        width: parent.width
        spacing: Tokens.spaceHalf

        Repeater {
            model: BluetoothState.enabled ? BluetoothState.paired.slice(0, 8) : []
            ListRow {
                required property var modelData
                width: root.width
                icon: BluetoothState.icon(modelData)
                title: modelData.name || modelData.address
                subtitle: BluetoothState.status(modelData)
                selected: modelData.connected
                trailingIcon: modelData.connected ? "check" : ""
                onClicked: BluetoothState.activate(modelData)
            }
        }

        StyledText {
            visible: !BluetoothState.available || !BluetoothState.enabled || BluetoothState.paired.length === 0
            width: parent.width
            height: Tokens.listRowHeight
            horizontalAlignment: Text.AlignHCenter
            verticalAlignment: Text.AlignVCenter
            style: "bodyMd"
            color: Colors.on.surfaceVariant
            text: !BluetoothState.available ? I18n.tr("No Bluetooth adapter") : !BluetoothState.enabled ? I18n.tr("Bluetooth is off") : I18n.tr("No paired devices")
        }
    }

    Item {
        id: stretch
        width: 1
        height: Math.max(0, root.minHeight - root.natural - root.spacing)
        visible: height > 0
    }

    MenuButton {
        width: parent.width
        text: I18n.tr("Bluetooth settings")
        onClicked: {
            // Act first: closing unloads this menu, and its handler with it.
            Actions.openSettings("bluetooth");
            PanelState.closeAll();
        }
    }
}
