pragma Singleton
import QtQuick
import Quickshell
import qs.services

// The cay order as one list for CayOrder's chips: the start zone, "|", the end zone (the
// center zone is kept as it is). BarLayout's zones are the truth; this is a view of them
// until the zones editor (ZonesEditor) replaces the chips.
Singleton {
    id: root

    readonly property var all: CayRegistry.ids.filter(id => id !== "spacer")
    readonly property var labels: Object.assign({ "|": "Gap" }, CayRegistry.labels)
    readonly property var icons: Object.assign({ "|": "space_bar" }, CayRegistry.icons)

    readonly property string screen: Monitors.focused
    readonly property var zones: BarLayout.zones(screen)
    readonly property var order: zones.start.concat(["|"], zones.end)
    readonly property var shown: order

    function setShown(list) {
        const i = list.indexOf("|");
        BarLayout.setZones({ start: list.slice(0, i), center: zones.center, end: list.slice(i + 1) });
    }
}
