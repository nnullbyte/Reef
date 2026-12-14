import QtQuick
import qs.theme
import qs.services
import qs.components

// Clock home widget (screens/Home). Its own option picks the face: the analog clock, styled
// from Settings → Widgets → Clock (shape, numbers, ticks, second hand, date, face color), or
// a digital one (DigitalClock: the weather, the time and a date pill, well inside the
// shape) on the same shape and color.
Item {
    id: root

    readonly property var look: Config.options.home.clock
    property var options: ({})
    property string size: "medium"
    property bool interactive: true
    readonly property bool digital: options.face === "digital"
    // The edit outline is round, except around the squircle.
    readonly property real outlineRadius: look.shape === "squircle" ? Tokens.radiusLg : Tokens.pill(width)

    implicitWidth: Tokens.widgetClockSize
    implicitHeight: Tokens.widgetClockSize

    Accessible.role: Accessible.StaticText
    Accessible.name: "Clock, " + Time.time

    // Only the chosen face is built (the other would still load its fonts and readings).
    Loader {
        active: !root.digital
        sourceComponent: analog
    }
    Component {
        id: analog
        AnalogClock {
            size: Tokens.widgetClockSize
            shape: root.look.shape
            numbers: root.look.numbers
            ticks: root.look.ticks
            seconds: root.look.seconds
            date: root.look.date
            tone: root.look.color
        }
    }

    // ── digital ──
    readonly property string tone: look.color
    Loader {
        anchors.fill: parent
        active: root.digital
        sourceComponent: digitalFace
    }
    Component {
        id: digitalFace
        Item {
            ShapeItem {
                anchors.fill: parent
                radii: Shapes.sample(root.look.shape, width, height)
                color: root.tone === "primary" ? Colors.primaryContainer
                    : root.tone === "secondary" ? Colors.secondaryContainer
                    : root.tone === "tertiary" ? Colors.tertiaryContainer : Colors.surfaceContainerHigh
            }
            DigitalClock {
                anchors.fill: parent
                size: Tokens.widgetClockSize
                shape: root.look.shape
                date: root.look.date
                ink: root.tone === "primary" ? Colors.on.primaryContainer
                    : root.tone === "secondary" ? Colors.on.secondaryContainer
                    : root.tone === "tertiary" ? Colors.on.tertiaryContainer : Colors.on.surface
                softInk: root.tone === "surface" ? Colors.on.surfaceVariant : ink
                accent: root.tone === "tertiary" ? Colors.tertiary : root.tone === "secondary" ? Colors.secondary : Colors.primary
                onAccent: root.tone === "tertiary" ? Colors.on.tertiary : root.tone === "secondary" ? Colors.on.secondary : Colors.on.primary
            }
        }
    }
}
