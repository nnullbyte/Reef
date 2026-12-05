pragma Singleton
import QtQuick
import Quickshell
import qs.theme

// The eight bar styles as data (SURFACES.md → Bar → Styles). A style is how the cays are
// drawn, never what they are: the cay components are shared and take a few variants
// (bare, compact, buoy, vertical). Each style says:
//   flush     a backdrop against the edge (Atoll, Shoreline, Jetty) rather than floating
//   pills     the cays are separate pills (else bare items on one surface)
//   beaches   floating, but goes flush when a window touches it (Sandbar)
//   buoys     cays rest as circles and bloom on hover (Buoys)
//   layout    its default zones, used until the user edits them (bar.layoutEdited)
Singleton {
    id: root

    readonly property var ids: ["cays", "atoll", "sandbar", "harbor", "shoreline", "jetty", "strait", "buoys"]

    readonly property var styles: ({
            cays: {
                label: "Cays", icon: "view_column",
                flush: false, pills: true,
                layout: { start: ["dock", "navigator", "spotlight"], center: [], end: ["clock", "status"] }
            },
            atoll: {
                label: "Atoll", icon: "call_to_action",
                flush: true, pills: true,
                layout: { start: ["dock", "navigator", "spotlight"], center: [], end: ["clock", "status"] }
            },
            sandbar: {
                label: "Sandbar", icon: "horizontal_rule",
                flush: false, pills: false, beaches: true,
                layout: { start: ["navigator", "dock"], center: ["spotlight"], end: ["clock", "status"] }
            },
            harbor: {
                label: "Harbor", icon: "anchor",
                flush: false, pills: true, harbor: true,
                layout: { start: [], center: ["navigator", "dock", "clock", "status"], end: [] }
            },
            shoreline: {
                label: "Shoreline", icon: "power_input",
                flush: true, pills: false, slim: true,
                layout: { start: ["navigator", "helm"], center: ["clock"], end: ["flotsam", "status"] }
            },
            jetty: {
                label: "Jetty", icon: "view_agenda",
                flush: true, pills: false, jetty: true,
                layout: { start: ["spotlight"], center: ["navigator", "dock"], end: ["flotsam", "clock", "status"] }
            },
            strait: {
                label: "Strait", icon: "vertical_align_center",
                flush: false, pills: true, strait: true,
                layout: { start: ["navigator"], center: [], end: ["spotlight", "clock", "status"] }
            },
            buoys: {
                label: "Buoys", icon: "bubble_chart",
                flush: false, pills: true, buoys: true,
                layout: { start: ["navigator", "workspaces", "dock"], center: ["spotlight"], end: ["clock", "status"] }
            }
        })

    function info(id) {
        return styles[id] ?? styles.cays;
    }

    // The style's default layout for an edge. On top the Island takes the center, so the
    // layout leaves Spotlight out, and a lone center Clock docks to Status.
    function layout(id, edge) {
        const l = info(id).layout;
        const z = { start: l.start.slice(), center: l.center.slice(), end: l.end.slice() };
        if (edge !== "top")
            return z;
        for (const k of ["start", "center", "end"])
            z[k] = z[k].filter(c => c !== "spotlight");
        if (z.center.length === 1 && z.center[0] === "clock" && z.end.includes("status")) {
            z.center = [];
            z.end.splice(z.end.indexOf("status"), 0, "clock");
        }
        return z;
    }

    // How far the bar reaches from its edge, which is what it reserves while it's shown.
    function thickness(id) {
        const s = info(id);
        if (s.slim)
            return Tokens.barShorelineHeight;
        if (s.harbor)
            return Tokens.barHarborDockHeight + Tokens.space2;
        if (s.flush)
            return Tokens.cayHeight + Tokens.barUnifiedPadding * 2;
        return Tokens.cayHeight + Tokens.space2;
    }
    // The cays' distance from the screen edge (across the bar).
    function edgeGap(id, beached) {
        const s = info(id);
        if (s.slim)
            return (Tokens.barShorelineHeight - Tokens.cayHeight) / 2;
        if (s.flush || beached)
            return Tokens.barUnifiedPadding;
        return Tokens.space2;
    }
}
