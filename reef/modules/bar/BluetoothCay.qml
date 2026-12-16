import QtQuick
import qs.theme
import qs.services
import qs.components

// Bluetooth cay: on, off or connected; grows into the Bluetooth menu. Folds away without
// an adapter.
MenuCay {
    id: root
    owner: "bluetooth"
    menu: "bluetooth"
    label: I18n.tr("Bluetooth, %1", BluetoothState.label)
    empty: !BluetoothState.available

    Icon {
        name: !BluetoothState.enabled ? "bluetooth_disabled" : BluetoothState.connected.length > 0 ? "bluetooth_connected" : "bluetooth"
        size: Tokens.iconSm
        color: root.hot ? Colors.on.surface : Colors.on.surfaceVariant
    }
}
