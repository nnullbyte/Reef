import QtQuick
import Quickshell
import qs.theme

// The blur behind an EdgeFillet on a frosted surface: its square minus the quarter circle,
// so nothing outside the concave curve is blurred. `at` is the fillet's top-left corner in
// window coordinates; `corner` and `size` as the EdgeFillet's.
//
//   FilletRegion { at: Qt.point(panel.x + fillet.x, fillet.y); corner: fillet.corner }
Region {
    id: root

    property point at
    property string corner: "topLeft"
    property real size: Tokens.radiusXl
    property bool shown: true
    // Frosted: Look → Transparency, or a bar component's own surface (Bar.qml).
    property bool frost: Colors.frosted
    // The window's own rect: off unless the fillet is wholly inside it (see FrostRegion).
    property rect bounds: Qt.rect(0, 0, 0, 0)
    readonly property bool within: bounds.width <= 0 || (at.x >= bounds.x && at.y >= bounds.y
        && at.x + size <= bounds.x + bounds.width && at.y + size <= bounds.y + bounds.height)
    readonly property bool on: frost && shown && within && size >= 1

    x: on ? Math.round(at.x) : 0
    y: on ? Math.round(at.y) : 0
    width: on ? Math.round(size) : 0
    height: on ? Math.round(size) : 0

    // The circle is centered on the square's corner opposite the solid one.
    Region {
        readonly property real cx: root.at.x + (root.corner === "topLeft" || root.corner === "bottomLeft" ? root.size : 0)
        readonly property real cy: root.at.y + (root.corner === "topLeft" || root.corner === "topRight" ? root.size : 0)
        shape: RegionShape.Ellipse
        intersection: Intersection.Subtract
        x: root.on ? Math.round(cx - root.size) : 0
        y: root.on ? Math.round(cy - root.size) : 0
        width: root.on ? Math.round(root.size * 2) : 0
        height: root.on ? Math.round(root.size * 2) : 0
    }
}
