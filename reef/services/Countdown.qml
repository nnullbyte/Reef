pragma Singleton
import QtQuick
import Quickshell

// Timers (SURFACES.md → Clock → Timers): several at once, each { id, name, total (s),
// state: running | paused | done, endsAt (ms, running), left (s, paused) }. Clock saves
// them in its state file and rings the finished ones.
//
// The single-timer API (active, paused, label, text, progress, start, toggle, cancel…)
// speaks for `current`, the soonest running one (else the first paused): the Island's timer
// activity, the Pearl, Dive's Timer card and `reef timer` use it.
//
//   Countdown.start(300, "Tea")        a new timer; returns its id
//   Countdown.pauseTimer(id) / resumeTimer(id) / addMinute(id) / reset(id) / remove(id)
Singleton {
    id: root

    property var timers: []
    // Ticks while one runs, for the bindings that show time left.
    property real now: Date.now()

    signal finished(string id)

    // ── the one the Island shows ──
    readonly property var current: {
        const running = timers.filter(t => t.state === "running").sort((a, b) => a.endsAt - b.endsAt);
        return running[0] ?? timers.find(t => t.state === "paused") ?? null;
    }
    readonly property bool active: current !== null
    readonly property bool paused: current?.state === "paused"
    readonly property real total: current?.total ?? 0
    readonly property real remaining: current ? remainingOf(current) : 0
    readonly property string label: current?.name ?? I18n.tr("Timer")
    readonly property real progress: total > 0 ? 1 - remaining / total : 0
    readonly property string text: format(remaining)
    // Running or paused ones (the Island's badge counts the others).
    readonly property int count: timers.filter(t => t.state !== "done").length
    readonly property int runningCount: timers.filter(t => t.state === "running").length

    function remainingOf(t) {
        if (!t)
            return 0;
        if (t.state === "running")
            return Math.max(0, (t.endsAt - now) / 1000);
        return t.state === "paused" ? t.left : 0;
    }
    function find(id) {
        return timers.find(t => t.id === id) ?? null;
    }

    function start(seconds, name) {
        if (!(seconds > 0))
            return "";
        const id = "t" + Date.now().toString(36) + Math.floor(Math.random() * 1296).toString(36);
        now = Date.now();
        timers = timers.concat([{ id: id, name: name || "Timer", total: seconds, state: "running", endsAt: now + seconds * 1000, left: seconds }]);
        return id;
    }
    function _set(id, patch) {
        timers = timers.map(t => t.id === id ? Object.assign({}, t, patch) : t);
    }
    function pauseTimer(id) {
        const t = find(id);
        if (t?.state === "running")
            _set(id, { state: "paused", left: remainingOf(t) });
    }
    function resumeTimer(id) {
        const t = find(id);
        if (t?.state === "paused") {
            now = Date.now();
            _set(id, { state: "running", endsAt: now + t.left * 1000 });
        }
    }
    function toggleTimer(id) {
        find(id)?.state === "running" ? pauseTimer(id) : resumeTimer(id);
    }
    // +1 min: a done timer runs again for a minute.
    function addMinute(id) {
        const t = find(id);
        if (!t)
            return;
        now = Date.now();
        if (t.state === "running")
            _set(id, { endsAt: t.endsAt + 60000, total: t.total + 60 });
        else if (t.state === "paused")
            _set(id, { left: t.left + 60, total: t.total + 60 });
        else
            _set(id, { state: "running", endsAt: now + 60000, total: 60 });
    }
    // Back to its full length, paused.
    function reset(id) {
        const t = find(id);
        if (t)
            _set(id, { state: "paused", left: t.total });
    }
    function rename(id, name) {
        _set(id, { name: String(name).trim() || "Timer" });
    }
    function remove(id) {
        timers = timers.filter(t => t.id !== id);
    }
    // Saved timers, from Clock's state file: the ones that ended meanwhile come back done.
    function restore(list) {
        now = Date.now();
        const ended = [];
        timers = (list ?? []).filter(t => t && t.id && t.total > 0).map(t => {
            if (t.state === "running" && t.endsAt <= now) {
                ended.push(t);
                return Object.assign({}, t, { state: "done" });
            }
            return t;
        });
        return ended;
    }

    // ── the current one (the Island, the Pearl, Dive, IPC) ──
    function pause() {
        if (current)
            pauseTimer(current.id);
    }
    function resume() {
        if (current)
            resumeTimer(current.id);
    }
    function toggle() {
        if (current)
            toggleTimer(current.id);
    }
    function cancel() {
        if (current)
            remove(current.id);
    }

    // "5m", "90s", "1h30m", "4:12", "300" → seconds (0 if unreadable)
    function parse(input) {
        const s = String(input).trim().toLowerCase();
        if (/^\d+(:\d{1,2}){1,2}$/.test(s))
            return s.split(":").reduce((acc, p) => acc * 60 + Number(p), 0);
        if (/^\d+(\.\d+)?$/.test(s))
            return Number(s);
        // (QML's JS engine has no String.matchAll)
        const re = /(\d+(?:\.\d+)?)\s*(h|m|s)/g;
        let total = 0, matched = false, m;
        while ((m = re.exec(s)) !== null) {
            total += Number(m[1]) * ({ h: 3600, m: 60, s: 1 })[m[2]];
            matched = true;
        }
        return matched ? total : 0;
    }

    function format(seconds) {
        const s = Math.max(0, Math.ceil(seconds));
        const h = Math.floor(s / 3600), m = Math.floor((s % 3600) / 60), r = s % 60;
        const pad = n => (n < 10 ? "0" : "") + n;
        return h > 0 ? `${h}:${pad(m)}:${pad(r)}` : `${pad(m)}:${pad(r)}`;
    }

    function _tick() {
        now = Date.now();
        const ended = timers.filter(t => t.state === "running" && t.endsAt <= now);
        if (ended.length === 0)
            return;
        timers = timers.map(t => ended.includes(t) ? Object.assign({}, t, { state: "done", left: 0 }) : t);
        for (const t of ended)
            finished(t.id);
    }

    Timer {
        running: root.runningCount > 0
        interval: 200
        repeat: true
        triggeredOnStart: true
        onTriggered: root._tick()
    }
}
