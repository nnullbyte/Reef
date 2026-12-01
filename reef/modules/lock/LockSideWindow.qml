import QtQuick
import QtQuick.Effects
import qs.theme
import qs.services
import qs.components

// A side window of the windowed password stage (SURFACES.md → Lock screen → Windowed): a
// radius-2xl card lock-window-gap beside the middle window, holding lock widgets
// (tiles/, services/LockWidgets) on a two-column grid of lock-cell cells, packed first-fit in
// the order Settings gives (lock.windows.left / right), lock-rows rows at most. Its height
// fits the rows used.
//
// The widgets load the first time the window is wanted (`load`) and stay until the lock
// lifts; they read their services only while the window is open (`open`). Opening pops them
// in one after another (spatial-bouncy).
Item {
    id: root

    property string side: "left"
    property bool load: false
    property bool open: false

    readonly property var packed: LockWidgets.pack(LockWidgets.entries(side))
    readonly property real pad: Tokens.space4
    readonly property real gap: Tokens.space3
    readonly property real cell: Tokens.lockCell

    width: Tokens.lockSideWidth
    height: packed.rows * cell + Math.max(0, packed.rows - 1) * gap + pad * 2
    visible: packed.tiles.length > 0

    onOpenChanged: if (open) {
        for (let i = 0; i < tiles.count; i++)
            tiles.itemAt(i)?.popIn(i);
    }

    RectangularShadow {
        anchors.fill: parent
        radius: Tokens.radius2xl
        offset.x: Colors.shadowFloat.x
        offset.y: Colors.shadowFloat.y
        blur: Colors.shadowFloat.blur
        color: Colors.shadowFloat.color
        cached: true
    }
    Rectangle {
        anchors.fill: parent
        radius: Tokens.radius2xl
        color: Colors.chrome(Colors.surfaceContainerLow)
        border.width: Colors.frosted ? 1 : 0
        border.color: Colors.frostEdge
    }

    Repeater {
        id: tiles
        model: root.packed.tiles

        Item {
            id: tile
            required property var modelData
            required property int index
            readonly property var entry: modelData.entry

            x: root.pad + modelData.col * (root.cell + root.gap)
            y: root.pad + modelData.row * (root.cell + root.gap)
            width: modelData.cols * root.cell + (modelData.cols - 1) * root.gap
            height: modelData.rows * root.cell + (modelData.rows - 1) * root.gap

            function popIn(i) {
                pop.restartFrom(-i * 0.3);
            }
            Spring {
                id: pop
                spec: Motion.spatialBouncy
                target: 1
            }
            scale: 0.7 + 0.3 * pop.value
            opacity: Math.max(0, Math.min(1, pop.value * 1.5))

            Loader {
                anchors.fill: parent
                active: root.load
                asynchronous: true
                source: Qt.resolvedUrl(({
                        weather: "tiles/WeatherTile.qml",
                        media: "tiles/MediaTile.qml",
                        notifications: "tiles/NotificationsTile.qml",
                        photo: "tiles/PhotoTile.qml",
                        calendar: "tiles/CalendarTile.qml",
                        network: "tiles/NetworkTile.qml"
                    })[tile.entry.kind] ?? "tiles/MeterTile.qml")
                onLoaded: {
                    item.size = Qt.binding(() => tile.entry.size);
                    item.options = Qt.binding(() => tile.entry.options);
                    item.live = Qt.binding(() => root.open);
                    if (item.kind !== undefined)
                        item.kind = tile.entry.kind;
                }
            }
        }
    }
}
