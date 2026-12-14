import QtQuick
import Quickshell
import Quickshell.Wayland
import qs.theme
import qs.services
import qs.components

// The visualizer strip under the main bar (Settings → Home & widgets → Visualizer → Under the
// bar; per monitor in Displays): see-through bars along the bar's inner side, rising away
// from it, visualizer-strip-height deep. On the desktop layer (behind windows) or above them
// (visualizer.layer); it never takes clicks or reserves room.
PanelWindow {
    id: root

    required property ShellScreen modelData
    screen: modelData
    readonly property string screenName: modelData?.name ?? ""
    readonly property string edge: BarLayout.firstEdge(screenName)
    readonly property var comp: BarLayout.components(screenName)[0] ?? null
    readonly property bool vertical: edge === "left" || edge === "right"
    readonly property var options: Config.options.visualizer

    anchors {
        top: root.edge !== "bottom"
        bottom: root.edge !== "top"
        left: root.edge !== "right"
        right: root.edge !== "left"
    }
    margins {
        top: root.edge === "top" ? BarLayout.thickness(root.comp) : 0
        bottom: root.edge === "bottom" ? BarLayout.thickness(root.comp) : 0
        left: root.edge === "left" ? BarLayout.thickness(root.comp) : 0
        right: root.edge === "right" ? BarLayout.thickness(root.comp) : 0
    }
    implicitWidth: Tokens.visualizerStripHeight
    implicitHeight: Tokens.visualizerStripHeight
    exclusionMode: ExclusionMode.Ignore
    color: "transparent"
    mask: Region {}
    WlrLayershell.layer: options.layer === "above" ? WlrLayer.Top : WlrLayer.Bottom
    WlrLayershell.namespace: "reef-visualizer"

    function colorOf(name) {
        return name === "secondary" ? Colors.secondary : name === "tertiary" ? Colors.tertiary : name === "surface" ? Colors.on.surface : Colors.primary;
    }

    // Drawn across, then turned for a bar on the left or right.
    VisualizerBars {
        anchors.centerIn: parent
        width: root.vertical ? parent.height : parent.width
        height: root.vertical ? parent.width : parent.height
        rotation: root.edge === "left" ? 90 : root.edge === "right" ? -90 : 0
        anchorEdge: root.edge === "bottom" ? "bottom" : "top"
        style: root.options.style
        color: root.colorOf(root.options.color)
        fromArtwork: root.options.color === "artwork"
        // Gone while nothing plays (a resting line across the screen is only noise).
        opacity: Math.max(0.2, Math.min(1, root.options.opacity)) * shown.value
        Spring {
            id: shown
            spec: Motion.effectsDefault
            target: Visualizer.running ? 1 : 0
        }
    }
}
