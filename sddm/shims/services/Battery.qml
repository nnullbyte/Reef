pragma Singleton
import QtQuick
import Quickshell
import qs.theme
import "battery.js" as B
import "files.js" as Files

// The battery on the login screen (sddm/), from sysfs (power_supply/BAT*): no UPower here.
// `present` stays false where the greeter can't read files (files.js).
Singleton {
    id: root

    property bool present: false
    property real level: 0
    property string _status: ""
    readonly property bool charging: _status === "Charging"
    readonly property bool full: _status === "Full"
    readonly property bool unplugged: present && _status === "Discharging"
    readonly property bool powerSaver: false
    readonly property bool powerSaverAvailable: false
    readonly property string percent: `${Math.round(level * 100)}%`
    readonly property bool low: present && !charging && !full && level <= Config.options.battery.lowLevel
    readonly property bool critical: low && level <= Config.options.battery.criticalLevel
    readonly property bool chargingNotice: false
    readonly property string icon: B.icon(present, full, charging, level)
    readonly property string label: present ? `Battery ${percent}${charging ? ", charging" : ""}` : "No battery"
    function usePowerSaver() {}

    property string _dir: ""
    readonly property var _names: ["BAT0", "BAT1", "BAT2", "BATT", "CMB0", "CMB1"]

    function _find(i) {
        if (i >= _names.length)
            return;
        const dir = "/sys/class/power_supply/" + _names[i];
        Files.read(dir + "/capacity", text => {
            if (text.trim() === "")
                return _find(i + 1);
            _dir = dir;
            _apply(text, null);
        });
    }
    function _apply(capacity, status) {
        if (capacity !== null && capacity.trim() !== "") {
            level = Math.max(0, Math.min(1, Number(capacity) / 100));
            present = true;
        }
        if (status !== null)
            _status = status.trim();
    }
    function refresh() {
        if (_dir === "")
            return _find(0);
        Files.read(_dir + "/capacity", t => _apply(t, null));
        Files.read(_dir + "/status", t => _apply(null, t));
    }

    property Timer _timer: Timer {
        running: true
        interval: Tokens.statsRefresh * 10
        repeat: true
        triggeredOnStart: true
        onTriggered: root.refresh()
    }
}
