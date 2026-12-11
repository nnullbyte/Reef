import QtQuick
import Quickshell
import qs.theme

// One frosted surface's blur, for its window's BackgroundEffect.blurRegion: a rounded
// rectangle in window coordinates (an item-based region doesn't follow its parents as they
// move, so callers bind the geometry), empty unless frosted and `shown`.
//
//   BackgroundEffect.blurRegion: Region {
//       FrostRegion { area: Qt.rect(panel.x + body.x, 0, body.width, body.height) }
//   }
Region {
    id: root

    property rect area
    property real cornerRadius: 0
    property bool shown: true
    // Frosted: Look → Transparency, or a bar component's own surface (Bar.qml).
    property bool frost: Colors.frosted
    // The window's own rect: the region is kept inside it. A region reaching past the surface
    // (a surface sliding off the screen edge) makes Hyprland blur the whole surface.
    property rect bounds: Qt.rect(0, 0, 0, 0)
    readonly property rect inside: {
        if (bounds.width <= 0 || bounds.height <= 0)
            return area;
        const x0 = Math.max(area.x, bounds.x), y0 = Math.max(area.y, bounds.y);
        const x1 = Math.min(area.x + area.width, bounds.x + bounds.width), y1 = Math.min(area.y + area.height, bounds.y + bounds.height);
        return Qt.rect(x0, y0, Math.max(0, x1 - x0), Math.max(0, y1 - y0));
    }
    readonly property bool on: frost && shown && inside.width >= 1 && inside.height >= 1

    x: on ? Math.round(inside.x) : 0
    y: on ? Math.round(inside.y) : 0
    width: on ? Math.round(inside.width) : 0
    height: on ? Math.round(inside.height) : 0
    radius: on ? Math.round(Math.min(cornerRadius, inside.width / 2, inside.height / 2)) : 0
}
