import QtQuick
import Quickshell.Widgets
import qs.theme
import qs.services
import qs.components

// Photo home widget: a picture (its option, chosen in edit mode's Widget card) clipped to a
// shape: a square with radius-2xl corners, a cookie or a circle. Without one, an image
// glyph on secondary-container.
Item {
    id: root

    property var options: ({})
    property string size: "medium"
    property bool interactive: true
    readonly property string shape: options.shape ?? "squircle"
    readonly property real outlineRadius: shape === "squircle" ? Tokens.radius2xl : Tokens.pill(width)

    implicitWidth: Tokens.widgetPhotoSize
    implicitHeight: Tokens.widgetPhotoSize

    Accessible.role: Accessible.Graphic
    Accessible.name: I18n.tr("Photo")

    ShapeImage {
        anchors.fill: parent
        visible: root.shape !== "squircle"
        shape: root.shape
        source: root.options.path && root.shape !== "squircle" ? "file://" + root.options.path : ""
        color: Colors.secondaryContainer
        icon: "image"
        iconSize: Tokens.widgetWeatherIcon
        iconColor: Colors.on.secondaryContainer
    }

    ClippingRectangle {
        anchors.fill: parent
        visible: root.shape === "squircle"
        radius: Tokens.radius2xl
        color: Colors.secondaryContainer

        Icon {
            anchors.centerIn: parent
            visible: picture.status !== Image.Ready
            name: "image"
            size: Tokens.widgetWeatherIcon
            color: Colors.on.secondaryContainer
        }
        Image {
            id: picture
            anchors.fill: parent
            // Not before it has a size: a sourceSize of 0 decodes the picture at full size.
            source: root.options.path && root.shape === "squircle" && width > 0 && height > 0 ? "file://" + root.options.path : ""
            fillMode: Image.PreserveAspectCrop
            asynchronous: true
            sourceSize.width: width * 2
            sourceSize.height: height * 2
        }
    }
}
