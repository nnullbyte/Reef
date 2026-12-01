pragma Singleton
import QtQuick
import Quickshell
import qs.theme
import "stats.js" as S
import "files.js" as Files

// CPU, memory, temperature and network on the login screen (sddm/): the same files as on the
// desktop (stats.js), read with files.js every stats-refresh while something holds them.
// No df or GPU tools here: storage is the reading Reef last exported; the GPU stays unknown.
Singleton {
    id: root

    property int _users: 0
    readonly property bool active: _users > 0
    function hold() { _users++; }
    function release() { _users = Math.max(0, _users - 1); }

    property real cpu: 0
    property real memUsed: 0
    property real memTotal: 0
    readonly property real mem: memTotal > 0 ? memUsed / memTotal : 0
    property real cpuTemp: -1
    readonly property bool hasCpuTemp: cpuTemp >= 0
    readonly property real gpuTemp: -1
    readonly property bool hasGpu: false
    readonly property real gpuUsage: -1
    readonly property bool hasGpuUsage: false
    readonly property string cpuText: Math.round(cpu * 100) + "%"
    readonly property string memText: (memUsed / 1048576).toFixed(1) + " / " + Math.round(memTotal / 1048576) + "G"
    readonly property string gpuText: "–"
    readonly property string cpuTempText: hasCpuTemp ? Math.round(cpuTemp) + "°C" : "–"
    readonly property string memPercentText: Math.round(mem * 100) + "%"
    readonly property string gpuUsageText: "–"
    property real rxRate: 0
    property real txRate: 0
    property var rxHistory: []
    property var txHistory: []
    // How full / was when Reef last wrote theme.conf.user ("used:size"; no df here).
    readonly property var _disk: String(typeof config === "undefined" ? "" : config.disk ?? "").split(":").map(Number)
    readonly property real diskUsed: _disk.length === 2 && !isNaN(_disk[0]) ? _disk[0] : 0
    readonly property real diskTotal: _disk.length === 2 && !isNaN(_disk[1]) ? _disk[1] : 0
    readonly property real disk: diskTotal > 0 ? diskUsed / diskTotal : 0

    function rate(bytes) {
        return S.rate(bytes);
    }
    function size(bytes) {
        return S.size(bytes);
    }

    property var _last: null
    property var _lastNet: null
    property string _tempPath: ""
    property int _probe: 0
    readonly property int _probes: 16        // hwmon0 … hwmon15

    // The CPU's hwmon (k10temp, coretemp, zenpower, cpu_thermal), looked for once.
    function _findTemp() {
        if (_probe >= _probes)
            return;
        const dir = "/sys/class/hwmon/hwmon" + _probe++;
        Files.read(dir + "/name", text => {
            if (["k10temp", "coretemp", "zenpower", "cpu_thermal"].includes(text.trim()))
                _tempPath = dir + "/temp1_input";
            else if (text !== "")
                _findTemp();
        });
    }

    function refresh() {
        Files.read("/proc/stat", text => {
            const now = S.stat(text);
            const l = S.load(_last, now);
            if (l >= 0)
                cpu = l;
            if (now)
                _last = now;
        });
        Files.read("/proc/meminfo", text => {
            const m = S.mem(text);
            if (m.total >= 0)
                memTotal = m.total;
            if (m.available >= 0)
                memUsed = memTotal - m.available;
        });
        Files.read("/proc/net/dev", text => {
            if (text === "")
                return;
            const n = S.net(text), now = Date.now();
            if (_lastNet && now > _lastNet.at) {
                const dt = (now - _lastNet.at) / 1000;
                rxRate = Math.max(0, (n.rx - _lastNet.rx) / dt);
                txRate = Math.max(0, (n.tx - _lastNet.tx) / dt);
                rxHistory = rxHistory.concat([rxRate]).slice(-Tokens.statsHistory);
                txHistory = txHistory.concat([txRate]).slice(-Tokens.statsHistory);
            }
            _lastNet = { rx: n.rx, tx: n.tx, at: now };
        });
        if (_tempPath !== "")
            Files.read(_tempPath, text => cpuTemp = S.milli(text));
    }

    onActiveChanged: if (active && _probe === 0) _findTemp()
    property Timer _timer: Timer {
        running: root.active
        interval: Tokens.statsRefresh
        repeat: true
        triggeredOnStart: true
        onTriggered: root.refresh()
    }
}
