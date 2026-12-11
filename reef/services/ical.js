.pragma library

// iCalendar (RFC 5545) for services/Calendar. Pure functions, no QML.
//
// parse(text)  → { name, events: [Event], others: [string] }
// expand(events, from, to) → [Occurrence] (ms range; repeats, EXDATEs and RECURRENCE-ID
//                            overrides applied), unsorted
// write(cal)   → text: Reef's Personal calendar written back, keeping what it doesn't
//                 understand (unknown properties of an event, other components) as it was.
//
// Event: { uid, title, location, notes, start: Date, end: Date, allDay, rrule: {FREQ…} | null,
//          exdates: [ms], recurrenceId: ms | 0, alarms: [minutes before], extra: [lines] }
// Times with a TZID are read as local time (no time zone database here); UTC times ("Z")
// are converted; Reef writes floating local times.

// ── reading ─────────────────────────────────────────────────────
function unescape(s) {
    return s.replace(/\\n/gi, "\n").replace(/\\([,;\\])/g, "$1");
}

// 20261123, 20261123T180000, 20261123T180000Z
function date(v) {
    const m = String(v).match(/^(\d{4})(\d{2})(\d{2})(?:T(\d{2})(\d{2})(\d{2})(Z)?)?/);
    if (!m)
        return new Date(NaN);
    const n = [m[1], m[2] - 1, m[3], m[4] ?? 0, m[5] ?? 0, m[6] ?? 0].map(Number);
    return m[7] ? new Date(Date.UTC(n[0], n[1], n[2], n[3], n[4], n[5])) : new Date(n[0], n[1], n[2], n[3], n[4], n[5]);
}

// -PT15M, -P1D, PT0S, -P1DT2H, -P1W → minutes before (positive before the start).
function duration(v) {
    const m = String(v).match(/^([+-])?P(?:(\d+)W)?(?:(\d+)D)?(?:T(?:(\d+)H)?(?:(\d+)M)?(?:(\d+)S)?)?$/);
    if (!m)
        return null;
    const min = Number(m[2] ?? 0) * 10080 + Number(m[3] ?? 0) * 1440 + Number(m[4] ?? 0) * 60 + Number(m[5] ?? 0) + Math.round(Number(m[6] ?? 0) / 60);
    return m[1] === "-" ? min : -min;
}

function _unfold(text) {
    return text.replace(/\r\n[ \t]/g, "").replace(/\n[ \t]/g, "").split(/\r?\n/);
}

