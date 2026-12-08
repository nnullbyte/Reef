import QtQuick
import QtQuick.Shapes
import qs.theme
import qs.services

// Dive's crosshair: a dot, cross, circle or T in the chosen color over a dark outline,
// dive-crosshair × its scale. Drawn by the overlay at the screen's center; it takes no input.
Item {
    id: root

    property string shape: Dive.crosshair.shape
    property string tone: Dive.crosshair.color
    property real scaleFactor: Dive.crosshair.scale

    readonly property real size: Tokens.diveCrosshair * Math.max(0.5, Math.min(3, scaleFactor))
    readonly property real stroke: Tokens.diveCrosshairStroke
    readonly property color color: tone === "white" ? Colors.crosshairWhite : tone === "green" ? Colors.crosshairGreen
        : tone === "red" ? Colors.crosshairRed : Colors.primary

    width: size
    height: size
    Accessible.ignored: true

    // The lines of each shape, in a 0..1 box; the circle and the dot are drawn apart.
    readonly property var lines: ({
        cross: [[0.5, 0, 0.5, 0.35], [0.5, 0.65, 0.5, 1], [0, 0.5, 0.35, 0.5], [0.65, 0.5, 1, 0.5]],
        t: [[0.5, 0.65, 0.5, 1], [0, 0.5, 0.35, 0.5], [0.65, 0.5, 1, 0.5]],
        circle: [],
        dot: []
    })[shape] ?? []

    Repeater {
        model: [{ w: root.stroke + 2, c: Colors.crosshairOutline, o: 0.6 }, { w: root.stroke, c: root.color, o: 1 }]
        Shape {
            id: layer
            required property var modelData
            anchors.fill: parent
            opacity: modelData.o
            preferredRendererType: Shape.CurveRenderer
            ShapePath {
                strokeColor: layer.modelData.c
                strokeWidth: layer.modelData.w
                fillColor: "transparent"
                capStyle: ShapePath.RoundCap
                PathMultiline {
                    paths: root.lines.map(l => [Qt.point(l[0] * root.size, l[1] * root.size), Qt.point(l[2] * root.size, l[3] * root.size)])
                }
            }
            ShapePath {
                strokeColor: root.shape === "circle" ? layer.modelData.c : "transparent"
                strokeWidth: layer.modelData.w
                fillColor: "transparent"
                PathAngleArc {
                    centerX: root.size / 2
                    centerY: root.size / 2
                    radiusX: root.size / 2 - root.stroke
                    radiusY: radiusX
                    startAngle: 0
                    sweepAngle: 360
                }
            }
            ShapePath {
                strokeColor: root.shape === "dot" ? layer.modelData.c : "transparent"
                fillColor: root.shape === "dot" || root.shape === "circle" ? layer.modelData.c : "transparent"
                strokeWidth: layer.modelData.w
                PathAngleArc {
                    centerX: root.size / 2
                    centerY: root.size / 2
                    radiusX: root.stroke
                    radiusY: radiusX
                    startAngle: 0
                    sweepAngle: 360
                }
            }
        }
    }
}
