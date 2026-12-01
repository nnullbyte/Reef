pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Bluetooth

// The Bluetooth adapter and devices, for the quick toggle, the Bluetooth menu (paired
// devices) and Settings → Bluetooth (paired devices, and pairing new ones).
Singleton {
    id: root

    readonly property var adapter: Bluetooth.defaultAdapter
    readonly property bool available: !!adapter
    readonly property bool enabled: adapter?.enabled ?? false
    readonly property var devices: (adapter?.devices.values ?? []).filter(d => d.paired || d.connected || d.name)
        .sort((a, b) => (b.connected - a.connected) || (b.paired - a.paired) || String(a.name).localeCompare(String(b.name)))
    readonly property var connected: devices.filter(d => d.connected)
    // Yours (connected first), and the ones nearby that could be paired.
    readonly property var paired: devices.filter(d => d.paired || d.connected)
    readonly property var nearby: devices.filter(d => !d.paired && !d.connected && d.name)

    readonly property string label: !available ? "Unavailable"
        : !enabled ? "Off"
        : connected.length === 1 ? connected[0].name
        : connected.length > 1 ? `${connected.length} devices` : "On"

    function setEnabled(on) {
        if (adapter)
            adapter.enabled = on;
    }

    function toggle() {
        setEnabled(!enabled);
    }

    // Look for new devices while the menu is open.
    function scan(on) {
        if (adapter && enabled)
            adapter.discovering = on;
    }

    function activate(device) {
        if (device.connected)
            device.disconnect();
        else if (device.paired)
            device.connect();
        else
            device.pair();
    }

    // Removes a paired device (it must be paired again to connect).
    function forget(device) {
        if (device)
            device.forget();
    }

    // "Connected · 80%", "Pairing…", "Not connected".
    function status(device) {
        if (device.connected) {
            if (!device.batteryAvailable)
                return "Connected";
            const b = device.battery > 1 ? device.battery / 100 : device.battery;
            return `Connected · ${Math.round(b * 100)}%`;
        }
        if (device.pairing)
            return "Pairing…";
        return device.paired ? "Not connected" : "Available";
    }

    function icon(device) {
        const i = device?.icon ?? "";
        if (i.includes("headset"))
            return "headset_mic";
        if (i.includes("headphone") || i.includes("audio-card"))
            return "headphones";
        if (i.includes("speaker"))
            return "speaker";
        if (i.includes("gaming"))
            return "sports_esports";
        if (i.includes("mouse"))
            return "mouse";
        if (i.includes("keyboard"))
            return "keyboard";
        if (i.includes("phone"))
            return "smartphone";
        return "bluetooth";
    }
}
