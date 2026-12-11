import QtQuick
import Quickshell
import Quickshell.Wayland
import qs.services

// Keeps windows out of the bar's strip on one side of a monitor (BarLayout.reserve): an
// invisible 1px surface on that edge with the exclusive zone. The components draw on their own
// full-screen surfaces, which ignore every reservation; reserving here instead means two
// components on one edge don't stack their zones, and a top and a bottom bar don't shrink
// each other's surfaces. Click-through (empty mask).
PanelWindow {
    id: root

    required property ShellScreen modelData
    required property string side
    screen: modelData

    anchors {
        top: root.side !== "bottom"
        bottom: root.side !== "top"
        left: root.side !== "right"
        right: root.side !== "left"
    }
    implicitWidth: 1
    implicitHeight: 1
    exclusiveZone: BarLayout.reserve(modelData?.name ?? "", side)
    color: "transparent"
    mask: Region {}
    WlrLayershell.layer: WlrLayer.Top
    WlrLayershell.namespace: "reef-bar-reserve"
}