function parse(text) {
    const lines = _unfold(text ?? "");
    const out = { name: "", events: [], others: [] };
    let ev = null;          // the VEVENT being read
    let alarm = null;       // inside its VALARM: { lines, trigger }
    let other = null;       // another component's raw lines (VTIMEZONE, VTODO…)
    let depth = 0;          // nesting inside `other`
    for (const line of lines) {
        if (other) {
            other.push(line);
            if (line.startsWith("BEGIN:"))
                depth++;
            else if (line.startsWith("END:") && --depth === 0) {
                out.others.push(other.join("\r\n"));
                other = null;
            }
            continue;
        }
        if (line === "BEGIN:VEVENT") {
            ev = { uid: "", title: "", location: "", notes: "", start: null, end: null, allDay: false, rrule: null, exdates: [], recurrenceId: 0, alarms: [], extra: [], cancelled: false };
            continue;
        }
        if (line === "END:VEVENT") {
            if (ev?.start && !isNaN(ev.start.getTime()))
                out.events.push(ev);
            ev = null;
            continue;
        }
        if (!ev) {
            if (line.startsWith("BEGIN:") && line !== "BEGIN:VCALENDAR") {
                other = [line];
                depth = 1;
            } else if (line.startsWith("X-WR-CALNAME"))
                out.name = unescape(line.slice(line.indexOf(":") + 1));
            continue;
        }
        if (alarm) {
            alarm.lines.push(line);
            if (line === "END:VALARM") {
                // A relative trigger Reef understands becomes a reminder; anything else is kept as it was.
                if (alarm.minutes !== null)
                    ev.alarms.push(alarm.minutes);
                else
                    ev.extra = ev.extra.concat(alarm.lines);
                alarm = null;
            } else if (line.startsWith("TRIGGER")) {
                const head = line.slice(0, line.indexOf(":"));
                alarm.minutes = head.includes("RELATED=END") || head.includes("VALUE=DATE-TIME") ? null : duration(line.slice(line.indexOf(":") + 1));
            }
            continue;
        }
        if (line === "BEGIN:VALARM") {
            alarm = { lines: [line], minutes: null };
            continue;
        }
        const colon = line.indexOf(":");
        if (colon < 0)
            continue;
        const head = line.slice(0, colon), value = line.slice(colon + 1);
        const name = head.split(";")[0].toUpperCase();
        switch (name) {
        case "UID": ev.uid = value; break;
        case "SUMMARY": ev.title = unescape(value); break;
        case "LOCATION": ev.location = unescape(value); break;
        case "DESCRIPTION": ev.notes = unescape(value); break;
        case "DTSTART":
            ev.start = date(value);
            ev.allDay = head.includes("VALUE=DATE") && !head.includes("VALUE=DATE-TIME") || /^\d{8}$/.test(value);
            break;
        case "DTEND": ev.end = date(value); break;
        case "DURATION": {
            const min = duration(value);
            if (min !== null)
                ev._duration = -min * 60000;
            break;
        }
        case "RRULE":
            ev.rrule = value.split(";").reduce((acc, p) => {   // (no Object.fromEntries in QML)
                const i = p.indexOf("=");
                acc[p.slice(0, i).toUpperCase()] = p.slice(i + 1);
                return acc;
            }, {});
            break;
        case "EXDATE":
            ev.exdates = ev.exdates.concat(value.split(",").map(v => date(v).getTime()));
            break;
        case "RECURRENCE-ID": ev.recurrenceId = date(value).getTime(); break;
        case "STATUS":
            if (value === "CANCELLED")
                ev.cancelled = true;
            ev.extra.push(line);
            break;
        case "DTSTAMP": case "CREATED": case "LAST-MODIFIED": case "SEQUENCE": break;   // rewritten
        default: ev.extra.push(line);
        }
    }
    for (const e of out.events) {
        if (!e.end || isNaN(e.end.getTime()) || e.end <= e.start)
            e.end = new Date(e.start.getTime() + (e._duration ?? (e.allDay ? 86400000 : 3600000)));
        delete e._duration;
        if (!e.uid)
            e.uid = "reef-" + e.start.getTime().toString(36) + "-" + Math.random().toString(36).slice(2, 8);
    }
    return out;
}

// ── repeats ─────────────────────────────────────────────────────
const DAYS = ["SU", "MO", "TU", "WE", "TH", "FR", "SA"];

// "2MO" → { n: 2, day: 1 }, "MO" → { n: 0, day: 1 }, "-1FR" → { n: -1, day: 5 }
function _byday(s) {
    const m = s.match(/^([+-]?\d+)?([A-Z]{2})$/);
    return m ? { n: Number(m[1] ?? 0), day: DAYS.indexOf(m[2]) } : null;
}

// The days of a month (year y, month mo) matching BYDAY / BYMONTHDAY, else `fallback`'s day.
function _monthDays(y, mo, r, fallbackDay) {
    const last = new Date(y, mo + 1, 0).getDate();
    if (r.BYMONTHDAY)
        return r.BYMONTHDAY.split(",").map(Number).map(d => d < 0 ? last + d + 1 : d).filter(d => d >= 1 && d <= last);
    if (r.BYDAY) {
        const out = [];
        for (const b of r.BYDAY.split(",").map(_byday).filter(b => b && b.day >= 0)) {
            const all = [];
            for (let d = 1; d <= last; d++)
                if (new Date(y, mo, d).getDay() === b.day)
                    all.push(d);
            if (b.n === 0)
                out.push(...all);
            else {
                const d = b.n > 0 ? all[b.n - 1] : all[all.length + b.n];
                if (d)
                    out.push(d);
            }
        }
        return out;
    }
    return fallbackDay <= last ? [fallbackDay] : [];
}

