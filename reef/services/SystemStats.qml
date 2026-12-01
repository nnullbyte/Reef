pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import qs.theme

// CPU load and temperature, memory in use, GPU temperature and load, network speed and how
// full the disk is: for the system home widget, the Spotlight cay's system view and the lock
// screen's widgets.
// It reads every stats-refresh, and only while something shows the numbers: a widget
// calls hold() when it appears and release() when it goes.
//   CPU: the busy share of /proc/stat's first line between two reads.
//   Memory: MemTotal - MemAvailable from /proc/meminfo.
//   CPU temperature: the k10temp/coretemp/zenpower/cpu_thermal hwmon.
//   Network: bytes in and out of every interface but lo (/proc/net/dev) between two reads.
//   Disk: `df` on / every disk-refresh (it changes slowly).
//   GPU: nvidia-smi when installed, otherwise the first amdgpu/i915/xe/nouveau/radeon hwmon
//   (its load from the card's gpu_busy_percent, where the driver has one).
// The files are read in-process (FileView), so a refresh starts no programs. The sensors
// are found once, the first time something holds the stats; nvidia-smi runs as one
// long-lived process that prints a line every stats-refresh (--loop-ms) instead of being
// started again for every reading.
Singleton {
    id: root

    property int _users: 0
    readonly property bool active: _users > 0
    function hold() { _users++; }
    function release() { _users = Math.max(0, _users - 1); }

    property real cpu: 0               // 0..1
    property real memUsed: 0           // KiB
    property real memTotal: 0          // KiB
    readonly property real mem: memTotal > 0 ? memUsed / memTotal : 0
    property real cpuTemp: -1          // °C; -1 = no sensor
    readonly property bool hasCpuTemp: cpuTemp >= 0
    property real gpuTemp: -1          // °C; -1 = no sensor
    readonly property bool hasGpu: gpuTemp >= 0
    property real gpuUsage: -1         // 0..1; -1 = unknown
    readonly property bool hasGpuUsage: gpuUsage >= 0

    readonly property string cpuText: Math.round(cpu * 100) + "%"
    readonly property string memText: (memUsed / 1048576).toFixed(1) + " / " + Math.round(memTotal / 1048576) + "G"
    readonly property string gpuText: Math.round(gpuTemp) + "°C"
    readonly property string cpuTempText: hasCpuTemp ? Math.round(cpuTemp) + "°C" : "–"
    readonly property string memPercentText: Math.round(mem * 100) + "%"
    readonly property string gpuUsageText: hasGpuUsage ? Math.round(gpuUsage * 100) + "%" : "–"

    // Network, bytes per second; the last stats-history readings of each, oldest first.
    property real rxRate: 0
    property real txRate: 0
    property var rxHistory: []
    property var txHistory: []
    // The root file system, bytes.
    property real diskUsed: 0
    property real diskTotal: 0
    readonly property real disk: diskTotal > 0 ? diskUsed / diskTotal : 0

    // "1.2 MB/s"
    function rate(bytes) {
        const units = ["B/s", "KB/s", "MB/s", "GB/s"];
        let v = Math.max(0, bytes), i = 0;
        while (v >= 1000 && i < units.length - 1) {
            v /= 1000;
            i++;
        }
        return (v < 10 && i > 0 ? v.toFixed(1) : Math.round(v)) + " " + units[i];
    }
    // "467 G"
    function size(bytes) {
        const g = bytes / 1e9;
        return g >= 1000 ? (g / 1000).toFixed(1) + " T" : Math.round(g) + " G";
    }

    property var _last: null
    property var _lastNet: null

    function _parseNet(text) {
        let rx = 0, tx = 0;
        for (const line of text.split("\n").slice(2)) {
            const c = line.indexOf(":");
            if (c < 0 || line.slice(0, c).trim() === "lo")
                continue;
            const f = line.slice(c + 1).trim().split(/\s+/).map(Number);
            rx += f[0] || 0;
            tx += f[8] || 0;
        }
        const now = Date.now();
        if (_lastNet && now > _lastNet.at) {
            const dt = (now - _lastNet.at) / 1000;
            rxRate = Math.max(0, (rx - _lastNet.rx) / dt);
            txRate = Math.max(0, (tx - _lastNet.tx) / dt);
            rxHistory = rxHistory.concat([rxRate]).slice(-Tokens.statsHistory);
            txHistory = txHistory.concat([txRate]).slice(-Tokens.statsHistory);
        }
        _lastNet = { rx: rx, tx: tx, at: now };
    }

    function _parseStat(text) {
        const nl = text.indexOf("\n");
        const f = (nl < 0 ? text : text.slice(0, nl)).trim().split(/\s+/);
        if (f[0] !== "cpu")
            return;
        const v = f.slice(1).map(Number);
        const idle = v[3] + (v[4] || 0);
        const total = v.reduce((a, b) => a + b, 0);
        if (_last && total > _last.total)
            cpu = Math.max(0, Math.min(1, 1 - (idle - _last.idle) / (total - _last.total)));
        _last = { idle: idle, total: total };
    }

    function _parseMem(text) {
        let total = -1, available = -1;
        for (const line of text.split("\n")) {
            if (line.startsWith("MemTotal:"))
                total = Number(line.trim().split(/\s+/)[1]);
            else if (line.startsWith("MemAvailable:"))
                available = Number(line.trim().split(/\s+/)[1]);
            if (total >= 0 && available >= 0)
                break;
        }
        if (total >= 0)
            memTotal = total;
        if (available >= 0)
            memUsed = memTotal - available;
    }

    // A sysfs reading in thousandths (°C), or -1.
    function _milli(text) {
        const s = text.trim();
        const n = Number(s);
        return s === "" || isNaN(n) ? -1 : Math.floor(n / 1000);
    }

    // Every stats-refresh while held: each file is read once (FileView, no programs).
    Timer {
        running: root.active && root._found
        interval: Tokens.statsRefresh
        repeat: true
        triggeredOnStart: true
        onTriggered: {
            stat.reload();
            meminfo.reload();
            netdev.reload();
            if (root._cpuTempPath !== "")
                cpuTempFile.reload();
            if (root._gpuTempPath !== "")
                gpuTempFile.reload();
            if (root._gpuBusyPath !== "")
                gpuBusyFile.reload();
        }
    }

    // (A FileView reads its file once when its path is set; after that only reload() reads.)
    FileView {
        id: stat
        path: "/proc/stat"
        printErrors: false
        onLoaded: root._parseStat(text())
    }
    FileView {
        id: netdev
        path: "/proc/net/dev"
        printErrors: false
        onLoaded: root._parseNet(text())
    }
    Timer {
        running: root.active
        interval: Tokens.diskRefresh
        repeat: true
        triggeredOnStart: true
        onTriggered: if (!df.running) df.running = true
    }
    Process {
        id: df
        command: ["df", "-B1", "--output=used,size", "/"]
        stdout: StdioCollector {
            onStreamFinished: {
                const f = (text.trim().split("\n")[1] ?? "").trim().split(/\s+/).map(Number);
                if (f.length === 2 && !isNaN(f[0]) && !isNaN(f[1])) {
                    root.diskUsed = f[0];
                    root.diskTotal = f[1];
                }
            }
        }
    }
    FileView {
        id: meminfo
        path: "/proc/meminfo"
        printErrors: false
        onLoaded: root._parseMem(text())
    }
    FileView {
        id: cpuTempFile
        path: root._cpuTempPath
        printErrors: false
        onLoaded: root.cpuTemp = root._milli(text())
    }
    FileView {
        id: gpuTempFile
        path: root._gpuTempPath
        printErrors: false
        onLoaded: root.gpuTemp = root._milli(text())
    }
    FileView {
        id: gpuBusyFile
        path: root._gpuBusyPath
        printErrors: false
        onLoaded: {
            const s = text().trim(), u = Number(s);
            root.gpuUsage = s === "" || isNaN(u) ? -1 : Math.max(0, Math.min(1, u / 100));
        }
    }

    // ── sensors, found once ─────────────────────────────────────
    // Prints "cpu <temp file>", then "nvidia" or "gpu <temp file> [<busy file>]".
    property bool _found: false
    property bool _nvidia: false
    property string _cpuTempPath: ""
    property string _gpuTempPath: ""
    property string _gpuBusyPath: ""
    onActiveChanged: if (active && !_found && !finder.running) finder.running = true
    Process {
        id: finder
        command: ["sh", "-c", "for d in /sys/class/hwmon/hwmon*; do case $(cat $d/name 2>/dev/null) in k10temp|coretemp|zenpower|cpu_thermal) "
            + "echo \"cpu $d/temp1_input\"; break;; esac; done; "
            + "if command -v nvidia-smi >/dev/null 2>&1; then echo nvidia; "
            + "else for d in /sys/class/hwmon/hwmon*; do case $(cat $d/name 2>/dev/null) in amdgpu|i915|xe|nouveau|radeon) "
            + "b=; [ -r $d/device/gpu_busy_percent ] && b=$d/device/gpu_busy_percent; echo \"gpu $d/temp1_input $b\"; break;; esac; done; fi"]
        stdout: StdioCollector {
            onStreamFinished: {
                for (const line of text.split("\n")) {
                    const f = line.trim().split(/\s+/);
                    if (f[0] === "cpu" && f[1])
                        root._cpuTempPath = f[1];
                    else if (f[0] === "nvidia")
                        root._nvidia = true;
                    else if (f[0] === "gpu" && f[1]) {
                        root._gpuTempPath = f[1];
                        root._gpuBusyPath = f[2] ?? "";
                    }
                }
                root._found = true;
            }
        }
    }

    // nvidia-smi: the first GPU, one "temperature, utilization" line every stats-refresh.
    Process {
        id: nvidia
        running: root.active && root._nvidia
        command: ["nvidia-smi", "-i", "0", "--query-gpu=temperature.gpu,utilization.gpu", "--format=csv,noheader,nounits",
            "--loop-ms=" + Tokens.statsRefresh]
        stdout: SplitParser {
            onRead: line => {
                const f = line.split(",").map(s => s.trim());
                const t = Number(f[0]), u = Number(f[1]);
                root.gpuTemp = f.length > 0 && f[0] !== "" && !isNaN(t) ? t : -1;
                root.gpuUsage = f.length > 1 && f[1] !== "" && !isNaN(u) ? Math.max(0, Math.min(1, u / 100)) : -1;
            }
        }
    }
}
