import QtQuick
import QtQuick.Shapes
import qs.theme
import qs.components

// A card on the Weather sky (SURFACES.md → Weather → Cards on the sky): glass tinted with the
// scene's shade at weather-card opacity (no blur), radius-xl, an optional label row (icon and
// text in on-weather-variant), and snow settled along its top edge (`snow` 0–1 of
// weather-snow-depth; Sky.settled). Content goes in the default slot, below the label.
Item {
    id: root

    property color shade: "black"
    property string icon: ""
    property string label: ""
    property real snow: 0
    property real padding: Tokens.space4
    default property alias content: slot.data
    readonly property alias body: slot
    readonly property color ink: Tokens.weather.onWeather
    readonly property color inkVariant: Tokens.weather.onWeatherVariant

    Rectangle {
        anchors.fill: parent
        radius: Tokens.radiusXl
        color: Qt.rgba(root.shade.r, root.shade.g, root.shade.b, Tokens.weatherCardOpacity)
    }

    Row {
        id: labelRow
        visible: root.label !== ""
        x: root.padding + Tokens.space1
        y: root.padding
        spacing: Tokens.space2
        Icon {
            visible: root.icon !== ""
            anchors.verticalCenter: parent.verticalCenter
            name: root.icon
            size: Tokens.iconSm
            color: root.inkVariant
        }
        StyledText {
            anchors.verticalCenter: parent.verticalCenter
            style: "labelLg"
            color: root.inkVariant
            text: root.label
        }
    }

    Item {
        id: slot
        x: root.padding
        y: labelRow.visible ? labelRow.y + labelRow.height + Tokens.space2 : root.padding
        width: root.width - root.padding * 2
        height: root.height - y - root.padding
    }

    // Snow on the top edge: a drift with an uneven crest, rounded into the corners.
    Shape {
        id: cap
        visible: root.snow > 0.02
        readonly property real depth: Tokens.weatherSnowDepth * root.snow
        x: Tokens.radiusXl * 0.4
        y: -depth
        width: root.width - Tokens.radiusXl * 0.8
        height: depth + Tokens.space1
        preferredRendererType: Shape.CurveRenderer
        ShapePath {
            strokeWidth: -1
            strokeColor: "transparent"
            fillColor: Tokens.weather.snow
            startX: 0
            startY: cap.height
            PathCurve { x: cap.width * 0.06; y: cap.depth * 0.45 }
            PathCurve { x: cap.width * 0.2; y: cap.depth * 0.15 }
            PathCurve { x: cap.width * 0.36; y: cap.depth * 0.5 }
            PathCurve { x: cap.width * 0.52; y: 0 }
            PathCurve { x: cap.width * 0.68; y: cap.depth * 0.4 }
            PathCurve { x: cap.width * 0.84; y: cap.depth * 0.1 }
            PathCurve { x: cap.width * 0.95; y: cap.depth * 0.5 }
            PathCurve { x: cap.width; y: cap.height }
        }
    }
}
