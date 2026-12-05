pragma Singleton
import QtQuick
import Quickshell
import qs.theme

// The bar as each monitor has it (SURFACES.md → Bar): its edge, style, behavior and
// zones, resolved from Config (global defaults, per-monitor overrides) and the style's
// own default layout. Everything that places itself around the bar (the Island, the
// control center, the OSD, toasts, edit mode, the overview) asks here, not Config.
Singleton {
    id: root

    readonly property var b: Config.options.bar

    function _m(screen) {
        return Config.monitor(screen ?? "");
    }

    function style(screen) {
        const s = _m(screen).barStyle || b.style;
        return BarStyles.ids.includes(s) ? s : "cays";
    }
    function info(screen) {
        return BarStyles.info(style(screen));
    }
    // The edge the bar's main cays sit on. Strait puts its controls on strait.controlsEdge.
    function edge(screen) {
        if (style(screen) === "strait")
            return _valid(b.strait.controlsEdge) ? b.strait.controlsEdge : "top";
        const e = _m(screen).barEdge;
        return _valid(e) ? e : "bottom";
    }
    function _valid(e) {
        return e === "bottom" || e === "top" || e === "left" || e === "right";
    }
    function opposite(e) {
        return { bottom: "top", top: "bottom", left: "right", right: "left" }[e] ?? "bottom";
    }
    // Strait's Dock edge (or "" in any other style).
    function dockEdge(screen) {
        return style(screen) === "strait" ? opposite(edge(screen)) : "";
    }
    function vertical(e) {
        return e === "left" || e === "right";
    }
    function behavior(screen) {
        const v = _m(screen).barBehavior || b.behavior;
        return v === "dodge" || v === "autohide" ? v : "always";
    }
    function dockBehavior(screen) {
        const v = b.strait.dockBehavior;
        return v === "dodge" || v === "autohide" ? v : "always";
    }
    function shown(screen) {
        return _m(screen).showBar;
    }
    // Is any edge of the bar on this side (Strait has two)?
    function on(screen, side) {
        if (!shown(screen))
            return false;
        return edge(screen) === side || dockEdge(screen) === side;
    }

    // The zones as shown: the user's once edited, else the style's default for the edge.
    function zones(screen) {
        if (b.layoutEdited && b.zones && (b.zones.start || b.zones.center || b.zones.end))
            return CayRegistry.sanitize(b.zones);
        return CayRegistry.sanitize(BarStyles.layout(style(screen), edge(screen)));
    }
    function has(screen, id) {
        const z = zones(screen);
        return z.start.includes(id) || z.center.includes(id) || z.end.includes(id);
    }
    function setZones(z) {
        b.zones = CayRegistry.sanitize(z);
        b.layoutEdited = true;
    }
    function resetZones() {
        b.layoutEdited = false;
        b.zones = ({});
    }

    // What the main edge reserves (0 when it hides: Dodge, Auto-hide).
    function thickness(screen) {
        return BarStyles.thickness(style(screen));
    }
    function reserved(screen) {
        return shown(screen) && behavior(screen) === "always" ? thickness(screen) : 0;
    }
    // What the bar reserves on one side of the screen.
    function reservedOn(screen, side) {
        if (!shown(screen))
            return 0;
        if (edge(screen) === side)
            return reserved(screen);
        if (dockEdge(screen) === side)
            return dockBehavior(screen) === "always" ? Tokens.cayHeight + Tokens.space2 : 0;
        return 0;
    }

    // ── the Island slot (bar on top) ────────────────────────────
    // The Island sits in the middle of the center zone, always shown, when the bar's
    // (controls) edge is the top, it's always there (behavior Always) and the Island is on.
    function islandSlot(screen) {
        const m = _m(screen);
        return m.showBar && m.showIsland && edge(screen) === "top" && behavior(screen) === "always";
    }
    // Floating styles keep it in line with the cays; flush ones hang it as a notch.
    function notch(screen) {
        return islandSlot(screen) && info(screen).flush;
    }
    // The Island's resting width and its second-activity circle, per monitor (the Island
    // publishes them, the bar leaves that room in its center zone).
    property var islandWidths: ({})
    property var islandExtras: ({})
    function setIslandWidth(screen, w, extra) {
        if (islandWidths[screen] === w && islandExtras[screen] === extra)
            return;
        const a = Object.assign({}, islandWidths);
        a[screen] = w;
        islandWidths = a;
        const e = Object.assign({}, islandExtras);
        e[screen] = extra;
        islandExtras = e;
    }
    // The cay line's middle, from the top edge, for the Island in the slot.
    function slotCenter(screen) {
        const s = style(screen);
        return info(screen).flush ? BarStyles.thickness(s) / 2 : BarStyles.edgeGap(s, false) + Tokens.cayHeight / 2;
    }

    // ── live state the bar publishes ───────────────────────────
    // Per monitor: Sandbar beached (a window touches it), and whether the bar is out
    // (Dodge and Auto-hide slide it away).
    property var beached: ({})
    property var revealed: ({})
    function setState(map, screen, v) {
        if (root[map][screen] === v)
            return;
        const a = Object.assign({}, root[map]);
        a[screen] = v;
        root[map] = a;
    }
}
