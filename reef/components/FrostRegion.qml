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
    readonly property bool on: Colors.frosted && shown && area.width > 0 && area.height > 0

    x: on ? Math.round(area.x) : 0
    y: on ? Math.round(area.y) : 0
    width: on ? Math.round(area.width) : 0
    height: on ? Math.round(area.height) : 0
    radius: on ? Math.round(Math.min(cornerRadius, area.width / 2, area.height / 2)) : 0
}
