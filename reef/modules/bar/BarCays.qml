pragma Singleton
import QtQuick
import Quickshell
import qs.services
import qs.theme

// The bar's cays (Config bar.cays): three zones split by "|", start | center | end. The start
// zone packs from the bar's start, the end zone from its far end, the center zone is centered
// on the bar. Only the cays listed are shown; each is listed once, except the Spacer
// ("spacer", "spacer2", … up to `maxSpacers`). "clock" right before "status" in the same zone
// is docked: drawn inside the Status cay, as one. Edit mode and Settings change the list.
Singleton {
    id: root

    // Every cay, in the order the Add cays row offers them.
    readonly property var all: ["dock", "navigator", "workspaces", "spotlight", "clock", "status", "flotsam", "helm", "sonar", "lagoon", "shanty", "spacer"]
    readonly property int maxSpacers: 3
    readonly property var labels: ({
            dock: "Dock",
            navigator: "Navigator",
            workspaces: "Workspaces",
            spotlight: "Spotlight",
            clock: "Clock",
            status: "Status",
            flotsam: "Flotsam",
            helm: "Helm",
            sonar: "Sonar",
            lagoon: "Lagoon",
            shanty: "Shanty",
            spacer: "Spacer",
            "|": "Zone"
        })
    readonly property var icons: ({
            dock: "apps",
            navigator: "explore",
            workspaces: "filter_1",
            spotlight: "music_note",
            clock: "schedule",
            status: "wifi",
            flotsam: "widgets",
            helm: "web_asset",
            sonar: "monitoring",
            lagoon: "toggle_on",
            shanty: "lyrics",
            spacer: "space_bar",
            "|": "more_vert"
        })
    // What each one is, in plain words, under its name in the editor ("Helm · Window").
    readonly property var plain: ({
            dock: "Apps",
            navigator: "Home and search",
            workspaces: "Workspaces",
            spotlight: "Now playing",
            clock: "Time and date",
            status: "Network, sound, alerts",
            flotsam: "Tray apps",
            helm: "Current window",
            sonar: "System graphs",
            lagoon: "Quick toggles",
            shanty: "Lyrics",
            spacer: "Empty gap"
        })
    // What each one holds, for the editor's caption line and screen readers.
    readonly property var descriptions: ({
            dock: "Your pinned apps and the ones running, with a dot under open ones",
            navigator: "Home, search and the workspace overview; it also holds the power actions",
            workspaces: "Numbered workspaces, the current one highlighted",
            spotlight: "Whatever is live: music, a timer, the next event, else the weather",
            clock: "The time, with the date if you like; rest on it for the calendar",
            status: "Keyboard layout, notifications, network, Bluetooth, volume and battery",
            flotsam: "Apps running in the background, with their menus",
            helm: "The focused window's app and title, with pin, float, fullscreen and close",
            sonar: "Live CPU, memory and GPU graphs; opens your system monitor",
            lagoon: "Up to five control-center toggles, one click each",
            shanty: "The line of the song playing now, with the next one",
            spacer: "An empty gap to push cays apart"
        })

    // A cay id without its Spacer number: "spacer2" → "spacer".
    function kind(id) {
        return id.startsWith("spacer") ? "spacer" : id;
    }
    function valid(id) {
        return id === "|" || all.includes(kind(id));
    }

    // The list as saved, cleaned up: unknown ids and duplicates dropped, exactly two "|".
    readonly property var list: {
        const out = [];
        let gaps = 0;
        for (const id of Array.from(Config.options.bar.cays)) {
            if (!valid(id))
                continue;
            if (id === "|") {
                if (gaps < 2)
                    out.push(id);
                gaps++;
            } else if (!out.includes(id)) {
                out.push(id);
            }
        }
        while (gaps++ < 2)
            out.push("|");
        return out;
    }
    readonly property var zones: {
        const a = list.indexOf("|"), b = list.indexOf("|", a + 1);
        return { start: list.slice(0, a), center: list.slice(a + 1, b), end: list.slice(b + 1) };
    }
    readonly property var present: list.filter(id => id !== "|")
    function has(id) {
        return present.includes(id);
    }
    function zoneOf(id) {
        return zones.start.includes(id) ? "start" : zones.center.includes(id) ? "center" : zones.end.includes(id) ? "end" : "";
    }
    // The clock sits right before Status in the same zone: drawn inside it.
    readonly property bool clockDocked: {
        const i = list.indexOf("clock");
        return i >= 0 && list[i + 1] === "status";
    }
    // Cays the Add cays row offers: the ones not on the bar, and a Spacer while there's room.
    readonly property var absent: all.filter(id => id === "spacer" ? present.filter(p => kind(p) === "spacer").length < maxSpacers : !has(id))

    // ── room on the bar ─────────────────────────────────────────
    // Each bar reports the length it has left, and how long each of its cays is, so the
    // editor can tell whether one more fits ({ screen: { free, vertical } }, { id: length }).
    // A bar never lets cays overlap: what doesn't fit is folded away (Bar.qml), last added
    // first; `folded` lists them per screen.
    property var room: ({})
    property var lengths: ({})
    property var folded: ({})
    function report(screen, free, vertical, sizes, out) {
        const r = Object.assign({}, room);
        r[screen] = { free: free, vertical: vertical };
        room = r;
        const l = Object.assign({}, lengths);
        let changed = false;
        for (const id in sizes)
            if (sizes[id] > 0 && l[(vertical ? "v:" : "h:") + id] !== sizes[id]) {
                l[(vertical ? "v:" : "h:") + id] = sizes[id];
                changed = true;
            }
        if (changed)
            lengths = l;
        if (JSON.stringify(folded[screen] ?? []) !== JSON.stringify(out)) {
            const f = Object.assign({}, folded);
            f[screen] = out;
            folded = f;
        }
    }
    function forget(screen) {
        const r = Object.assign({}, room), f = Object.assign({}, folded);
        delete r[screen];
        delete f[screen];
        room = r;
        folded = f;
    }
    // Folded away somewhere for lack of room.
    function isFolded(id) {
        return Object.values(folded).some(l => l.includes(id));
    }
    // About how long a cay is: as last measured on a bar like that, else a few cay heights.
    function estimate(id, vertical) {
        return lengths[(vertical ? "v:" : "h:") + kind(id)] ?? lengths[(vertical ? "v:" : "h:") + id]
            ?? (kind(id) === "spacer" ? Tokens.barSpacer : Tokens.cayHeight * (vertical ? 2 : 3));
    }
    // Whether one more of this cay fits on every bar.
    function fits(id) {
        return Object.values(room).every(r => r.free >= estimate(id, r.vertical) + Tokens.space2);
    }

    function save(l) {
        Config.options.bar.cays = l;
    }
    function remove(id) {
        save(list.filter(x => x !== id));
    }
    // Adds a cay at the end of a zone (default: the start zone; the clock docks before Status).
    function add(id, zone) {
        if (id === "spacer") {
            let n = 1;
            while (has(n === 1 ? "spacer" : "spacer" + n))
                n++;
            id = n === 1 ? "spacer" : "spacer" + n;
        }
        if (has(id))
            return;
        const l = list.slice();
        if (id === "clock" && zone === undefined && has("status")) {
            l.splice(l.indexOf("status"), 0, id);
        } else {
            const z = zone ?? (id === "status" ? "end" : "start");
            const a = l.indexOf("|"), b = l.indexOf("|", a + 1);
            l.splice(z === "start" ? a : z === "center" ? b : l.length, 0, id);
        }
        save(l);
    }
}
