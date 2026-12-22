import QtQuick
import QtQuick.Shapes
import Quickshell
import qs.theme
import qs.services
import qs.components

// A timer (SURFACES.md → Clock → Timers; apps/Clock): an app-timer-card wide card with its
// name (editable), the time left in app-numeral inside a ring that empties (tertiary on
// surface-container-highest, clock-ring thick), and its buttons: pause or resume, +1 min,
// reset (which removes a timer already at its full length). The card rounds further while
// it runs. Done, it turns tertiary-container, flashing twice, with Stop and +1 min.
//
//   TimerCard { timer: modelData }
Item {
    id: root

    required property var timer
    readonly property string state_: timer.state
    readonly property bool running: state_ === "running"
    readonly property bool done: state_ === "done"
    readonly property real timeLeft: Countdown.remainingOf(timer)
    // "9 min", "1 h 30 min", "45 s", "2:30".
    readonly property string totalText: {
        const t = Math.round(timer.total);
        if (t < 60)
            return I18n.tr("%1 s", t);
        if (t % 60 !== 0)
            return Countdown.format(t);
        const h = Math.floor(t / 3600), m = (t % 3600) / 60;
        return h > 0 ? (m ? I18n.tr("%1 h %2 min", h, m) : I18n.tr("%1 h", h)) : I18n.tr("%1 min", m);
    }
    readonly property bool full: state_ === "paused" && Math.abs(timer.left - timer.total) < 0.5

    width: Tokens.appTimerCard
    height: column.implicitHeight + Tokens.space5 * 2

    // ── the card ──
    Spring {
        id: corner
        spec: Motion.spatialDefault
        target: root.running ? Tokens.radius2xl : Tokens.radiusXl
    }
    ColorSpring {
        id: fill
        spec: Motion.effectsDefault
        target: root.done ? Colors.tertiaryContainer : Colors.surfaceContainerHigh
    }
    Rectangle {
        anchors.fill: parent
        radius: corner.value
        color: fill.value
        Rectangle {
            id: flash
            anchors.fill: parent
            radius: parent.radius
            color: Colors.tertiary
            opacity: flashSpring.value
        }
    }
    // Finishing flashes the card twice (effects-default, clock-flash apart).
    Spring {
        id: flashSpring
        spec: Motion.effectsDefault
        target: 0
    }
    property int _flashes: 0
    onDoneChanged: if (done && Performance.idleMotion) {
        _flashes = 4;
        flashStep.restart();
    }
    Timer {
        id: flashStep
        interval: Tokens.clockFlash
        repeat: true
        triggeredOnStart: true
        onTriggered: {
            flashSpring.target = root._flashes % 2 === 0 ? 0.35 : 0;
            if (--root._flashes <= 0)
                stop();
        }
    }

    readonly property color ink: done ? Colors.on.tertiaryContainer : Colors.on.surface
    readonly property color inkVariant: done ? Colors.on.tertiaryContainer : Colors.on.surfaceVariant

    Column {
        id: column
        y: Tokens.space5
        width: parent.width
        spacing: Tokens.space3_5

        // Name
        TextInput {
            TypingSounds {}
            id: name
            anchors.horizontalCenter: parent.horizontalCenter
            width: parent.width - Tokens.space5 * 2
            horizontalAlignment: TextInput.AlignHCenter
            font: Type.font("titleMd", undefined, QsWindow.window?.textScale ?? 1)
            color: root.ink
            selectionColor: Colors.primary
            selectedTextColor: Colors.on.primary
            clip: true
            text: root.timer.name
            activeFocusOnTab: true
            Accessible.role: Accessible.EditableText
            Accessible.name: I18n.tr("Timer name")
            onEditingFinished: if (text !== root.timer.name) Countdown.rename(root.timer.id, text)
            Rectangle {
                anchors.fill: parent
                anchors.margins: -Tokens.space1
                radius: Tokens.radiusSm
                color: "transparent"
                border.width: name.activeFocus ? 2 : 0
                border.color: Colors.primary
            }
        }

        // Ring
        Item {
            anchors.horizontalCenter: parent.horizontalCenter
            width: Tokens.clockTimerRing
            height: width

            // What's left, springing back on +1 min (spatial-default) and frozen while paused.
            Spring {
                id: frac
                spec: Motion.spatialDefault
                target: root.timer.total > 0 ? root.timeLeft / root.timer.total : 0
            }
            Shape {
                anchors.fill: parent
                preferredRendererType: Shape.CurveRenderer
                ShapePath {
                    fillColor: "transparent"
                    strokeColor: root.done ? Qt.alpha(Colors.on.tertiaryContainer, 0.2) : Colors.surfaceContainerHighest
                    strokeWidth: Tokens.clockRing
                    PathAngleArc {
                        centerX: Tokens.clockTimerRing / 2
                        centerY: Tokens.clockTimerRing / 2
                        radiusX: (Tokens.clockTimerRing - Tokens.clockRing) / 2
                        radiusY: radiusX
                        startAngle: 0
                        sweepAngle: 360
                    }
                }
                ShapePath {
                    fillColor: "transparent"
                    strokeColor: root.running ? Colors.tertiary : Colors.on.surfaceVariant
                    strokeWidth: frac.value > 0.001 ? Tokens.clockRing : 0
                    capStyle: ShapePath.RoundCap
                    PathAngleArc {
                        centerX: Tokens.clockTimerRing / 2
                        centerY: Tokens.clockTimerRing / 2
                        radiusX: (Tokens.clockTimerRing - Tokens.clockRing) / 2
                        radiusY: radiusX
                        startAngle: -90
                        sweepAngle: 360 * Math.max(0, Math.min(1, frac.value))
                    }
                }
            }
            Column {
                anchors.centerIn: parent
                StyledText {
                    anchors.horizontalCenter: parent.horizontalCenter
                    style: "appNumeral"
                    color: root.running || root.done ? root.ink : Colors.on.surfaceVariant
                    text: Countdown.format(root.timeLeft)
                    Accessible.name: root.timer.name + ", " + Countdown.format(root.timeLeft) + (root.done ? ", " + I18n.tr("done") : root.running ? " " + I18n.tr("left") : ", " + I18n.tr("paused"))
                }
                StyledText {
                    anchors.horizontalCenter: parent.horizontalCenter
                    style: root.done ? "labelLg" : "bodyMd"
                    color: root.inkVariant
                    text: root.done ? I18n.tr("Done") : root.running ? I18n.tr("of %1", root.totalText) : I18n.tr("Paused")
                }
            }
        }

        // Buttons
        Row {
            anchors.horizontalCenter: parent.horizontalCenter
            spacing: Tokens.space2
            ToneButton {
                icon: root.done ? "stop" : root.running ? "pause" : "play_arrow"
                label: root.done ? I18n.tr("Stop %1", root.timer.name) : root.running ? I18n.tr("Pause %1", root.timer.name) : I18n.tr("Start %1", root.timer.name)
                tone: root.done || root.running ? "neutral" : "accent"
                neutralColor: root.done ? Colors.on.tertiaryContainer : Colors.surfaceContainerHighest
                content: root.done ? Colors.tertiaryContainer : tone === "accent" ? Colors.on.primary : Colors.on.surface
                onClicked: {
                    if (root.done) {
                        if (Clock.ringing?.id === root.timer.id)
                            Clock.stop();
                        else
                            Countdown.remove(root.timer.id);
                    } else {
                        Countdown.toggleTimer(root.timer.id);
                    }
                }
            }
            ToneButton {
                text: I18n.tr("+1 min")
                label: I18n.tr("Add a minute to %1", root.timer.name)
                neutralColor: root.done ? Qt.alpha(Colors.on.tertiaryContainer, 0.16) : Colors.surfaceContainerHighest
                content: root.done ? Colors.on.tertiaryContainer : Colors.on.surface
                onClicked: {
                    if (Clock.ringing?.id === root.timer.id)
                        Clock.snooze();
                    else
                        Countdown.addMinute(root.timer.id);
                }
            }
            ToneButton {
                visible: !root.done
                icon: root.full ? "delete" : "replay"
                label: root.full ? I18n.tr("Remove %1", root.timer.name) : I18n.tr("Reset %1", root.timer.name)
                neutralColor: Colors.surfaceContainerHighest
                onClicked: root.full ? Countdown.remove(root.timer.id) : Countdown.reset(root.timer.id)
            }
        }
    }
}
