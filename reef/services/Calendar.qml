pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import qs.theme
import "ical.js" as ICal
import "schemegen.js" as Gen

// Calendar (SURFACES.md → Calendar): the events of Reef's calendars, for the Calendar app,
// the calendar quick menu, the widgets, the lock screen and the Island's "event soon".
//
// Calendars:
//   - Personal, Reef's own: $XDG_DATA_HOME/reef/calendars/personal.ics, created, edited and
//     deleted here (written atomically; an outside change is read back in, never overwritten);
//   - linked ones (Settings → Apps → Calendar; calendar.sources): an .ics file, a folder of
//     them, or an https link (a calendar's "secret address in iCal format"). Read-only. A
//     linked file is re-read when it changes; folders and links every 15 min and when the
//     app opens. No online sync.
// Each calendar has one of six colors made from the scheme (colorOf), can be hidden (hidden
// ones are left out everywhere), and its events' reminders (VALARM) come as notifications
// while the shell runs; reminders that came due while it wasn't (within a day) are sent as
// missed when it starts. The parsing and repeats are in ical.js.
//
// An occurrence (what views get): { key, uid, calendar, title, location, notes, start: Date,
// end: Date, allDay, repeating, occurrence: ms (its original start), alarms, readOnly }.
Singleton {
    id: root

    readonly property var options: Config.options.calendar
    readonly property string home: Quickshell.env("HOME")
    readonly property string dataHome: Quickshell.env("XDG_DATA_HOME") || (home + "/.local/share")
    readonly property string stateHome: Quickshell.env("XDG_STATE_HOME") || (home + "/.local/state")
    readonly property string folder: dataHome + "/reef/calendars"
    readonly property string personalPath: folder + "/personal.ics"
    readonly property string statePath: stateHome + "/reef/calendar.json"

    // ── the app ──
    property bool appOpen: false
    property string view: "month"               // month | week | agenda
    readonly property var views: ["month", "week", "agenda"]
    property date focusDate: new Date()          // the shown month or week holds it; the selected day
    function open(v, day) {
        if (views.includes(v))
            view = v;
        else if (!appOpen)
            view = options.view;
        const d = day ? _parseDay(day) : null;
        focusDate = d ?? new Date();
        appOpen = true;
        refresh();
    }
    function close() {
        appOpen = false;
    }
    // 2026-12-10, today, tomorrow
    function _parseDay(s) {
        if (s === "today")
            return new Date();
        if (s === "tomorrow")
            return new Date(Date.now() + 86400000);
        const m = String(s).match(/^(\d{4})-(\d{1,2})-(\d{1,2})$/);
        return m ? new Date(Number(m[1]), Number(m[2]) - 1, Number(m[3])) : null;
    }

    // ── calendars ──
    // A plain JS array (the config holds a QML list); "~" is the home folder.
    readonly property var sources: Array.from(options.sources).map(s => s.replace(/^~(?=\/|$)/, home))
    property var personal: ({ name: "Personal", events: [], others: [] })
    property bool personalLoaded: false
    property var linked: ({})                    // source → { name, events, error }
    readonly property var calendars: {
        const list = [{ id: "personal", name: "Personal", source: personalPath, readOnly: false, icon: "person", color: colorIndex("personal") }];
        sources.forEach((s, i) => {
            const l = linked[s];
            list.push({
                id: s,
                name: options.names[s] || l?.name || _baseName(s),
                source: s,
                readOnly: true,
                icon: s.startsWith("http") ? "link" : "event",
                color: colorIndex(s, i + 1),
                error: l?.error ?? ""
            });
        });
        return list;
    }
    function calendar(id) {
        return calendars.find(c => c.id === id) ?? calendars[0];
    }
    function _baseName(s) {
        if (s.startsWith("http"))
            return s.replace(/^https?:\/\//, "").split("/")[0];
        return s.replace(/\/+$/, "").split("/").pop().replace(/\.ics$/i, "") || s;
    }
    function colorIndex(id, fallback) {
        const c = options.colors[id];
        return c !== undefined ? Number(c) : (fallback ?? 0) % 6;
    }
    function setColor(id, index) {
        const c = Object.assign({}, options.colors);
        c[id] = index;
        options.colors = c;
    }
    function isHidden(id) {
        return Array.from(options.hidden).includes(id);
    }
    function setHidden(id, hide) {
        const h = Array.from(options.hidden).filter(x => x !== id);
        if (hide)
            h.push(id);
        options.hidden = h;
    }
    function addSource(path) {
        const s = path.replace(new RegExp("^" + home + "(?=/|$)"), "~");
        if (!Array.from(options.sources).includes(s))
            options.sources = Array.from(options.sources).concat([s]);
    }
    function removeSource(id) {
        options.sources = Array.from(options.sources).filter(s => s.replace(/^~(?=\/|$)/, home) !== id);
    }

    // The six calendar colors: hues calendar-hue-step apart round the seed's, at
    // primary-container's tone and chroma, with on-container text kept at 4.5:1.
    readonly property var palette: {
        const bg = Gen.lch(String(Colors.primaryContainer)), fg = Gen.lch(String(Colors.on.primaryContainer));
        const out = [];
        for (let i = 0; i < 6; i++) {
            const h = (bg.h + i * Tokens.calendarHueStep) % 360;
            const fill = Gen.fromLch(bg.l, Math.max(bg.c, 18), h);
            out.push({ fill: fill, ink: Gen.ensureContrast(Gen.fromLch(fg.l, Math.min(fg.c, 30), h), fill, 4.5) });
        }
        return out;
    }
    function colorOf(calendarId) {
        return palette[calendar(calendarId).color] ?? palette[0];
    }

    // ── occurrences ──
    // Expanded once for a window round today (rebuilt when anything changes); views
    // outside it expand on demand.
    property var _all: []                        // every calendar's, sorted
    property real _from: 0
    property real _to: 0
    // The shown calendars' occurrences in the window, sorted (next, soon and the menus use it).
    readonly property var events: {
        const hidden = Array.from(options.hidden);
        return _all.filter(o => !hidden.includes(o.calendar));
    }
    property real now: Date.now()

    function _occurrences(from, to) {
        const out = [];
        const add = (id, events, readOnly) => {
            for (const o of ICal.expand(events, from, to)) {
                const e = o.ev;
                out.push({
                    key: id + "|" + e.uid + "|" + o.start,
                    uid: e.uid,
                    calendar: id,
                    title: e.title || "Event",
                    location: e.location,
                    notes: e.notes,
                    start: new Date(o.start),
                    end: new Date(o.end),
                    allDay: e.allDay,
                    repeating: !!e.rrule || !!e.recurrenceId,
                    occurrence: e.recurrenceId || o.start,
                    alarms: e.alarms,
                    readOnly: readOnly
                });
            }
        };
        add("personal", personal.events, false);
        for (const s of sources)
            if (linked[s])
                add(s, linked[s].events, true);
        return out.sort((a, b) => a.start - b.start || b.allDay - a.allDay);
    }
    function _rebuild() {
        const d = new Date();
        _from = new Date(d.getFullYear(), d.getMonth() - 13, 1).getTime();
        _to = new Date(d.getFullYear(), d.getMonth() + 14, 1).getTime();
        _all = _occurrences(_from, _to);
        _remind(true);
    }
    property bool _rebuildQueued: false
    function _queueRebuild() {
        if (_rebuildQueued)
            return;
        _rebuildQueued = true;
        Qt.callLater(() => {
            _rebuildQueued = false;
            _rebuild();
        });
    }
    onPersonalChanged: _queueRebuild()
    onLinkedChanged: _queueRebuild()

    // The shown calendars' occurrences overlapping [from, to) (Dates or ms), sorted.
    function between(from, to) {
        const a = from instanceof Date ? from.getTime() : from, b = to instanceof Date ? to.getTime() : to;
        const hidden = Array.from(options.hidden);
        const list = a >= _from && b <= _to ? _all : _occurrences(a, b);
        return list.filter(o => o.start.getTime() < b && o.end.getTime() > a && !hidden.includes(o.calendar));
    }
    function eventsOn(date) {
        const d0 = new Date(date.getFullYear(), date.getMonth(), date.getDate());
        return between(d0, new Date(date.getFullYear(), date.getMonth(), date.getDate() + 1));
    }
    // Title, place and notes containing the text, within the window.
    function search(text) {
        const q = text.trim().toLowerCase();
        if (q === "")
            return [];
        return events.filter(o => (o.title + "\n" + o.location + "\n" + o.notes).toLowerCase().includes(q));
    }

    readonly property var next: events.find(e => e.end.getTime() > now && !e.allDay) ?? events.find(e => e.end.getTime() > now) ?? null
    // Starts within event-soon (15 min) and hasn't started yet, or is happening now.
    readonly property var soon: {
        const e = events.find(e => !e.allDay && e.end.getTime() > now);
        if (!e)
            return null;
        const until = e.start.getTime() - now;
        return until <= Tokens.eventSoon ? e : null;
    }

    // ── words ──
    readonly property bool twelveHour: /a/i.test(Config.options.bar.clockFormat)
    function timeText(d) {
        return Qt.formatTime(d, twelveHour ? "h:mm AP" : "hh:mm");
    }
    function describe(e) {
        if (!e)
            return "";
        const day = Qt.formatDate(e.start, "ddd d");
        return e.allDay ? `${day} · All day` : `${day} · ${Qt.formatTime(e.start, Config.options.bar.clockFormat)}`;
    }
    function startsIn(e) {
        const m = Math.round((e.start.getTime() - now) / 60000);
        return m <= 0 ? I18n.tr("Now") : `In ${m} min`;
    }
    // "12:00 – 13:30", "All day", "Until 10:00", "From 22:00"
    function spanText(o, day) {
        if (o.allDay)
            return I18n.tr("All day");
        const d0 = day ? new Date(day.getFullYear(), day.getMonth(), day.getDate()).getTime() : o.start.getTime();
        const d1 = d0 + 86400000;
        const startsBefore = day && o.start.getTime() < d0, endsAfter = day && o.end.getTime() > d1;
        if (startsBefore && endsAfter)
            return I18n.tr("All day");
        if (startsBefore)
            return I18n.tr("Until ") + timeText(o.end);
        if (endsAfter)
            return I18n.tr("From ") + timeText(o.start);
        return timeText(o.start) + " – " + timeText(o.end);
    }
    // "15 min before", "At the time", "1 h before", "1 day before"
    function reminderText(min) {
        if (min === 0)
            return I18n.tr("At the time");
        if (min < 0)
            return "After " + reminderText(-min).replace(" before", "");
        if (min % 1440 === 0)
            return (min / 1440) + (min === 1440 ? " day" : " days") + " before";
        if (min % 60 === 0)
            return (min / 60) + " h before";
        return min + " min before";
    }
    // The first day of the week, as Date.getDay() counts (0 Sunday).
    readonly property int firstDay: options.firstDay === "monday" ? 1 : options.firstDay === "sunday" ? 0
        : options.firstDay === "saturday" ? 6 : Qt.locale().firstDayOfWeek % 7

    // ── editing (Personal) ──
    // fields: { title, start: Date, end: Date, allDay, rrule (or null), alarms: [min],
    //           location, notes }. For all-day events `end` is the last day (inclusive).
    function _fromFields(f, base) {
        const e = Object.assign({ uid: "", exdates: [], recurrenceId: 0, extra: [], cancelled: false }, base ?? {});
        e.title = f.title.trim() || "Event";
        e.location = f.location ?? "";
        e.notes = f.notes ?? "";
        e.allDay = !!f.allDay;
        if (e.allDay) {
            e.start = new Date(f.start.getFullYear(), f.start.getMonth(), f.start.getDate());
            const last = f.end ?? f.start;
            e.end = new Date(last.getFullYear(), last.getMonth(), last.getDate() + 1);
            if (e.end <= e.start)
                e.end = new Date(e.start.getFullYear(), e.start.getMonth(), e.start.getDate() + 1);
        } else {
            e.start = new Date(f.start);
            e.end = f.end > f.start ? new Date(f.end) : new Date(f.start.getTime() + options.length * 60000);
        }
        e.rrule = f.rrule ? Object.assign({}, f.rrule) : null;
        e.alarms = (f.alarms ?? []).slice();
        return e;
    }
    function _newUid() {
        return Date.now().toString(36) + "-" + Math.random().toString(36).slice(2, 10) + "@reef";
    }
    function _commit(events, undoText) {
        const before = personal;
        personal = { name: personal.name, events: events, others: personal.others };
        _save();
        if (undoText)
            Toasts.show({ text: undoText, icon: "event", action: I18n.tr("Undo"), onAction: () => {
                root.personal = before;
                root._save();
            } });
    }
    function _master(uid) {
        return personal.events.find(e => e.uid === uid && !e.recurrenceId) ?? null;
    }

    function create(f) {
        const e = _fromFields(f, { uid: _newUid() });
        _commit(personal.events.concat([e]));
        focusDate = e.start;
        return e.uid;
    }

    // scope: "this" (only this occurrence), "later" (this and later ones) or "all".
    function update(o, f, scope) {
        if (o.readOnly)
            return;
        const list = personal.events;
        const master = _master(o.uid);
        const override = list.find(e => e.uid === o.uid && e.recurrenceId === o.occurrence && e.recurrenceId);
        if (!master?.rrule) {
            // A single event (or an override whose series is gone).
            const old = override ?? master;
            if (!old)
                return;
            _commit(list.map(e => e === old ? _fromFields(f, { uid: old.uid, exdates: old.exdates, recurrenceId: old.recurrenceId, extra: old.extra }) : e));
            return;
        }
        if (scope === "this") {
            const ov = _fromFields(Object.assign({}, f, { rrule: null }), { uid: o.uid, recurrenceId: o.occurrence, extra: override?.extra ?? [] });
            _commit(override ? list.map(e => e === override ? ov : e) : list.concat([ov]));
            return;
        }
        if (scope === "later" && o.occurrence > master.start.getTime()) {
            const r = Object.assign({}, master.rrule);
            const left = r.COUNT ? Number(r.COUNT) - ICal.starts(Object.assign({}, master, { exdates: [] }), -8.64e15, o.occurrence).length : 0;
            delete r.COUNT;
            r.UNTIL = ICal.utcStamp(new Date(o.occurrence - 1000));
            const cut = Object.assign({}, master, { rrule: r });
            const rest = _fromFields(f, { uid: _newUid() });
            if (rest.rrule && left > 0 && !rest.rrule.UNTIL)
                rest.rrule.COUNT = String(left);
            _commit(list.filter(e => !(e.uid === o.uid && e.recurrenceId >= o.occurrence)).map(e => e === master ? cut : e).concat([rest]));
            return;
        }
        // All: the series moves by the same shift as this occurrence.
        const shift = f.start.getTime() - o.start.getTime();
        const len = f.allDay ? null : f.end.getTime() - f.start.getTime();
        const start = new Date(master.start.getTime() + shift);
        const moved = _fromFields(Object.assign({}, f, { start: start, end: f.allDay ? new Date(start.getTime() + (f.end - f.start)) : new Date(start.getTime() + len) }),
            { uid: master.uid, exdates: shift === 0 ? master.exdates : [], extra: master.extra });
        _commit(list.filter(e => !(e.uid === o.uid && e.recurrenceId && shift !== 0)).map(e => e === master ? moved : e));
    }

    // Dragged in the week view: a repeating event's occurrence moves on its own.
    function move(o, start, end) {
        if (o.readOnly)
            return;
        update(o, { title: o.title, location: o.location, notes: o.notes, allDay: o.allDay, start: start, end: end, rrule: null, alarms: o.alarms }, "this");
    }

    function remove(o, scope) {
        if (o.readOnly)
            return;
        const list = personal.events;
        const master = _master(o.uid);
        const words = `"${o.title}" deleted`;
        if (!master?.rrule) {
            // A single event, or an override left without its series.
            _commit(list.filter(e => master ? e.uid !== o.uid : !(e.uid === o.uid && e.recurrenceId === o.occurrence)), words);
            return;
        }
        if (scope === "all" || (scope === "later" && o.occurrence <= master.start.getTime())) {
            _commit(list.filter(e => e.uid !== o.uid), words);
            return;
        }
        if (scope === "this") {
            const ex = Object.assign({}, master, { exdates: master.exdates.concat([o.occurrence]) });
            _commit(list.filter(e => !(e.uid === o.uid && e.recurrenceId === o.occurrence)).map(e => e === master ? ex : e), words);
            return;
        }
        const r = Object.assign({}, master.rrule);
        delete r.COUNT;
        r.UNTIL = ICal.utcStamp(new Date(o.occurrence - 1000));
        const cut = Object.assign({}, master, { rrule: r });
        _commit(list.filter(e => !(e.uid === o.uid && e.recurrenceId >= o.occurrence)).map(e => e === master ? cut : e), words);
    }

    // A linked event, copied into Personal as a single event.
    function copyToPersonal(o) {
        const lastDay = new Date(o.end.getTime() - 1);
        create({ title: o.title, location: o.location, notes: o.notes, allDay: o.allDay, start: o.start, end: o.allDay ? lastDay : o.end, rrule: null, alarms: [] });
        Toasts.show({ text: `"${o.title}" copied to Personal`, icon: "event" });
    }

    // The repeat rule of an occurrence, for the dialog (the master's).
    function ruleOf(o) {
        if (o.readOnly) {
            const l = linked[o.calendar];
            return l?.events.find(e => e.uid === o.uid && !e.recurrenceId)?.rrule ?? null;
        }
        return _master(o.uid)?.rrule ?? null;
    }

    // ── files ──
    property bool _folderReady: false
    function _save() {
        if (!_folderReady) {
            mkdir.running = true;
            return;
        }
        personalFile.setText(ICal.write(personal));
    }
    Process {
        id: mkdir
        command: ["mkdir", "-p", root.folder]
        onExited: code => {
            root._folderReady = code === 0;
            if (root._folderReady)
                root._save();
            else
                Toasts.show({ text: I18n.tr("Couldn't save the calendar"), icon: "error" });
        }
    }
    FileView {
        id: personalFile
        path: root.personalPath
        watchChanges: true
        atomicWrites: true
        printErrors: false
        onLoaded: {
            root._folderReady = true;
            root.personal = ICal.parse(text());
            if (!root.personal.name)
                root.personal.name = "Personal";
            root.personalLoaded = true;
        }
        onLoadFailed: root.personalLoaded = true       // none yet: made on the first event
        onFileChanged: reload()
    }

    function refresh() {
        if (sources.length === 0) {
            linked = {};
            return;
        }
        // Set the command here: a binding could still hold the old sources when the
        // change handler runs.
        fetch.running = false;
        fetch.command = ["sh", "-c", fetch.script, "reef-calendar"].concat(sources);
        fetch.running = true;
    }
    property bool _refreshQueued: false
    function _refreshSoon() {
        if (_refreshQueued)
            return;
        _refreshQueued = true;
        Qt.callLater(() => {
            _refreshQueued = false;
            refresh();
        });
    }
    // Each source: a marker line (RS + the source), then its text: https → curl, a folder →
    // each .ics in it, else the file. Sources go in argv, not the script.
    Process {
        id: fetch
        readonly property string script: 'for s in "$@"; do case "$s" in '
            + 'http*) printf "\\036%s\\n" "$s"; curl -fsSL --max-time 20 "$s" || printf "\\036!%s\\n" "$s";; '
            + '*) if [ -d "$s" ]; then for f in "$s"/*.ics; do [ -f "$f" ] && { printf "\\036%s\\n" "$s"; cat "$f"; echo; }; done; '
            + 'elif [ -r "$s" ]; then printf "\\036%s\\n" "$s"; cat "$s"; else printf "\\036!%s\\n" "$s"; fi;; esac; echo; done'
        stdout: StdioCollector {
            onStreamFinished: {
                const out = {};
                for (const s of root.sources)
                    out[s] = { name: "", events: [], error: "" };
                for (const chunk of text.split("\x1e")) {
                    const nl = chunk.indexOf("\n");
                    if (nl < 0)
                        continue;
                    let src = chunk.slice(0, nl);
                    const failed = src.startsWith("!");
                    if (failed)
                        src = src.slice(1);
                    if (!out[src])
                        continue;
                    if (failed) {
                        out[src].error = "Couldn't read it";
                        continue;
                    }
                    const cal = ICal.parse(chunk.slice(nl + 1));
                    out[src].name = out[src].name || cal.name;
                    out[src].events = out[src].events.concat(cal.events);
                }
                root.linked = out;
            }
        }
    }
    // Linked files are watched (folders and links are re-read on the timer).
    Instantiator {
        model: root.sources.filter(s => !s.startsWith("http") && /\.ics$/i.test(s))
        delegate: FileView {
            required property string modelData
            path: modelData
            watchChanges: true
            printErrors: false
            onFileChanged: root._refreshSoon()
        }
    }

    onSourcesChanged: refresh()
    Component.onCompleted: refresh()

    Timer {
        interval: 15 * 60 * 1000
        running: root.sources.length > 0
        repeat: true
        onTriggered: root.refresh()
    }

    // ── reminders ──
    // Checked every 30 s (Qt's timers stop while the computer sleeps: what came due
    // meanwhile is caught on the next check, and said to be missed when it's late).
    property real _lastCheck: 0
    property var _fired: []                      // [{ k, at }]: reminders sent, kept for two days
    property bool _stateLoaded: false
    function _remind(tick) {
        if (!_stateLoaded || !personalLoaded)
            return;
        const t = Date.now();
        if (_lastCheck === 0)
            _lastCheck = t;                      // the first run sends nothing old
        const since = Math.max(_lastCheck, t - 86400000);
        let sent = false;
        for (const o of events) {
            if (o.alarms.length === 0)
                continue;
            for (const min of o.alarms) {
                const at = o.start.getTime() - min * 60000;
                const key = o.key + "|" + min;
                if (at > since && at <= t && !_fired.some(f => f.k === key)) {
                    const late = t - at > 5 * 60000;
                    _notify((late ? "Missed: " : "") + o.title, (o.allDay ? Qt.formatDate(o.start, "ddd d MMM") + " · All day" : describe(o) + " – " + timeText(o.end)) + (o.location ? " · " + o.location : ""));
                    _fired = _fired.concat([{ k: key, at: at }]);
                    sent = true;
                }
            }
        }
        if (tick || sent) {
            _lastCheck = t;
            _fired = _fired.filter(f => f.at > t - 2 * 86400000);
            if (sent || t - _savedCheck > 10 * 60000)
                _saveState();
        }
    }
    function _notify(summary, body) {
        Quickshell.execDetached(["notify-send", "-a", "Calendar", "-i", "x-office-calendar", summary, body]);
    }
    property real _savedCheck: 0
    function _saveState() {
        _savedCheck = _lastCheck;
        stateFile.setText(JSON.stringify({ version: 1, lastCheck: _lastCheck, fired: _fired }));
    }
    FileView {
        id: stateFile
        path: root.statePath
        atomicWrites: true
        blockLoading: true
        printErrors: false
        onLoaded: {
            try {
                const s = JSON.parse(text());
                root._lastCheck = Number(s.lastCheck ?? 0);
                root._fired = s.fired ?? [];
            } catch (e) {
                console.warn("Calendar: could not read", root.statePath, e);
            }
            root._stateLoaded = true;
            root._remind(true);
        }
        onLoadFailed: {
            root._stateLoaded = true;
            Quickshell.execDetached(["mkdir", "-p", root.stateHome + "/reef"]);
            root._remind(true);
        }
    }

    Timer {
        interval: 30000
        running: true
        repeat: true
        onTriggered: {
            root.now = Date.now();
            // A new day: the window moves along.
            if (root.now > (root._from + root._to) / 2 + 31 * 86400000)
                root._rebuild();
            root._remind(true);
        }
    }
}
