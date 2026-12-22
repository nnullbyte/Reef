import QtQuick
import QtQuick.Shapes
import qs.theme

// The moon in its phase (Sky, and the Moon detail card): the dark disc faintly lit
// (earthshine), the lit part bounded by the limb and the terminator (an ellipse whose width
// follows the phase), and an optional glow. phase: 0 new, 0.25 first quarter, 0.5 full,
// 0.75 last quarter. Waxing is lit on the right, as seen from the northern hemisphere;
// `south` mirrors it.
Item {
    id: root

    property real phase: 0.5
    property bool south: false
    property bool glow: true
    property real earthshine: 0.18
    readonly property real r: Math.min(width, height) / 2
    readonly property color disc: Tokens.weather.moon.disc
    readonly property color glowColor: Tokens.weather.moon.glow

    readonly property bool waxing: phase < 0.5
    // Terminator half-width, 0 at the quarters.
    readonly property real tx: Math.abs(Math.cos(phase * 2 * Math.PI)) * r
    readonly property bool gibbous: phase > 0.25 && phase < 0.75

    transform: Scale {
        origin.x: root.width / 2
        xScale: root.south ? -1 : 1
    }

    // Glow
    Shape {
        visible: root.glow
        anchors.centerIn: parent
        width: root.r * 6
        height: width
        preferredRendererType: Shape.CurveRenderer
        ShapePath {
            strokeWidth: -1
            strokeColor: "transparent"
            fillGradient: RadialGradient {
                centerX: root.r * 3
                centerY: root.r * 3
                centerRadius: root.r * 3
                focalX: root.r * 3
                focalY: root.r * 3
                GradientStop { position: 0; color: Qt.rgba(root.glowColor.r, root.glowColor.g, root.glowColor.b, 0.22) }
                GradientStop { position: 1; color: Qt.rgba(root.glowColor.r, root.glowColor.g, root.glowColor.b, 0) }
            }
            PathAngleArc {
                centerX: root.r * 3
                centerY: root.r * 3
                radiusX: root.r * 3
                radiusY: root.r * 3
                sweepAngle: 360
            }
        }
    }

    // Earthshine: the whole disc, dim.
    Rectangle {
        anchors.centerIn: parent
        width: root.r * 2
        height: width
        radius: root.r     // round in the Squared shape too
        color: root.disc
        opacity: root.earthshine
    }

    // The lit part: from the top along the lit limb to the bottom, then back up the
    // terminator (bulging toward the limb for a crescent, away from it when gibbous).
    Shape {
        anchors.centerIn: parent
        width: root.r * 2
        height: width
        preferredRendererType: Shape.CurveRenderer
        ShapePath {
            strokeWidth: -1
            strokeColor: "transparent"
            fillColor: root.disc
            startX: root.r
            startY: 0
            PathArc {
                x: root.r
                y: root.r * 2
                radiusX: root.r
                radiusY: root.r
                direction: root.waxing ? PathArc.Clockwise : PathArc.Counterclockwise
            }
            PathArc {
                x: root.r
                y: 0
                radiusX: Math.max(0.01, root.tx)
                radiusY: root.r
                // Waxing: a crescent's terminator bulges right (counterclockwise going up).
                direction: root.waxing === root.gibbous ? PathArc.Clockwise : PathArc.Counterclockwise
            }
        }
    }
}