// Start times (ms) of a repeating event that begin before `to`; only those ending after
// `from` are returned, but COUNT counts from the first.
function starts(ev, from, to) {
    const s = ev.start, dur = ev.end.getTime() - s.getTime();
    if (!ev.rrule)
        return s.getTime() < to && s.getTime() + dur > from ? [s.getTime()] : [];
    const r = ev.rrule, freq = r.FREQ, interval = Math.max(1, Number(r.INTERVAL ?? 1));
    const count = r.COUNT ? Number(r.COUNT) : Infinity;
    const until = r.UNTIL ? date(r.UNTIL).getTime() + (/^\d{8}$/.test(r.UNTIL) ? 86399999 : 0) : Infinity;
    const at = (y, mo, d) => new Date(y, mo, d, s.getHours(), s.getMinutes(), s.getSeconds()).getTime();
    const out = [];
    let n = 0;
    const days = r.BYDAY ? r.BYDAY.split(",").map(_byday).filter(b => b && b.day >= 0).map(b => b.day) : null;
    const wkst = DAYS.indexOf(r.WKST ?? "MO");
    for (let i = 0; i < 100000; i++) {
        let cands = [], periodStart;
        if (freq === "DAILY") {
            const t = at(s.getFullYear(), s.getMonth(), s.getDate() + i * interval);
            periodStart = t;
            if (!days || days.includes(new Date(t).getDay()))
                cands = [t];
        } else if (freq === "WEEKLY") {
            const back = (s.getDay() - wkst + 7) % 7;
            const w0 = new Date(s.getFullYear(), s.getMonth(), s.getDate() - back + i * 7 * interval);
            periodStart = w0.getTime();
            for (const wd of (days ?? [s.getDay()]))
                cands.push(at(w0.getFullYear(), w0.getMonth(), w0.getDate() + (wd - wkst + 7) % 7));
        } else if (freq === "MONTHLY") {
            const m0 = new Date(s.getFullYear(), s.getMonth() + i * interval, 1);
            periodStart = m0.getTime();
            cands = _monthDays(m0.getFullYear(), m0.getMonth(), r, s.getDate()).map(d => at(m0.getFullYear(), m0.getMonth(), d));
        } else if (freq === "YEARLY") {
            const y = s.getFullYear() + i * interval;
            periodStart = new Date(y, 0, 1).getTime();
            const months = r.BYMONTH ? r.BYMONTH.split(",").map(m => Number(m) - 1) : [s.getMonth()];
            for (const mo of months)
                cands.push(..._monthDays(y, mo, r.BYDAY || r.BYMONTHDAY ? r : {}, s.getDate()).map(d => at(y, mo, d)));
        } else
            return s.getTime() < to && s.getTime() + dur > from ? [s.getTime()] : [];
        if (periodStart > to || periodStart > until)
            break;
        cands.sort((a, b) => a - b);
        for (const t of cands) {
            if (t < s.getTime())
                continue;
            if (n >= count || t > until)
                return out;
            n++;
            if (t >= to)
                return out;
            if (t + dur > from && !ev.exdates.includes(t))
                out.push(t);
        }
    }
    return out;
}

// Every occurrence of `events` overlapping [from, to): { ev, start: ms, end: ms }.
// An override (RECURRENCE-ID) replaces its occurrence of the repeating event.
function expand(events, from, to) {
    const overridden = {};
    for (const e of events)
        if (e.recurrenceId)
            (overridden[e.uid] = overridden[e.uid] ?? []).push(e.recurrenceId);
    const out = [];
    for (const e of events) {
        const dur = e.end.getTime() - e.start.getTime();
        if (e.recurrenceId) {
            if (!e.cancelled && e.start.getTime() < to && e.end.getTime() > from)
                out.push({ ev: e, start: e.start.getTime(), end: e.end.getTime() });
            continue;
        }
        if (e.cancelled)
            continue;
        const skip = overridden[e.uid] ?? [];
        for (const t of starts(e, from, to))
            if (!skip.includes(t))
                out.push({ ev: e, start: t, end: t + dur });
    }
    return out;
}

// ── writing ─────────────────────────────────────────────────────
function escape(s) {
    return String(s).replace(/\\/g, "\\\\").replace(/;/g, "\\;").replace(/,/g, "\\,").replace(/\r?\n/g, "\\n");
}

