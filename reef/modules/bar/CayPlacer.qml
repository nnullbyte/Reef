import QtQuick
import qs.theme
import qs.components

// Places one cay on the bar (Bar.qml), for any edge. Two springs: `along` the bar (its
// place in its zone, from Bar.plan) and the `line` it rests on across the bar (the edge
// side of the cay: its bottom on the bottom edge, its left on the left…). The cay grows
// away from that line, so a Status menu or search grows into the screen whatever the edge,
// and changing edge flies the cays over (spatial-slow while Bar.flying). Along the bar an
// end-zone cay keeps its far end still while it grows, a center one grows both ways; on a
// side edge a cay never leaves the screen.
Item {
    id: root

    required property var bar
    required property Item cay
    required property string key
    // Strait's Dock: on the other edge.
    property bool onDock: false

    readonly property string edge: onDock ? bar.dockEdge : bar.edge
    readonly property bool vertical: edge === "left" || edge === "right"
    readonly property var p: bar.plan[key] ?? null
    readonly property bool placed: p !== null
    readonly property string zone: p?.zone ?? "start"

    visible: false

    Spring {
        id: along
        spec: root.bar.flying ? Motion.spatialSlow : Motion.spatialDefault
        target: root.p ? root.p.along : along.target
    }
    Spring {
        id: line
        spec: root.bar.flying ? Motion.spatialSlow : Motion.spatialDefault
        target: root.bar.edgeLine(root.edge, root.onDock)
    }

    Binding {
        target: root.cay
        property: "edge"
        value: root.edge
    }
    Binding {
        target: root.cay
        property: "vertical"
        value: root.vertical
    }
    Binding {
        target: root.cay
        property: "visible"
        value: false
        when: !root.placed
    }
    Binding {
        target: root.cay
        property: "x"
        value: {
            const c = root.cay;
            if (root.vertical)
                return root.edge === "left" ? line.value : line.value - c.width;
            if (root.zone === "end")
                return along.value + (c.targetWidth - c.width);
            if (root.zone === "center")
                return along.value + (c.targetWidth - c.width) / 2;
            return along.value;
        }
    }
    Binding {
        target: root.cay
        property: "y"
        value: {
            const c = root.cay;
            if (!root.vertical)
                return root.edge === "top" ? line.value : line.value - c.height;
            const rest = root.bar.restLength(root.key);
            const y = root.zone === "end" ? along.value + rest - c.height
                : root.zone === "center" ? along.value - (c.height - rest) / 2
                : along.value - Math.max(0, c.height - rest);
            return Math.max(Tokens.space2, Math.min(root.bar.height - Tokens.space2 - c.height, y));
        }
    }
}
