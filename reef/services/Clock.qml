pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import qs.theme

// Clock (SURFACES.md → Clock): alarms, the ringing of alarms and finished timers, the world
// clock's cities, and the state file that keeps them, the timers (services/Countdown) and
// the stopwatch (services/Stopwatch) across a shell restart.
//
// Alarms: { id, hour, minute, label, days: [Mon…Sun], on, sound, snooze (min), next (ms) }.
// No days on rings once (then turns itself off). A single Timer waits for the next ring,
// checking at least every minute (Qt's timers stop while the computer sleeps). Alarms
// only ring while the session runs: they don't wake a suspended computer.
//
// Ringing: the Island opens into its Alarm activity; the sound repeats every beat (getting
// louder over alarm-ramp) for the ring length, then an alarm snoozes once by itself and
// stops after the second time with a "Missed alarm" notification. Several at once queue.
//
// State: $XDG_STATE_HOME/reef/clock.json, written atomically shortly after each change.
// What ended while Reef wasn't running (an alarm's ring time, a timer's end) is notified
// when it comes back.
Singleton {
    id: root

    readonly property var options: Config.options.clock
    readonly property string stateHome: Quickshell.env("XDG_STATE_HOME") || (Quickshell.env("HOME") + "/.local/state")
    readonly property string path: stateHome + "/reef/clock.json"

    // ── the app ──
    property bool appOpen: false
    property string page: "alarms"         // alarms | timers | stopwatch | world
    readonly property var pages: ["alarms", "timers", "stopwatch", "world"]
    function open(p) {
        if (pages.includes(p))
            page = p;
        appOpen = true;
    }
    function close() {
        appOpen = false;
        editing = "";
    }
    // The alarm whose editor is open in Clock → Alarms ("" for none).
    property string editing: ""

    // ── alarms ──
    property var alarms: []
    property real now: Date.now()
    readonly property var nextAlarm: {
        now;
        let best = null;
        for (const a of alarms)
            if (a.on && a.next > 0 && (!best || a.next < best.next))
                best = a;
        return best;
    }
    readonly property int alarmsOn: alarms.filter(a => a.on).length
    // "Next alarm in 7 h 19 min" or "No alarms on".
    readonly property string nextText: nextAlarm ? I18n.tr("Next alarm in ") + until(nextAlarm.next) : I18n.tr("No alarms on")

    function until(ms) {
        const min = Math.max(1, Math.round((ms - Date.now()) / 60000));
        const d = Math.floor(min / 1440), h = Math.floor((min % 1440) / 60), m = min % 60;
        return d > 0 ? I18n.tr("%1 d %2 h", d, h) : h > 0 ? (m > 0 ? I18n.tr("%1 h %2 min", h, m) : I18n.tr("%1 h", h)) : I18n.tr("%1 min", m);
    }
    // 07:00 or 7:00 AM, as the bar's clock shows time.
    readonly property bool twelveHour: /a/i.test(Config.options.bar.clockFormat)
    function timeText(hour, minute) {
        const d = new Date(2000, 0, 1, hour, minute);
        return I18n.date(d, twelveHour ? "h:mm AP" : "hh:mm");
    }
    // "Every day", "Weekdays", "Weekends", "Once", else the days ("Mon, Wed").
    // Monday first, as alarms keep their days.
    readonly property var dayNames: [1, 2, 3, 4, 5, 6, 0].map(d => I18n.dayName(d, true))
    function daysText(days) {
        const on = (days ?? []).map((v, i) => v ? i : -1).filter(i => i >= 0);
        if (on.length === 0)
            return I18n.tr("Once");
        if (on.length === 7)
            return I18n.tr("Every day");
        if (on.join() === "0,1,2,3,4")
            return I18n.tr("Weekdays");
        if (on.join() === "5,6")
            return I18n.tr("Weekends");
        return on.map(i => dayNames[i]).join(", ");
    }

    // The next ring after `from` (ms).
    function nextOf(a, from) {
        if (a.snoozedUntil > from)
            return a.snoozedUntil;
        const base = new Date(from);
        const any = (a.days ?? []).some(v => v);
        for (let d = 0; d <= 7; d++) {
            const t = new Date(base.getFullYear(), base.getMonth(), base.getDate() + d, a.hour, a.minute, 0, 0);
            if (t.getTime() <= from)
                continue;
            if (!any || a.days[(t.getDay() + 6) % 7])
                return t.getTime();
        }
        return 0;
    }
    function _plan(list) {
        const t = Date.now();
        return list.map(a => Object.assign({}, a, { next: a.on ? nextOf(a, t) : 0 }));
    }

    function addAlarm(patch) {
        const d = new Date(Date.now() + 3600000);
        const a = Object.assign({
            id: "a" + Date.now().toString(36),
            hour: d.getHours(),
            minute: 0,
            label: "",
            days: [false, false, false, false, false, false, false],
            on: true,
            sound: options.sound,
            snooze: options.snoozeMinutes,
            snoozedUntil: 0,
            autoSnoozed: false
        }, patch ?? {});
        alarms = _plan(alarms.concat([a]));
        return a.id;
    }
    function alarm(id) {
        return alarms.find(a => a.id === id) ?? null;
    }
    function setAlarm(id, patch) {
        // Changing an alarm ends its snooze.
        alarms = _plan(alarms.map(a => a.id === id ? Object.assign({}, a, { snoozedUntil: 0, autoSnoozed: false }, patch) : a));
    }
    function toggleAlarm(id) {
        const a = alarm(id);
        if (a)
            setAlarm(id, { on: !a.on });
    }
    function removeAlarm(id) {
        if (ringing?.kind === "alarm" && ringing.id === id)
            stop();
        alarms = alarms.filter(a => a.id !== id);
    }

    // Waits for the next alarm (at most a minute at a time).
    Timer {
        id: scheduler
        running: root.alarmsOn > 0
        repeat: true
        triggeredOnStart: true
        interval: {
            root.now;
            const next = root.nextAlarm?.next ?? 0;
            return next > 0 ? Math.max(500, Math.min(60000, next - Date.now())) : 60000;
        }
        onTriggered: root._check()
    }
    function _check() {
        now = Date.now();
        const due = alarms.filter(a => a.on && a.next > 0 && a.next <= now + 250);
        for (const a of due) {
            // Long overdue (the computer slept through it): missed, not rung.
            if (now - a.next > Tokens.alarmRingLength)
                _notify(I18n.tr("Missed alarm"), timeText(a.hour, a.minute) + (a.label ? " · " + a.label : ""));
            else
                ring("alarm", a.id, a.label || "Alarm", timeText(a.hour, a.minute));
            _afterRing(a);
        }
    }
    // A rung alarm plans its next time; one with no days turns off (unless it's snoozed).
    function _afterRing(a) {
        const once = !(a.days ?? []).some(v => v);
        alarms = _plan(alarms.map(x => x.id === a.id ? Object.assign({}, x, { snoozedUntil: 0, on: once ? false : x.on }) : x));
    }

    // ── ringing ──
    // { kind: alarm | timer, id, label, time, since }
    property var ringing: null
    property var _queue: []
    signal beat

    function ring(kind, id, label, time) {
        const r = { kind: kind, id: id, label: label, time: time, since: Date.now() };
        if (ringing) {
            _queue = _queue.concat([r]);
            return;
        }
        ringing = r;
        _beat.restart();
        root._playBeat();
        ringTimeout.restart();
        ringOpened();
    }
    // The Island opens into the Alarm activity (modules/Commands listens).
    signal ringOpened

    function _next() {
        _beat.stop();
        ringTimeout.stop();
        ringing = null;
        if (_queue.length > 0) {
            const r = _queue[0];
            _queue = _queue.slice(1);
            ring(r.kind, r.id, r.label, r.time);
        }
    }
    // Stop: an alarm stays for its next time; a finished timer goes away.
    function stop() {
        const r = ringing;
        if (!r)
            return;
        if (r.kind === "timer")
            Countdown.remove(r.id);
        else
            alarms = alarms.map(a => a.id === r.id ? Object.assign({}, a, { autoSnoozed: false }) : a);
        _next();
    }
    // Snooze: an alarm rings again after its snooze length; a timer gets +1 min.
    function snooze(auto) {
        const r = ringing;
        if (!r)
            return;
        if (r.kind === "timer") {
            Countdown.addMinute(r.id);
        } else {
            const a = alarm(r.id);
            if (a) {
                const until = Date.now() + (a.snooze || options.snoozeMinutes) * 60000;
                alarms = _plan(alarms.map(x => x.id === r.id ? Object.assign({}, x, { on: true, snoozedUntil: until, autoSnoozed: !!auto }) : x));
            }
        }
        _next();
    }

    // The ring length: an alarm snoozes once by itself, then stops with a notification.
    Timer {
        id: ringTimeout
        interval: Math.max(1, root.options.ringMinutes) * 60000
        onTriggered: {
            const r = root.ringing;
            if (!r)
                return;
            if (r.kind === "alarm") {
                const a = root.alarm(r.id);
                if (a && !a.autoSnoozed) {
                    root.snooze(true);
                    return;
                }
                root._notify("Missed alarm", `${r.time}${r.label !== "Alarm" ? " · " + r.label : ""}`);
                root.stop();
            } else {
                root._next();      // the card stays done
            }
        }
    }
    Timer {
        id: _beat
        interval: Tokens.alarmBeat
        repeat: true
        onTriggered: root._playBeat()
    }
    function _playBeat() {
        const r = ringing;
        if (!r)
            return;
        const a = r.kind === "alarm" ? alarm(r.id) : null;
        const sound = a?.sound || options.sound;
        const ramp = Math.min(1, 0.25 + 0.75 * (Date.now() - r.since) / Tokens.alarmRamp);
        Sounds.playAlarm(sound, options.volume * ramp);
        beat();
    }

    Connections {
        target: Countdown
        function onFinished(id) {
            const t = Countdown.find(id);
            root.ring("timer", id, t?.name ?? I18n.tr("Timer"), "00:00");
        }
    }

    function _notify(summary, body) {
        Quickshell.execDetached(["notify-send", "-a", "Reef", "-i", "alarm", summary, body]);
    }

    // ── Keep awake while an alarm is set (off by default) ──
    readonly property bool wantAwake: options.keepAwake && alarmsOn > 0
    property bool _heldAwake: false
    onWantAwakeChanged: {
        if (wantAwake && !KeepAwake.active) {
            KeepAwake.enable(0);
            _heldAwake = true;
        } else if (!wantAwake && _heldAwake) {
            if (KeepAwake.active && KeepAwake.until === 0)
                KeepAwake.disable();
            _heldAwake = false;
        }
    }

    // ── world clock ──
    // { name, region, timezone, lat, lon }; the first card (this computer) isn't stored.
    property var cities: []
    // { timezone: minutes east of UTC }, read with `date` when the cities change and while
    // the world clock shows (daylight saving moves them).
    property var offsets: ({})
    readonly property int localOffset: -new Date(now).getTimezoneOffset()
    function addCity(c) {
        if (!c?.timezone || cities.some(x => x.name === c.name && x.timezone === c.timezone))
            return;
        cities = cities.concat([{ name: c.name, region: c.region ?? "", timezone: c.timezone, lat: c.lat, lon: c.lon }]);
        readOffsets();
    }
    function removeCity(i) {
        cities = cities.filter((_, k) => k !== i);
    }
    function moveCity(i, to) {
        if (to < 0 || to >= cities.length)
            return;
        const c = cities.slice();
        const [x] = c.splice(i, 1);
        c.splice(to, 0, x);
        cities = c;
    }
    function readOffsets() {
        if (cities.length === 0)
            return;
        offsetReader.command = ["sh", "-c", 'for tz; do printf "%s " "$tz"; TZ="$tz" date +%z; done', "sh"].concat(cities.map(c => c.timezone));
        offsetReader.running = true;
    }
    Process {
        id: offsetReader
        stdout: StdioCollector {
            onStreamFinished: {
                const o = {};
                for (const line of text.trim().split("\n")) {
                    const m = line.match(/^(\S+) ([+-])(\d\d)(\d\d)$/);
                    if (m)
                        o[m[1]] = (m[2] === "-" ? -1 : 1) * (Number(m[3]) * 60 + Number(m[4]));
                }
                root.offsets = o;
            }
        }
    }
    // A city's time at `ms` (a Date whose local fields read as that city's clock); null until
    // its offset is known.
    function cityTime(tz, ms) {
        const off = offsets[tz];
        if (off === undefined)
            return null;
        const at = ms ?? Date.now();
        return new Date(at + (off + new Date(at).getTimezoneOffset()) * 60000);
    }

    // This computer's place, for the first card: the city of /etc/localtime's zone, placed
    // with the same search (once; kept in the state file).
    property var here: null
    readonly property string localZone: _zone
    property string _zone: ""
    function findHere() {
        if (here || hereReader.running)
            return;
        hereReader.running = true;
    }
    Process {
        id: hereReader
        command: ["sh", "-c", "readlink /etc/localtime | sed 's|.*/zoneinfo/||'"]
        stdout: StdioCollector {
            onStreamFinished: {
                const zone = text.trim();
                root._zone = zone;
                const city = zone.split("/").pop().replace(/_/g, " ");
                if (!city)
                    return;
                hereSearch.command = ["curl", "-fsSL", "--max-time", "10", "https://geocoding-api.open-meteo.com/v1/search?count=10&format=json&name=" + encodeURIComponent(city)];
                hereSearch.running = true;
            }
        }
    }
    Process {
        id: hereSearch
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    const list = JSON.parse(text).results ?? [];
                    const r = list.find(x => x.timezone === root._zone) ?? list[0];
                    if (r)
                        root.here = { name: r.name, timezone: root._zone || r.timezone, lat: r.latitude, lon: r.longitude };
                } catch (e) {}
            }
        }
    }

    // Sunrise and sunset at a place on a day, in that place's hours (0–24, given its UTC
    // offset in minutes), for the world clock's day bars; null where the sun doesn't set or
    // rise that day. NOAA's approximation, good to a few minutes.
    function sunHours(lat, lon, offset, date) {
        if (lat === undefined || lon === undefined)
            return null;
        const d = date ?? new Date(now);
        const start = new Date(d.getFullYear(), 0, 0);
        const n = Math.floor((d - start) / 86400000);
        const g = 2 * Math.PI / 365 * (n - 1);
        const eq = 229.18 * (0.000075 + 0.001868 * Math.cos(g) - 0.032077 * Math.sin(g) - 0.014615 * Math.cos(2 * g) - 0.040849 * Math.sin(2 * g));
        const decl = 0.006918 - 0.399912 * Math.cos(g) + 0.070257 * Math.sin(g) - 0.006758 * Math.cos(2 * g) + 0.000907 * Math.sin(2 * g) - 0.002697 * Math.cos(3 * g) + 0.00148 * Math.sin(3 * g);
        const rad = Math.PI / 180, phi = lat * rad;
        const c = Math.cos(90.833 * rad) / (Math.cos(phi) * Math.cos(decl)) - Math.tan(phi) * Math.tan(decl);
        if (c < -1 || c > 1)
            return null;
        const ha = Math.acos(c) / rad;
        const wrap = m => (((m + offset) % 1440) + 1440) % 1440 / 60;
        return { rise: wrap(720 - 4 * (lon + ha) - eq), set: wrap(720 - 4 * (lon - ha) - eq) };
    }

    // Place search (Open-Meteo's geocoding, the same places Weather uses).
    property var results: []
    property bool searching: false
    function search(q) {
        q = String(q).trim();
        if (q.length < 2) {
            results = [];
            return;
        }
        searcher.running = false;
        searcher.command = ["curl", "-fsSL", "--max-time", "10", "https://geocoding-api.open-meteo.com/v1/search?count=8&format=json&name=" + encodeURIComponent(q)];
        searching = true;
        searcher.running = true;
    }
    Process {
        id: searcher
        stdout: StdioCollector {
            onStreamFinished: {
                root.searching = false;
                try {
                    root.results = (JSON.parse(text).results ?? []).filter(r => r.timezone).map(r => ({
                        name: r.name,
                        region: [r.admin1, r.country].filter(x => x).join(", "),
                        timezone: r.timezone,
                        lat: r.latitude,
                        lon: r.longitude
                    }));
                } catch (e) {
                    root.results = [];
                }
            }
        }
        onExited: code => {
            if (code !== 0)
                root.searching = false;
        }
    }

    // ── state file ──
    property bool _loaded: false
    function _save() {
        if (_loaded)
            saveTimer.restart();
    }
    onAlarmsChanged: _save()
    onCitiesChanged: _save()
    onHereChanged: _save()
    Connections {
        target: Countdown
        function onTimersChanged() { root._save(); }
    }
    Connections {
        target: Stopwatch
        function onRunningChanged() { root._save(); }
        function onLapsChanged() { root._save(); }
        function onActiveChanged() { root._save(); }
    }
    Timer {
        id: saveTimer
        interval: 400
        onTriggered: file.setText(JSON.stringify({
            version: 1,
            alarms: root.alarms,
            timers: Countdown.timers,
            stopwatch: Stopwatch.saved(),
            cities: root.cities,
            here: root.here
        }, null, 1))
    }
    FileView {
        id: file
        path: root.path
        atomicWrites: true
        blockLoading: true
        printErrors: false
        onLoaded: root._restore(text())
        onLoadFailed: root._loaded = true       // no file yet
    }
    function _restore(text) {
        try {
            const s = JSON.parse(text);
            const t = Date.now();
            const alarmsIn = (s.alarms ?? []).filter(a => a && a.id !== undefined);
            // Rang (or should have) while Reef wasn't running.
            for (const a of alarmsIn)
                if (a.on && a.next > 0 && a.next < t - 60000)
                    _notify(I18n.tr("Missed alarm"), timeText(a.hour, a.minute) + (a.label ? " · " + a.label : ""));
            alarms = _plan(alarmsIn.map(a => {
                const once = !(a.days ?? []).some(v => v);
                const missed = a.on && a.next > 0 && a.next < t - 60000;
                return Object.assign({}, a, { snoozedUntil: a.snoozedUntil > t ? a.snoozedUntil : 0, on: missed && once ? false : a.on });
            }));
            for (const tm of Countdown.restore(s.timers))
                _notify(I18n.tr("Timer done"), I18n.tr("%1 ended at %2", tm.name, I18n.date(new Date(tm.endsAt), twelveHour ? "h:mm AP" : "hh:mm")));
            Stopwatch.restore(s.stopwatch);
            cities = s.cities ?? [];
            here = s.here ?? null;
            readOffsets();
        } catch (e) {
            console.warn("Clock: could not read", path, e);
        }
        _loaded = true;
    }
}
