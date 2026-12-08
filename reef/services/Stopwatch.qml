pragma Singleton
import QtQuick
import Quickshell

// A stopwatch with laps: the Island's stopwatch activity and Clock → Stopwatch. Clock saves
// it (saved() / restore()) so it carries on across a shell restart.
Singleton {
    id: root

    property bool running: false
    readonly property bool active: running || elapsed > 0
    property real elapsed: 0          // seconds
    property var laps: []             // lap split times, seconds since start
    readonly property string text: format(elapsed)

    property real _startedAt: 0
    property real _base: 0

    function start() {
        if (running)
            return;
        _base = elapsed;
        _startedAt = Date.now();
        running = true;
    }

    function pause() {
        if (!running)
            return;
        _tick();
        running = false;
    }

    function toggle() {
        running ? pause() : start();
    }

    function lap() {
        if (running) {
            _tick();
            laps = laps.concat([elapsed]);
        }
    }

    function reset() {
        running = false;
        elapsed = 0;
        laps = [];
    }

    // The time right now, between ticks (Clock's stopwatch draws faster than it ticks).
    function elapsedNow() {
        return running ? _base + (Date.now() - _startedAt) / 1000 : elapsed;
    }
    // "02:14.37" (hundredths; "1:02:14.37" past an hour), for Clock → Stopwatch.
    function formatPrecise(seconds) {
        const s = Math.max(0, seconds);
        const h = Math.floor(s / 3600), m = Math.floor((s % 3600) / 60), r = Math.floor(s % 60);
        const c = Math.floor((s % 1) * 100);
        const pad = n => (n < 10 ? "0" : "") + n;
        return (h > 0 ? h + ":" : "") + `${pad(m)}:${pad(r)}.${pad(c)}`;
    }

    function saved() {
        return { running: running, startedAt: _startedAt, base: _base, elapsed: elapsedNow(), laps: laps };
    }
    function restore(s) {
        if (!s)
            return;
        laps = s.laps ?? [];
        _base = s.base ?? 0;
        _startedAt = s.startedAt ?? 0;
        elapsed = s.elapsed ?? 0;
        running = !!s.running;
        if (running)
            _tick();
    }

    // "01:23.4" under an hour, "1:02:03" after
    function format(seconds) {
        const s = Math.max(0, seconds);
        const h = Math.floor(s / 3600), m = Math.floor((s % 3600) / 60), r = s % 60;
        const pad = n => (n < 10 ? "0" : "") + n;
        if (h > 0)
            return `${h}:${pad(m)}:${pad(Math.floor(r))}`;
        return `${pad(m)}:${pad(Math.floor(r))}.${Math.floor((r % 1) * 10)}`;
    }

    function _tick() {
        elapsed = _base + (Date.now() - _startedAt) / 1000;
    }

    Timer {
        running: root.running
        interval: 100
        repeat: true
        onTriggered: root._tick()
    }
}
