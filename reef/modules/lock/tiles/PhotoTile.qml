import QtQuick
import qs.theme
import qs.services
import qs.components

// The photo lock widget: a picture filling the tile (options.path, else the wallpaper).
LockTile {
    id: root

    readonly property string path: options.path || Config.options.look.wallpaper
    color: "transparent"
    Accessible.role: Accessible.Graphic
    Accessible.name: "Photo"

    ShapeImage {
        anchors.fill: parent
        shape: "squircle"
        source: root.live && root.path !== "" ? "file://" + root.path : ""
        icon: "image"
        color: Colors.surfaceContainerHigh
        iconColor: Colors.on.surfaceVariant
    }
}
