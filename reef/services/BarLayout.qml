pragma Singleton
import QtQuick
import Quickshell
import qs.theme

// The bar's components (SURFACES.md → Bars and components): the things along the screen's
// edges that hold cays. The first in the list is the **main** one (Settings → Displays places
// it); any of them can be removed, the main one too (with none, a hidden host keeps the power
// actions and search: Bar.qml).
// A monitor can have several (a menu bar on top and a dock at the bottom). Each has:
//   edge        bottom | top | left | right; `edges` { "<output>": edge } overrides it per monitor
//   width       full (runs the whole edge, cays in three zones) | fit (as long as its cays, one group)
//   align       start | center | end (a fit component's place on its edge)
//   attach      floating (space-2 from the edge, rounded all round) | attached (flush, joined by fillets)
//   style       separate (the cays are pills) | unified (one backdrop behind them) | dock (a taller
//               squircle backdrop, the cays bare on it, the Apps cay's tiles large: macOS-like)
//   surface     theme (Look → Transparency) | solid | frosted | clear (no fill)
//   visibility  always | windows (hides while the workspace has windows) | auto (hides until pointed at)
//   height      compact | regular | large: the whole component (cays, backdrop, what grows out of
//               them) at bar-scale-compact, 1 or bar-scale-large
//   reserve     windows keep out of its strip
//   cays        its cays in three zones split by "|" (BarCays)
// Config.options.bar.components holds the list (one layout for every monitor for now).
// A cay can be on several components (once on each); Home only once in all (search and the
// power actions grow out of it). Changes apply live.
Singleton {
    id: root

    readonly property var edges: ["bottom", "top", "left", "right"]
    readonly property var defaults: ({
            preset: "bar", edge: "bottom", width: "full", align: "center", attach: "floating",
            style: "separate", surface: "theme", visibility: "always", reserve: true,
            cays: ["dock", "navigator", "spotlight", "|", "|", "clock", "status"]
        })
    // What each preset starts as (edit mode's and Settings' Add).
    readonly property var presets: ({
            bar: { name: "Bar", icon: "bottom_panel_open", edge: "bottom", width: "full", attach: "floating", style: "separate", surface: "theme", visibility: "always", reserve: true,
                cays: ["dock", "navigator", "spotlight", "|", "|", "clock", "status"] },
            menubar: { name: "Menu Bar", icon: "top_panel_open", edge: "top", width: "full", attach: "attached", style: "unified", surface: "theme", visibility: "always", reserve: true,
                cays: ["menu", "helm", "|", "|", "flotsam", "wifi", "bluetooth", "sound", "battery", "clock"] },
            dock: { name: "Dock", icon: "dock_to_bottom", edge: "bottom", width: "fit", align: "center", attach: "floating", style: "dock", surface: "frosted", visibility: "windows", reserve: false,
                cays: ["dock", "|", "|"] },
            panel: { name: "Panel", icon: "call_to_action", edge: "bottom", width: "full", attach: "attached", style: "unified", surface: "solid", visibility: "always", reserve: true,
                cays: ["menu", "dock", "|", "|", "flotsam", "status", "clock"] },
            empty: { name: "Empty", icon: "check_box_outline_blank", edge: "bottom", width: "fit", align: "center", attach: "floating", style: "separate", surface: "theme", visibility: "always", reserve: true,
                cays: ["|", "|"] }
        })
    readonly property var presetOrder: ["bar", "menubar", "dock", "panel", "empty"]

    // A component with every field filled in and its cays cleaned up.
    function normalize(c, index) {
        const o = Object.assign({}, defaults, c ?? {});
        o.id = String(o.id ?? ("c" + index));
        if (!edges.includes(o.edge)) o.edge = defaults.edge;
        if (!["full", "fit"].includes(o.width)) o.width = "full";
        if (!["start", "center", "end"].includes(o.align)) o.align = "center";
        if (!["floating", "attached"].includes(o.attach)) o.attach = "floating";
        if (!["separate", "unified", "dock"].includes(o.style)) o.style = "separate";
        if (!["theme", "solid", "frosted", "clear"].includes(o.surface)) o.surface = "theme";
        if (!["always", "windows", "auto"].includes(o.visibility)) o.visibility = "always";
        if (!["compact", "regular", "large"].includes(o.height)) o.height = "regular";
        o.reserve = o.reserve !== false;
        o.edges = Object.assign({}, o.edges ?? {});
        o.cays = Array.from(o.cays ?? []);
        return o;
    }

    // Every component as saved (Config), normalized: a cay once per component, Home once in all.
    readonly property var all: {
        const raw = Array.from(Config.options.bar.components ?? []);
        // Before the first migration the list is empty: the default bar. After it, empty means
        // every bar was removed.
        const list = (raw.length > 0 || Config.options.bar.layoutVersion >= 3 ? raw : [defaults]).map((c, i) => normalize(c, i));
        let home = false;
        for (const c of list) {
            const seen = new Set();
            c.cays = c.cays.filter(id => {
                if (id === "|")
                    return true;
                if (seen.has(id) || (id === "navigator" && home))
                    return false;
                seen.add(id);
                if (id === "navigator")
                    home = true;
                return true;
            });
        }
        return list;
    }
    readonly property var main: all[0] ?? null
    readonly property var ids: all.map(c => c.id)

    // The components on a monitor, each on its edge there (its own for this monitor, if set).
    function components(screen) {
        return all.map(c => edges.includes(c.edges[screen]) ? Object.assign({}, c, { edge: c.edges[screen] }) : c);
    }
    // The edge of the first component on a monitor ("" with none): what used to be "the bar's
    // position" (the control center, edit mode and the overview read it).
    function firstEdge(screen) {
        if (!Config.monitor(screen).showBar)
            return "";
        return components(screen)[0]?.edge ?? "";
    }
    function component(screen, id) {
        return components(screen).find(c => c.id === id) ?? null;
    }
    function isMain(id) {
        return all.length > 0 && all[0].id === id;
    }

    // What a component is called: its preset's name, numbered when there are several.
    function nameOf(id) {
        const c = all.find(x => x.id === id);
        if (!c)
            return "";
        const base = presets[c.preset]?.name ?? I18n.tr("Bar");
        const same = all.filter(x => (presets[x.preset]?.name ?? I18n.tr("Bar")) === base);
        return same.length > 1 ? `${base} ${same.indexOf(c) + 1}` : base;
    }
    function iconOf(id) {
        const c = all.find(x => x.id === id);
        return presets[c?.preset]?.icon ?? "bottom_panel_open";
    }

    // ── geometry ────────────────────────────────────────────────
    // Its Height as a scale.
    function scaleOf(c) {
        return c?.height === "compact" ? Tokens.barScaleCompact : c?.height === "large" ? Tokens.barScaleLarge : 1;
    }
    // What a component takes across its edge on screen (whole pixels), at its height.
    function thickness(c) {
        return c ? Math.ceil(rawThickness(c) * scaleOf(c)) : 0;
    }
    // The same at Regular height (Bar.qml draws at that size and scales): its cays and their gap
    // from the edge, and for a unified one its backdrop (floating, space-2 off the edge too).
    function rawThickness(c) {
        if (!c)
            return 0;
        if (c.style === "dock")
            return Math.ceil(Tokens.barDockLine + Tokens.barDockPadding * 2 + (c.attach === "floating" ? Tokens.space2 : 0));
        if (c.style === "unified")
            return Math.ceil(Tokens.cayHeight + Tokens.barUnifiedPadding * 2 + (c.attach === "floating" ? Tokens.space2 : 0));
        return Math.ceil(Tokens.cayHeight + Tokens.space2);
    }
    // The cays' distance from the screen edge (rounding goes on the inner side).
    function edgeGap(c) {
        if (!c)
            return Tokens.space2;
        if (c.style === "unified" || c.style === "dock") {
            const inset = c.attach === "floating" ? Tokens.space2 : 0;
            return inset + (rawThickness(c) - inset - Tokens.cayHeight) / 2;
        }
        return Tokens.space2;
    }
    // What the components reserve along one side of a monitor (the thickest that reserves).
    function reserve(screen, side) {
        if (!Config.monitor(screen).showBar)
            return 0;
        let r = 0;
        for (const c of components(screen))
            if (c.edge === side && c.reserve && c.visibility === "always")
                r = Math.max(r, thickness(c));
        return r;
    }
    // How far the components on a side reach in from its edge, shown or not, reserving or
    // not (edit mode keeps its islands clear of them).
    function coverOn(screen, side) {
        if (!Config.monitor(screen).showBar)
            return 0;
        let r = 0;
        for (const c of components(screen))
            if (c.edge === side)
                r = Math.max(r, thickness(c));
        return r;
    }
    // The same for components that are always shown (the Island keeps clear of them, or sits
    // in their line), and which one reaches furthest ("" for none).
    function shownCoverOn(screen, side) {
        return shownCover(screen, side).depth;
    }
    function shownCover(screen, side) {
        let r = 0, id = "";
        if (Config.monitor(screen).showBar)
            for (const c of components(screen))
                if (c.edge === side && c.visibility === "always" && thickness(c) > r) {
                    r = thickness(c);
                    id = c.id;
                }
        return { depth: r, id: id };
    }
    // The component that reserves a side (the thickest that reserves; "" for none).
    function reserver(screen, side) {
        if (!Config.monitor(screen).showBar)
            return "";
        let best = "", r = 0;
        for (const c of components(screen))
            if (c.edge === side && c.reserve && c.visibility === "always" && thickness(c) > r) {
                r = thickness(c);
                best = c.id;
            }
        return best;
    }
    // On this monitor, the component holding a cay ("" for none).
    function holder(screen, cayId) {
        return components(screen).find(c => c.cays.includes(cayId))?.id ?? "";
    }
    function hasOnAny(cayId) {
        return all.some(c => c.cays.includes(cayId));
    }
    function hasOn(screen, cayId) {
        return holder(screen, cayId) !== "";
    }
    // The component that holds the screen-wide parts (the power actions, search, the
    // overview's backdrop): the one with the Home cay, else the main one, else the hidden host.
    readonly property string hostId: "__host"
    function primary(screen) {
        return holder(screen, "navigator") || (all[0]?.id ?? hostId);
    }

    // A notch in a top bar is as deep as its cays (the backdrop, attached and unified).
    function notchDepth(screen) {
        const c = component(screen, reserver(screen, "top"));
        if (!c)
            return Tokens.space2 + Tokens.cayHeight;
        return c.style !== "separate" && c.attach === "attached" ? thickness(c) : (edgeGap(c) + Tokens.cayHeight) * scaleOf(c);
    }

    // ── changes ─────────────────────────────────────────────────
    function _save(list) {
        Config.options.bar.components = list.map(c => {
            const o = Object.assign({}, c);
            return o;
        });
    }
    function update(id, key, value, screen) {
        // An edge set for this monitor only stays this monitor's.
        if (key === "edge" && screen && all.find(c => c.id === id)?.edges[screen] !== undefined) {
            setEdgeOn(id, screen, value);
            return;
        }
        _save(all.map(c => c.id === id ? Object.assign({}, c, { [key]: value }) : c));
    }
    // Unified: one backdrop, attached to the edge (the look of the old "Unified bar").
    function setUnified(id, on) {
        _save(all.map(c => c.id === id ? Object.assign({}, c, { style: on ? "unified" : "separate", attach: on ? "attached" : c.attach }) : c));
    }
    function setCays(id, cays) {
        _save(all.map(c => c.id === id ? Object.assign({}, c, { cays: Array.from(cays) }) : c));
    }
    // Moves a cay from a component (fromId; "" for a new one) into a component's zone at an
    // index (among that zone's cays), in one write. A fit component keeps its cays in its first
    // zone. Home moves from wherever it is (it's on one bar only).
    function moveCay(cayId, fromId, toId, zone, index) {
        _save(all.map(c => {
            const off = c.id === fromId || c.id === toId || cayId === "navigator";
            let l = Array.from(c.cays).filter(x => !(off && x === cayId));
            if (c.id === toId) {
                while (l.filter(x => x === "|").length < 2)
                    l.push("|");
                const a = l.indexOf("|"), b = l.indexOf("|", a + 1);
                const z = c.width === "fit" ? "start" : zone;
                const lo = z === "start" ? 0 : z === "center" ? a + 1 : b + 1;
                const hi = z === "start" ? a : z === "center" ? b : l.length;
                l.splice(Math.max(lo, Math.min(hi, lo + index)), 0, cayId);
            }
            return Object.assign({}, c, { cays: l });
        }));
    }
    // A component's edge on one monitor only (Settings → Displays).
    function setEdgeOn(id, screen, edge) {
        _save(all.map(c => {
            if (c.id !== id)
                return c;
            const e = Object.assign({}, c.edges);
            e[screen] = edge;
            return Object.assign({}, c, { edges: e });
        }));
    }
    // Moves a component to an edge (and, fit, an alignment) on this monitor.
    function place(id, screen, edge, width, align) {
        _save(all.map(c => {
            if (c.id !== id)
                return c;
            const o = Object.assign({}, c, { width: width, align: align ?? c.align });
            if (c.edges[screen] !== undefined) {
                o.edges = Object.assign({}, c.edges);
                o.edges[screen] = edge;
            } else {
                o.edge = edge;
            }
            return o;
        }));
    }
    // Which places on an edge are free for a component: "full", or a fit "start" / "center" /
    // "end" (a full one takes the edge; fit ones one place each). `except` is one being moved.
    function freePlaces(screen, edge, except) {
        const here = components(screen).filter(c => c.edge === edge && c.id !== except);
        if (here.some(c => c.width === "full"))
            return [];
        const taken = here.map(c => c.align);
        const out = here.length === 0 ? ["full"] : [];
        for (const a of ["start", "center", "end"])
            if (!taken.includes(a))
                out.push(a);
        return out;
    }
    // Adds a preset; cays already on another component are left out. Returns the new id.
    // `place` is "full" or a fit "start" / "center" / "end"; without one it goes to the preset's
    // own place if that's free on `screen` (the caller's monitor; else the first one), else the
    // first free place. (No Monitors here: the login screen's build has no Hyprland.)
    function add(preset, edge, place, screen) {
        const p = presets[preset] ?? presets.empty;
        if (!edge) {
            const s = screen || (Quickshell.screens[0]?.name ?? "");
            const want = p.width === "full" ? "full" : (p.align ?? "center");
            const order = [p.edge].concat(edges.filter(e => e !== p.edge));
            for (const e of order) {
                const free = freePlaces(s, e, "");
                if (free.includes(want) || (want !== "full" && free.includes("full"))) {
                    edge = e;
                    place = want === "full" ? "full" : want;
                    break;
                }
                if (!edge && free.length > 0) {
                    edge = e;
                    place = free[0];
                }
            }
        }
        // Cays repeat across bars; only Home stays where it is.
        const used = new Set(hasOnAny("navigator") ? ["navigator"] : []);
        let n = all.length;
        while (ids.includes("c" + n))
            n++;
        const c = Object.assign({}, p, { id: "c" + n, preset: preset });
        delete c.name;
        delete c.icon;
        if (edge) c.edge = edge;
        if (place === "full") {
            c.width = "full";
        } else if (place) {
            c.width = "fit";
            c.align = place;
        }
        c.cays = p.cays.filter(x => x === "|" || !used.has(x));
        _save(all.concat([c]));
        return c.id;
    }
    // The main bar becomes a preset (Welcome → Your layout): its cays and look, on the
    // preset's edge everywhere. The other bars stay.
    function useMain(preset) {
        const p = presets[preset];
        if (!p)
            return;
        const c = Object.assign({}, p, { id: main?.id ?? "main", preset: preset, edges: {} });
        delete c.name;
        delete c.icon;
        c.cays = Array.from(p.cays);
        _save([c].concat(all.slice(1)));
    }
    function remove(id) {
        _save(all.filter(c => c.id !== id));
    }
}
