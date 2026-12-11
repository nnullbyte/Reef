pragma Singleton
import QtQuick
import Quickshell
import qs.theme

// The bar's components (SURFACES.md → Bars and components): the things along the screen's
// edges that hold cays. Today's bar is one of them, the **main** one: the first in the list.
// A monitor can have several (a menu bar on top and a dock at the bottom). Each has:
//   edge        bottom | top | left | right (the main one's is per monitor: monitors.<output>.barPosition)
//   width       full (runs the whole edge, cays in three zones) | fit (as long as its cays, one group)
//   align       start | center | end (a fit component's place on its edge)
//   attach      floating (space-2 from the edge, rounded all round) | attached (flush, joined by fillets)
//   style       separate (the cays are pills) | unified (one backdrop behind them)
//   surface     theme (Look → Transparency) | solid | frosted | clear (no fill)
//   visibility  always | windows (hides while the workspace has windows) | auto (hides until pointed at)
//   reserve     windows keep out of its strip
//   cays        its cays in three zones split by "|" (BarCays)
// Config.options.bar.components holds the list (one layout for every monitor for now).
// A cay is on at most one component of a monitor (Spaces excepted). Changes apply live.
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
                cays: ["menu", "helm", "|", "|", "flotsam", "wifi", "bluetooth", "sound", "battery", "date", "clock"] },
            dock: { name: "Dock", icon: "dock_to_bottom", edge: "bottom", width: "fit", align: "center", attach: "floating", style: "unified", surface: "frosted", visibility: "windows", reserve: false,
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
        if (!["separate", "unified"].includes(o.style)) o.style = "separate";
        if (!["theme", "solid", "frosted", "clear"].includes(o.surface)) o.surface = "theme";
        if (!["always", "windows", "auto"].includes(o.visibility)) o.visibility = "always";
        o.reserve = o.reserve !== false;
        o.cays = Array.from(o.cays ?? []);
        return o;
    }

    // Every component as saved (Config), normalized, with a cay kept only on the first one
    // that lists it.
    readonly property var all: {
        const raw = Array.from(Config.options.bar.components ?? []);
        const list = (raw.length > 0 ? raw : [defaults]).map((c, i) => normalize(c, i));
        const seen = new Set();
        for (const c of list) {
            c.cays = c.cays.filter(id => {
                if (id === "|")
                    return true;
                if (seen.has(id))
                    return false;
                seen.add(id);
                return true;
            });
        }
        return list;
    }
    readonly property var main: all[0]
    readonly property var ids: all.map(c => c.id)

    // The components on a monitor: the main one on the monitor's own edge (Settings → Displays).
    function components(screen) {
        const m = Config.monitor(screen);
        return all.map((c, i) => i === 0 ? Object.assign({}, c, { edge: m.barPosition }) : c);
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
        const base = presets[c.preset]?.name ?? "Bar";
        const same = all.filter(x => (presets[x.preset]?.name ?? "Bar") === base);
        return same.length > 1 ? `${base} ${same.indexOf(c) + 1}` : base;
    }
    function iconOf(id) {
        const c = all.find(x => x.id === id);
        return presets[c?.preset]?.icon ?? "bottom_panel_open";
    }

    // ── geometry ────────────────────────────────────────────────
    // What a component takes across its edge (whole pixels): its cays and their gap from the
    // edge, and for a unified one its backdrop (floating, space-2 off the edge too).
    function thickness(c) {
        if (!c)
            return 0;
        if (c.style === "unified")
            return Math.ceil(Tokens.cayHeight + Tokens.barUnifiedPadding * 2 + (c.attach === "floating" ? Tokens.space2 : 0));
        return Math.ceil(Tokens.cayHeight + Tokens.space2);
    }
    // The cays' distance from the screen edge (rounding goes on the inner side).
    function edgeGap(c) {
        if (!c)
            return Tokens.space2;
        if (c.style === "unified") {
            const inset = c.attach === "floating" ? Tokens.space2 : 0;
            return inset + (thickness(c) - inset - Tokens.cayHeight) / 2;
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
    function hasOn(screen, cayId) {
        return holder(screen, cayId) !== "";
    }
    // The component that holds the screen-wide parts (the power actions, search, the
    // overview's backdrop): the one with the Home cay, else the main one.
    function primary(screen) {
        return holder(screen, "navigator") || (all[0]?.id ?? "");
    }

    // A notch in a top bar is as deep as its cays (the backdrop, attached and unified).
    function notchDepth(screen) {
        const c = component(screen, reserver(screen, "top"));
        if (!c)
            return Tokens.space2 + Tokens.cayHeight;
        return c.style === "unified" && c.attach === "attached" ? thickness(c) : edgeGap(c) + Tokens.cayHeight;
    }

    // ── changes ─────────────────────────────────────────────────
    function _save(list) {
        Config.options.bar.components = list.map(c => {
            const o = Object.assign({}, c);
            return o;
        });
    }
    function update(id, key, value, screen) {
        // The main component's edge is per monitor.
        if (key === "edge" && isMain(id) && screen) {
            Config.setMonitor(screen, "barPosition", value);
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
    // Adds a preset; cays already on another component are left out. Returns the new id.
    function add(preset, edge, align) {
        const p = presets[preset] ?? presets.empty;
        const used = new Set();
        for (const c of Array.from(all))
            for (const x of Array.from(c.cays))
                if (x !== "|")
                    used.add(x);
        let n = all.length;
        while (ids.includes("c" + n))
            n++;
        const c = Object.assign({}, p, { id: "c" + n, preset: preset });
        delete c.name;
        delete c.icon;
        if (edge) c.edge = edge;
        if (align) c.align = align;
        c.cays = p.cays.filter(x => x === "|" || !used.has(x));
        _save(all.concat([c]));
        return c.id;
    }
    // The main component can't be removed (it's the bar Settings → Displays places).
    function remove(id) {
        if (isMain(id))
            return;
        _save(all.filter(c => c.id !== id));
    }
}
