pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import qs.theme

// The heaviest processes (Dive's Tasks card), by CPU or memory, read with ps every
// stats-refresh only while something holds the list. Force quit sends SIGKILL; the card
// asks first.
Singleton {
    id: root

    property string sort: "cpu"          // cpu | memory
    // [{ pid, name, cpu (percent), mem (KiB) }]
    property var items: []
    readonly property int count: Tokens.diveTasks

    property int _users: 0
    function hold() { _users++; }
    function release() { _users = Math.max(0, _users - 1); }

    Timer {
        running: root._users > 0
        interval: Tokens.statsRefresh
        repeat: true
        triggeredOnStart: true
        onTriggered: if (!ps.running) ps.running = true
    }
    onSortChanged: if (_users > 0 && !ps.running) ps.running = true

    Process {
        id: ps
        command: ["ps", "-eo", "pid=,%cpu=,rss=,comm=", "--sort=" + (root.sort === "memory" ? "-rss" : "-%cpu")]
        stdout: StdioCollector {
            onStreamFinished: {
                const own = Quickshell.processId;
                root.items = text.split("\n").map(l => l.trim().match(/^(\d+)\s+([\d.]+)\s+(\d+)\s+(.+)$/)).filter(m => m && Number(m[1]) !== own && m[4] !== "ps")
                    .slice(0, root.count).map(m => ({ pid: Number(m[1]), cpu: Number(m[2]), mem: Number(m[3]), name: m[4] }));
            }
        }
    }

    function forceQuit(pid) {
        if (pid > 1 && pid !== Quickshell.processId)
            Quickshell.execDetached(["kill", "-KILL", String(pid)]);
        Qt.callLater(() => { if (!ps.running) ps.running = true; });
    }
}
