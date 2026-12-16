pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import qs.theme

// Task Manager (SURFACES.md → Task Manager): what runs, how hard the machine works, what
// starts with the session and the user's services. Everything here reads only while the
// app is open (appOpen), every taskman-refresh.
//
//   Processes: one shell pass reads /proc/stat's first line, every /proc/<pid>/stat,
//     `ps` for the owner and command line and `hyprctl clients -j` for the windows. CPU is
//     the share of the whole machine since the last pass (like Windows' Task Manager, not
//     ps's lifetime average); a process that owns a window is an app, the rest are
//     background processes.
//   Performance: SystemStats (held while open) for CPU, memory, GPU and network, plus
//     /proc/diskstats for disk activity; each keeps taskman-history readings.
//   Startup apps: XDG autostart entries (scripts/autostart.py), switched per user.
//   Services: systemd user or system services (systemctl); starting and stopping a
//     system service asks through polkit (Reef's own dialog).
Singleton {
    id: root

    // ── the app ──
    property bool appOpen: false
    property string page: "processes"     // processes | performance | startup | services
    readonly property var pages: ["processes", "performance", "startup", "services"]
    function open(p) {
        if (pages.includes(p))
            page = p;
        appOpen = true;
    }
    function close() {
        appOpen = false;
    }
    function toggle() {
        appOpen ? close() : open("");
    }

    onAppOpenChanged: {
        if (appOpen) {
            SystemStats.hold();
            refreshStartup();
            refreshServices();
        } else {
            SystemStats.release();
            _lastTicks = ({});
            _lastTotal = 0;
        }
    }

    // ── processes ──
    // [{ pid, ppid, name, user, state, cpu (0..100 of the machine), mem (bytes), threads,
    //    command, window (title or ""), app (bool) }]
    property var processes: []
    property string sortKey: "cpu"        // name | cpu | mem | pid | user
    property bool sortDescending: true
    function sortBy(key) {
        if (sortKey === key)
            sortDescending = !sortDescending;
        else {
            sortKey = key;
            sortDescending = key !== "name" && key !== "user";
        }
    }
    readonly property int processCount: processes.length
    readonly property int threadCount: processes.reduce((n, p) => n + p.threads, 0)
    property real uptime: 0               // seconds
    property int _pageSize: 4096
    property var _lastTicks: ({})
    property real _lastTotal: 0

    function sorted(list) {
        const k = sortKey, d = sortDescending ? -1 : 1;
        return list.slice().sort((a, b) => {
            const x = a[k], y = b[k];
            const c = typeof x === "string" ? x.localeCompare(y) : x - y;
            return c !== 0 ? c * d : a.pid - b.pid;
        });
    }

    function _parse(text) {
        const parts = text.split("\n@@\n");
        if (parts.length < 5)
            return;
        _pageSize = Number(parts[0].trim()) || 4096;
        uptime = Number((parts[1].trim().split(/\s+/)[0])) || 0;
        const cpuLine = parts[2].split("\n")[0].trim().split(/\s+/).slice(1).map(Number);
        const total = cpuLine.reduce((a, b) => a + b, 0);
        const dt = _lastTotal > 0 ? total - _lastTotal : 0;

        // Owners and command lines: "pid user args…".
        const owners = {};
        for (const l of parts[4].split("\n")) {
            const m = l.trim().match(/^(\d+)\s+(\S+)\s*(.*)$/);
            if (m)
                owners[m[1]] = { user: m[2], command: m[3] };
        }
        // Windows by pid (the first one's title).
        const windows = {};
        try {
            for (const c of JSON.parse(parts[5] ?? "[]"))
                if (c.pid > 0 && !windows[c.pid])
                    windows[c.pid] = c.title || c.class || "";
        } catch (e) {}

        const own = Quickshell.processId, ticks = {}, out = [];
        for (const l of parts[3].split("\n")) {
            const open = l.indexOf("("), close = l.lastIndexOf(")");
            if (open < 0 || close < open)
                continue;
            const pid = Number(l.slice(0, open));
            const f = l.slice(close + 2).split(" ");
            // f[0] state, f[1] ppid, f[11] utime, f[12] stime, f[17] threads, f[21] rss (pages)
            const t = Number(f[11]) + Number(f[12]);
            ticks[pid] = t;
            const prev = _lastTicks[pid];
            const o = owners[pid] ?? { user: "", command: "" };
            const name = l.slice(open + 1, close);
            if (Number(f[1]) === 2 || pid === 2)    // kernel threads
                continue;
            out.push({
                pid: pid,
                ppid: Number(f[1]),
                name: name,
                user: o.user,
                state: f[0],
                cpu: dt > 0 && prev !== undefined ? Math.max(0, (t - prev) / dt * 100) : 0,
                mem: Number(f[21]) * _pageSize,
                threads: Number(f[17]) || 1,
                command: o.command || name,
                window: windows[pid] ?? "",
                app: windows[pid] !== undefined,
                self: pid === own
            });
        }
        _lastTicks = ticks;
        _lastTotal = total;
        processes = out;
        _parseDisks(parts[6] ?? "");
        _sample();
    }

    Process {
        id: procs
        command: ["sh", "-c", "getconf PAGESIZE; echo @@; cat /proc/uptime; echo @@; head -n1 /proc/stat; echo @@; cat /proc/[0-9]*/stat 2>/dev/null; echo @@; ps -eo pid=,user:32=,args=; echo @@; hyprctl clients -j 2>/dev/null || echo '[]'; echo @@; cat /proc/diskstats"]
        stdout: StdioCollector {
            onStreamFinished: root._parse(text)
        }
    }
    Timer {
        running: root.appOpen
        interval: Tokens.taskmanRefresh
        repeat: true
        triggeredOnStart: true
        onTriggered: if (!procs.running) procs.running = true
    }

    // SIGTERM (End task) or SIGKILL (End now). Never Reef itself or pid 1.
    function end(pid, force) {
        if (pid <= 1 || pid === Quickshell.processId)
            return;
        Quickshell.execDetached(["kill", force ? "-KILL" : "-TERM", String(pid)]);
        Qt.callLater(() => { if (!procs.running) procs.running = true; });
    }

    // ── performance ──
    readonly property int historyLength: Tokens.taskmanHistory
    // 0..1 readings, oldest first; net and disk in bytes per second.
    property var history: ({ cpu: [], memory: [], gpu: [], disk: [], netRx: [], netTx: [], diskRead: [], diskWrite: [] })
    property real diskRead: 0     // bytes/s
    property real diskWrite: 0
    property var _lastDisk: null
    function _parseDisks(text) {
        let r = 0, w = 0;
        for (const l of text.split("\n")) {
            const f = l.trim().split(/\s+/);
            if (f.length < 10 || !/^(sd[a-z]+|nvme\d+n\d+|vd[a-z]+|mmcblk\d+|xvd[a-z]+)$/.test(f[2]))
                continue;
            r += Number(f[5]) * 512;
            w += Number(f[9]) * 512;
        }
        const now = Date.now();
        if (_lastDisk && now > _lastDisk.at) {
            const s = (now - _lastDisk.at) / 1000;
            diskRead = Math.max(0, (r - _lastDisk.r) / s);
            diskWrite = Math.max(0, (w - _lastDisk.w) / s);
        }
        _lastDisk = { r: r, w: w, at: now };
    }
    function _sample() {
        const h = {};
        const push = (k, v) => h[k] = (history[k] ?? []).concat([v]).slice(-historyLength);
        push("cpu", SystemStats.cpu);
        push("memory", SystemStats.mem);
        push("gpu", SystemStats.hasGpuUsage ? SystemStats.gpuUsage : 0);
        push("netRx", SystemStats.rxRate);
        push("netTx", SystemStats.txRate);
        push("diskRead", diskRead);
        push("diskWrite", diskWrite);
        // Disk activity: a busy share, scaled to the busiest reading kept.
        const io = h.diskRead.map((v, i) => v + h.diskWrite[i]);
        const top = Math.max(1, ...io);
        h.disk = io.map(v => v / top);
        history = h;
    }

    property string cpuModel: ""
    property int cpuThreads: 0
    FileView {
        path: root.appOpen && root.cpuModel === "" ? "/proc/cpuinfo" : ""
        printErrors: false
        onLoaded: {
            const t = text();
            root.cpuModel = (t.match(/^model name\s*:\s*(.+)$/m)?.[1] ?? "").trim();
            root.cpuThreads = (t.match(/^processor\s*:/gm) ?? []).length;
        }
    }

    function uptimeText(s) {
        const d = Math.floor(s / 86400), h = Math.floor(s % 86400 / 3600), m = Math.floor(s % 3600 / 60);
        return (d > 0 ? I18n.tr("%1 d", d) + " " : "") + I18n.tr("%1 h %2 min", h, m);
    }

    // ── startup apps ──
    // [{ id (file name), name, exec, icon, enabled, system (from /etc/xdg) }]
    property var startup: []
    Process {
        id: startupList
        command: ["python3", Quickshell.shellPath("scripts/autostart.py"), "list"]
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    root.startup = JSON.parse(text);
                } catch (e) {
                    root.startup = [];
                }
            }
        }
    }
    function refreshStartup() {
        if (!startupList.running)
            startupList.running = true;
    }
    function setStartup(id, on) {
        startup = startup.map(s => s.id === id ? Object.assign({}, s, { enabled: on }) : s);
        setter.command = ["python3", Quickshell.shellPath("scripts/autostart.py"), "set", id, on ? "on" : "off"];
        setter.running = true;
    }
    Process {
        id: setter
        onExited: root.refreshStartup()
    }

    // ── services ──
    property string serviceScope: "user"   // user | system
    onServiceScopeChanged: refreshServices()
    // [{ unit, load, active, sub, description }]
    property var services: []
    Process {
        id: serviceList
        command: ["systemctl", root.serviceScope === "user" ? "--user" : "--system", "list-units", "--type=service", "--all", "--no-legend", "--plain", "--no-pager"]
        stdout: StdioCollector {
            onStreamFinished: {
                root.services = text.split("\n").map(l => l.trim().match(/^(\S+)\s+(\S+)\s+(\S+)\s+(\S+)\s*(.*)$/)).filter(m => m)
                    .map(m => ({ unit: m[1], load: m[2], active: m[3], sub: m[4], description: m[5] }));
            }
        }
    }
    function refreshServices() {
        if (!serviceList.running)
            serviceList.running = true;
    }
    // start | stop | restart
    function service(unit, action) {
        serviceAction.command = ["systemctl", serviceScope === "user" ? "--user" : "--system", action, unit];
        serviceAction.running = true;
    }
    Process {
        id: serviceAction
        onExited: root.refreshServices()
    }
    Timer {
        running: root.appOpen && root.page === "services"
        interval: Tokens.taskmanRefresh * 4
        repeat: true
        onTriggered: root.refreshServices()
    }

    // "512 MB", "1.4 GB": byte sizes the way the app shows them.
    function bytes(n) {
        const units = ["B", "KB", "MB", "GB", "TB"];
        let v = Math.max(0, n), i = 0;
        while (v >= 1024 && i < units.length - 1) {
            v /= 1024;
            i++;
        }
        return (v < 10 && i > 1 ? v.toFixed(1) : Math.round(v)) + " " + units[i];
    }
    function rate(n) {
        return SystemStats.rate(n);
    }
}