function _pad(n) {
    return n < 10 ? "0" + n : String(n);
}
function stamp(d, allDay) {
    const day = `${d.getFullYear()}${_pad(d.getMonth() + 1)}${_pad(d.getDate())}`;
    return allDay ? day : `${day}T${_pad(d.getHours())}${_pad(d.getMinutes())}${_pad(d.getSeconds())}`;
}
function utcStamp(d) {
    return `${d.getUTCFullYear()}${_pad(d.getUTCMonth() + 1)}${_pad(d.getUTCDate())}T${_pad(d.getUTCHours())}${_pad(d.getUTCMinutes())}${_pad(d.getUTCSeconds())}Z`;
}

// Lines longer than 75 octets are folded (a CRLF and a space), never inside a character.
function fold(line) {
    const out = [];
    let cur = "", bytes = 0;
    for (const ch of line) {
        const cp = ch.codePointAt(0);
        const b = cp < 0x80 ? 1 : cp < 0x800 ? 2 : cp < 0x10000 ? 3 : 4;
        if (bytes + b > (out.length === 0 ? 75 : 74)) {
            out.push(cur);
            cur = "";
            bytes = 0;
        }
        cur += ch;
        bytes += b;
    }
    out.push(cur);
    return out.join("\r\n ");
}

function _trigger(min) {
    if (min === 0)
        return "PT0S";
    const sign = min > 0 ? "-" : "";
    const m = Math.abs(min);
    if (m % 1440 === 0)
        return `${sign}P${m / 1440}D`;
    if (m % 60 === 0)
        return `${sign}PT${m / 60}H`;
    return `${sign}PT${m}M`;
}

function writeEvent(e) {
    const lines = ["BEGIN:VEVENT", "UID:" + e.uid, "DTSTAMP:" + utcStamp(new Date())];
    if (e.recurrenceId)
        lines.push((e.allDay ? "RECURRENCE-ID;VALUE=DATE:" : "RECURRENCE-ID:") + stamp(new Date(e.recurrenceId), e.allDay));
    lines.push((e.allDay ? "DTSTART;VALUE=DATE:" : "DTSTART:") + stamp(e.start, e.allDay));
    lines.push((e.allDay ? "DTEND;VALUE=DATE:" : "DTEND:") + stamp(e.end, e.allDay));
    lines.push("SUMMARY:" + escape(e.title || "Event"));
    if (e.location)
        lines.push("LOCATION:" + escape(e.location));
    if (e.notes)
        lines.push("DESCRIPTION:" + escape(e.notes));
    if (e.rrule) {
        const order = ["FREQ", "INTERVAL", "BYDAY", "BYMONTHDAY", "BYMONTH", "COUNT", "UNTIL", "WKST"];
        const keys = Object.keys(e.rrule).sort((a, b) => (order.indexOf(a) + 99) % 99 - (order.indexOf(b) + 99) % 99);
        lines.push("RRULE:" + keys.filter(k => e.rrule[k] !== undefined && e.rrule[k] !== "").map(k => k + "=" + e.rrule[k]).join(";"));
    }
    if (e.exdates.length > 0)
        lines.push((e.allDay ? "EXDATE;VALUE=DATE:" : "EXDATE:") + e.exdates.map(t => stamp(new Date(t), e.allDay)).join(","));
    for (const l of e.extra)
        lines.push(l);
    for (const min of e.alarms)
        lines.push("BEGIN:VALARM", "ACTION:DISPLAY", "DESCRIPTION:" + escape(e.title || "Event"), "TRIGGER:" + _trigger(min), "END:VALARM");
    lines.push("END:VEVENT");
    return lines.map(fold).join("\r\n");
}

function write(cal) {
    const parts = ["BEGIN:VCALENDAR", "VERSION:2.0", "PRODID:-//Reef//Calendar//EN", "CALSCALE:GREGORIAN"];
    if (cal.name)
        parts.push(fold("X-WR-CALNAME:" + escape(cal.name)));
    for (const o of cal.others ?? [])
        parts.push(o);
    for (const e of cal.events)
        parts.push(writeEvent(e));
    parts.push("END:VCALENDAR");
    return parts.join("\r\n") + "\r\n";
}
