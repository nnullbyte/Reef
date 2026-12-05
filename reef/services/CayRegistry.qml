pragma Singleton
import QtQuick
import Quickshell

// The bar's twelve cays (SURFACES.md → Bar → Zones and cays): their names, glyphs (for
// the zones editor) and whether one can appear twice (only Spacer). Bar.qml maps the ids
// to its cay items; BarLayout places them in zones.
Singleton {
    id: root

    readonly property var ids: ["dock", "navigator", "workspaces", "spotlight", "status", "clock",
        "flotsam", "helm", "sonar", "lagoon", "shanty", "spacer"]

    readonly property var labels: ({
            dock: "Dock",
            navigator: "Navigator",
            workspaces: "Workspaces",
            spotlight: "Spotlight",
            status: "Status",
            clock: "Clock",
            flotsam: "Flotsam",
            helm: "Helm",
            sonar: "Sonar",
            lagoon: "Lagoon",
            shanty: "Shanty",
            spacer: "Spacer",
            island: "Island"
        })
    readonly property var icons: ({
            dock: "apps",
            navigator: "explore",
            workspaces: "filter_1",
            spotlight: "music_note",
            status: "wifi",
            clock: "schedule",
            flotsam: "widgets",
            helm: "web_asset",
            sonar: "monitoring",
            lagoon: "toggle_on",
            shanty: "lyrics",
            spacer: "space_bar",
            island: "lock"
        })

    function known(id) {
        return ids.includes(id);
    }
    function repeats(id) {
        return id === "spacer";
    }

    // A zones object made whole: known ids only, no duplicates (but Spacer), three lists.
    function sanitize(z) {
        const seen = {};
        const out = { start: [], center: [], end: [] };
        for (const k of ["start", "center", "end"]) {
            for (const id of Array.from(z?.[k] ?? [])) {
                if (!known(id) || (seen[id] && !repeats(id)))
                    continue;
                seen[id] = true;
                out[k].push(id);
            }
        }
        return out;
    }
}
