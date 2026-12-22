import QtQuick
import qs.theme
import qs.services
import qs.components
import qs.modules.lock

// Clock home widget (screens/Home). Its own option picks the face: the analog clock, styled
// from Settings → Widgets → Clock (shape, numbers, ticks, second hand, date, face color), or
// a digital one (DigitalClock: the weather, the time and a date pill, well inside the
// shape) on the same shape and color, or one of the lock screen's expressive clocks (Pixel,
// Inflate, Metro, Overlap, Thin, Line: LockClock, alive the same way), straight on the
// wallpaper with no shape, scaled to fit, in the clock's color.
Item {
    id: root

    readonly property var look: Config.options.home.clock
    property var options: ({})
    property string size: "medium"
    property bool interactive: true
    readonly property bool digital: options.face === "digital"
    // Its own shape, else Settings → Widgets → Clock's.
    readonly property string shape: options.shape || look.shape
    readonly property bool expressive: ["pixel", "inflate", "metro", "overlap", "thin", "line"].includes(options.face)
    // The edit outline is round, except around the squircle (and square around a bare clock).
    readonly property real outlineRadius: expressive ? Tokens.radiusXl : shape === "squircle" ? Tokens.radiusLg : Tokens.pill(width)

    implicitWidth: Tokens.widgetClockSize
    implicitHeight: Tokens.widgetClockSize

    Accessible.role: Accessible.StaticText
    Accessible.name: I18n.tr("Clock, %1", Time.time)

    // Only the chosen face is built (the other would still load its fonts and readings).
    Loader {
        active: !root.digital && !root.expressive
        sourceComponent: analog
    }

    // ── expressive (the lock screen's clocks) ──
    Loader {
        anchors.fill: parent
        active: root.expressive
        sourceComponent: Item {
            LockClock {
                id: big
                anchors.centerIn: parent
                width: implicitWidth
                height: implicitHeight
                style: root.options.face
                // surface → the lock clock's neutral tone
                tone: root.look.color === "surface" ? "neutral" : root.look.color
                date: root.look.date
                scale: Math.min(parent.width / Math.max(1, implicitWidth), parent.height / Math.max(1, implicitHeight)) * Tokens.widgetClockExpressiveFill
            }
        }
    }
    Component {
        id: analog
        AnalogClock {
            size: Tokens.widgetClockSize
            shape: root.shape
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
                radii: Shapes.sample(root.shape, width, height)
                color: root.tone === "primary" ? Colors.primaryContainer
                    : root.tone === "secondary" ? Colors.secondaryContainer
                    : root.tone === "tertiary" ? Colors.tertiaryContainer : Colors.surfaceContainerHigh
            }
            DigitalClock {
                anchors.fill: parent
                size: Tokens.widgetClockSize
                shape: root.shape
                date: root.look.date
                ink: root.tone === "primary" ? Colors.on.primaryContainer
                    : root.tone === "secondary" ? Colors.on.secondaryContainer
                    : root.tone === "tertiary" ? Colors.on.tertiaryContainer : Colors.on.surface
                softInk: root.tone === "surface" ? Colors.on.surfaceVariant : ink
                accent: root.tone === "tertiary" ? Colors.tertiary : root.tone === "secondary" ? Colors.secondary : Colors.primary
                accentInk: root.tone === "tertiary" ? Colors.on.tertiary : root.tone === "secondary" ? Colors.on.secondary : Colors.on.primary
            }
        }
    }
}
