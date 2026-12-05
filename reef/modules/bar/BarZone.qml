import QtQuick
import Quickshell
import Quickshell.Wayland
import qs.services

// What the bar reserves on one edge of a monitor (BarLayout.reservedOn): an empty,
// click-through layer surface whose only job is its exclusive zone. The bar itself is one
// full-screen surface that never resizes (Hyprland would send a resting pointer a leave
// and no enter), so it can't reserve per edge; and Strait reserves on two edges.
PanelWindow {
    id: root

    required property ShellScreen modelData
    required property string side
    screen: modelData

    readonly property real size: BarLayout.reservedOn(modelData?.name ?? "", side)

    anchors {
        top: side !== "bottom"
        bottom: side !== "top"
        left: side !== "right"
        right: side !== "left"
    }
    implicitWidth: side === "left" || side === "right" ? Math.max(1, size) : 1
    implicitHeight: side === "top" || side === "bottom" ? Math.max(1, size) : 1
    exclusiveZone: size
    color: "transparent"
    mask: Region {}
    WlrLayershell.layer: WlrLayer.Bottom
    WlrLayershell.namespace: "reef-bar-zone"
}
