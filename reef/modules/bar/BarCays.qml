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
    readonly property var all: ["dock", "navigator", "workspaces", "spotlight", "clock", "status", "menu", "wifi", "bluetooth", "sound", "battery", "notifications", "keyboard", "power", "flotsam", "helm", "sonar", "lagoon", "shanty", "spacer"].concat(Object.keys(Mods.cays))
    // The single-purpose cays (each one thing the Status cay also shows), packed at the end
    // by default. The Status cay leaves out what one of them already shows.
    readonly property var singles: ["wifi", "bluetooth", "sound", "battery", "notifications", "keyboard", "power"]
    readonly property int maxSpacers: 3
    // What each one is called, in plain words (the ids stay as they were saved).
    readonly property var labels: Object.assign(Mods.field(Mods.cays, "label"), {
            dock: I18n.tr("Apps"),
            navigator: I18n.tr("Home"),
            workspaces: I18n.tr("Workspaces"),
            spotlight: I18n.tr("Now Playing"),
            clock: I18n.tr("Clock"),
            status: I18n.tr("Status"),
            flotsam: I18n.tr("Tray"),
            helm: I18n.tr("Window"),
            sonar: I18n.tr("System Monitor"),
            lagoon: I18n.tr("Toggles"),
            shanty: I18n.tr("Lyrics"),
            spacer: I18n.tr("Space"),
            menu: I18n.tr("System Menu"),
            wifi: I18n.tr("Wi-Fi"),
            bluetooth: I18n.tr("Bluetooth"),
            sound: I18n.tr("Sound"),
            battery: I18n.tr("Battery"),
            notifications: I18n.tr("Notifications"),
            keyboard: I18n.tr("Keyboard"),
            power: I18n.tr("Power"),
            "|": I18n.tr("Zone")
        })
    readonly property var icons: Object.assign(Mods.field(Mods.cays, "icon"), {
            dock: "apps",
            navigator: "explore",
            workspaces: "filter_1",
            spotlight: "music_note",
            clock: "schedule",
            status: "tune",
            flotsam: "widgets",
            helm: "web_asset",
            sonar: "monitoring",
            lagoon: "toggle_on",
            shanty: "lyrics",
            spacer: "space_bar",
            menu: "menu",
            wifi: "wifi",
            bluetooth: "bluetooth",
            sound: "volume_up",
            battery: "battery_full",
            notifications: "notifications",
            keyboard: "keyboard",
            power: "power_settings_new",
            "|": "more_vert"
        })
    // A cay id without its Spacer number: "spacer2" → "spacer".
    function kind(id) {
        return id.startsWith("spacer") ? "spacer" : id;
    }
    // From a mod (Mods.cays). It keeps its place on the bar while its mod is off.
    function isMod(id) {
        return id.startsWith("mod:");
    }
    function valid(id) {
        return id === "|" || all.includes(kind(id)) || isMod(id);
    }

    // A component's list cleaned up: unknown ids and duplicates dropped, exactly two "|".
    function clean(raw) {
        const out = [];
        let gaps = 0;
        for (const id of Array.from(raw ?? [])) {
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
    function zonesOf(l) {
        const a = l.indexOf("|"), b = l.indexOf("|", a + 1);
        return { start: l.slice(0, a), center: l.slice(a + 1, b), end: l.slice(b + 1) };
    }
    // The clock sits right before Status in the same zone: drawn inside it.
    function dockedIn(l) {
        const i = l.indexOf("clock");
        return i >= 0 && l[i + 1] === "status";
    }

    // The component the editor works on (CayOrder, CayPicker): "" = the main bar.
    property string target: ""
    readonly property string targetId: BarLayout.ids.includes(target) ? target : (BarLayout.main?.id ?? "")
    readonly property var list: clean(BarLayout.all.find(c => c.id === targetId)?.cays ?? [])
    readonly property var zones: zonesOf(list)
    function zoneOf(id) {
        return zones.start.includes(id) ? "start" : zones.center.includes(id) ? "center" : zones.end.includes(id) ? "end" : "";
    }
    readonly property bool clockDocked: dockedIn(list)
    // Every cay on any component (a cay is on one component at most).
    readonly property var present: {
        const out = [];
        for (const c of Array.from(BarLayout.all))
            for (const id of clean(c.cays))
                if (id !== "|")
                    out.push(id);
        return out;
    }
    function has(id) {
        return present.includes(id);
    }
    // Cays the Add cays row offers: the ones not on the target bar (cays repeat across bars;
    // Home only while it's on none), and a Space while there's room.
    readonly property var absent: all.filter(id => id === Mods.previewId ? false : id === "spacer" ? list.filter(p => kind(p) === "spacer").length < maxSpacers
        : id === "navigator" ? !has(id) : !list.includes(id))

    // ── room on the bar ─────────────────────────────────────────
    // Each component on each monitor reports the length it has left, and how long each of its
    // cays is, so the editor can tell whether one more fits ({ "<screen>/<component>": { free,
    // vertical } }, { id: length }). A bar never lets cays overlap: what doesn't fit is folded
    // away (Bar.qml), last added first; `folded` lists them per screen and component.
    property var room: ({})
    property var lengths: ({})
    property var folded: ({})
    // Screens whose bar has no room to move aside for the control center: there the panel
    // covers the bar, and the editor's "Panels push the bar" says so.
    property var noPushRoom: []
    readonly property bool pushBlocked: noPushRoom.length > 0
    function report(screen, free, vertical, sizes, out, pushRoom) {
        const blocked = noPushRoom.includes(screen);
        if (pushRoom === false && !blocked)
            noPushRoom = noPushRoom.concat([screen]);
        else if (pushRoom !== false && blocked)
            noPushRoom = noPushRoom.filter(s => s !== screen);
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
    // Where each component and its cays sit while the bar is edited (Bar.reportGeometry):
    // { "<screen>/<component>": { screen, compId, edge, vertical, fit, length, rect, cays, zones } }.
    property var geometry: ({})
    function reportGeometry(key, g) {
        if (JSON.stringify(geometry[key]) === JSON.stringify(g))
            return;
        const all = Object.assign({}, geometry);
        all[key] = g;
        geometry = all;
    }
    function forgetGeometry(key) {
        if (!(key in geometry))
            return;
        const all = Object.assign({}, geometry);
        delete all[key];
        geometry = all;
    }
    function geometryOn(screen) {
        return Object.values(geometry).filter(g => g.screen === screen);
    }
    function forget(screen) {
        forgetGeometry(screen);
        const r = Object.assign({}, room), f = Object.assign({}, folded);
        delete r[screen];
        delete f[screen];
        room = r;
        folded = f;
        if (noPushRoom.includes(screen))
            noPushRoom = noPushRoom.filter(s => s !== screen);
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
    // Whether one more of this cay fits on the target component, on every monitor.
    function fits(id) {
        return Object.keys(room).filter(k => k.endsWith("/" + targetId)).every(k => room[k].free >= estimate(id, room[k].vertical) + Tokens.space2);
    }

    function save(l) {
        BarLayout.setCays(targetId, l);
    }
    // Takes a cay off a component (default: the target, else the first that holds it).
    function remove(id, compId) {
        const c = BarLayout.all.find(c => c.id === (compId || targetId) && c.cays.includes(id)) ?? BarLayout.all.find(c => c.cays.includes(id));
        if (c)
            BarLayout.setCays(c.id, clean(c.cays).filter(x => x !== id));
    }
    // The next free Space's id ("spacer", "spacer2", …).
    function nextSpacer() {
        let n = 1;
        while (has(n === 1 ? "spacer" : "spacer" + n))
            n++;
        return n === 1 ? "spacer" : "spacer" + n;
    }
    // Adds a cay at the end of a zone (default: the start zone; the clock docks before Status).
    function add(id, zone) {
        if (id === "spacer") {
            let n = 1;
            while (has(n === 1 ? "spacer" : "spacer" + n))
                n++;
            id = n === 1 ? "spacer" : "spacer" + n;
        }
        if (list.includes(id) || (id === "navigator" && has(id)))
            return;
        const l = list.slice();
        if (id === "clock" && zone === undefined && list.includes("status")) {
            l.splice(l.indexOf("status"), 0, id);
        } else {
            const z = zone ?? (id === "status" || singles.includes(id) ? "end" : "start");
            const a = l.indexOf("|"), b = l.indexOf("|", a + 1);
            l.splice(z === "start" ? a : z === "center" ? b : l.length, 0, id);
        }
        save(l);
    }
}
