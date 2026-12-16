import QtQuick
import QtQuick.Shapes
import Quickshell
import Quickshell.Wayland
import qs.theme
import qs.services
import qs.components

// The tour (parts/CoachMark), on one monitor: one mark at a time. A mark is a card on the
// inverse surface (so it reads as Reef talking, not as a menu), coach-mark-width wide,
// radius-xl, with its title, its text, "n of m", End tour and Next (Done on the last). One
// that points at something (the Island, a cay) rings it (coach-ring, coach-ring-gap out) and
// dims the rest of the screen (coach-scrim) around a hole, with a tail toward it; one about a
// key sits in the middle with the key in bold. Seen marks never come back (firstRun.toured);
// Settings → About → Show the introduction again brings the welcome and the tour back.
PanelWindow {
    id: root

    required property ShellScreen modelData
    screen: modelData
    readonly property string name: modelData?.name ?? ""
    readonly property bool shown: FirstRun.touring && FirstRun.screen === name && FirstRun.mark !== null
    readonly property var mark: FirstRun.mark
    property var lastMark: null
    onMarkChanged: if (mark) lastMark = mark
    readonly property var m: mark ?? lastMark ?? ({})

    anchors {
        top: true
        bottom: true
        left: true
        right: true
    }
    exclusionMode: ExclusionMode.Ignore
    color: "transparent"
    visible: shown || fade.value > 0.01
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.namespace: "reef-tour"
    WlrLayershell.keyboardFocus: shown ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None

    Spring {
        id: fade
        spec: Motion.effectsDefault
        target: root.shown ? 1 : 0
    }

    // What the mark points at, in this window (it covers the monitor), read while it shows.
    property var target: null
    function readTarget() {
        target = m.target ? FirstRun.targetRect(name, m.target) : null;
    }
    onMChanged: readTarget()
    Timer {
        interval: Tokens.coralBeat
        repeat: true
        running: root.shown && !!root.m.target
        onTriggered: root.readTarget()
    }
    readonly property real gap: Tokens.coachRingGap + Tokens.coachRing
    // The hole and the ring follow the target (spatial-default) from one mark to the next.
    Spring { id: hx; spec: Motion.spatialDefault; target: root.target ? root.target.x - root.gap : root.width / 2 }
    Spring { id: hy; spec: Motion.spatialDefault; target: root.target ? root.target.y - root.gap : root.height / 2 }
    Spring { id: hw; spec: Motion.spatialDefault; target: root.target ? root.target.w + root.gap * 2 : 0 }
    Spring { id: hh; spec: Motion.spatialDefault; target: root.target ? root.target.h + root.gap * 2 : 0 }

    Item {
        id: stage
        anchors.fill: parent
        opacity: fade.value
        focus: root.shown
        Keys.onEscapePressed: FirstRun.endTour()
        Keys.onReturnPressed: FirstRun.nextMark()
        Keys.onEnterPressed: FirstRun.nextMark()
        Keys.onRightPressed: FirstRun.nextMark()

        // The dim, with a hole where the target is (none for a key).
        Shape {
            anchors.fill: parent
            preferredRendererType: Shape.CurveRenderer
            ShapePath {
                fillRule: ShapePath.OddEvenFill
                fillColor: Qt.alpha(Colors.scrim, Tokens.coachScrimOpacity)
                strokeWidth: -1
                PathRectangle {
                    width: stage.width
                    height: stage.height
                }
                PathRectangle {
                    x: hx.value
                    y: hy.value
                    width: hw.value
                    height: hh.value
                    radius: Math.min(hw.value, hh.value) / 2
                }
            }
        }
        // The ring.
        Rectangle {
            visible: hw.value > 1
            x: hx.value
            y: hy.value
            width: hw.value
            height: hh.value
            radius: Math.min(width, height) / 2
            color: "transparent"
            border.width: Tokens.coachRing
            border.color: Colors.primary
        }
        // Clicks outside the mark do nothing (the tour holds the screen until it ends).
        MouseArea {
            anchors.fill: parent
        }

        // ── the mark ────────────────────────────────────────────
        readonly property bool below: !root.target || root.target.y + root.target.h / 2 < stage.height / 2
        readonly property real cx: root.target ? root.target.x + root.target.w / 2 : stage.width / 2
        Rectangle {
            id: tail
            visible: !!root.target
            width: Tokens.coachTail
            height: width
            radius: Tokens.radiusXs ?? Tokens.space1
            rotation: 45
            color: Colors.inverseSurface
            x: Math.max(card.x + Tokens.radiusXl, Math.min(card.x + card.width - Tokens.radiusXl - width, stage.cx - width / 2))
            y: stage.below ? card.y - height / 2 + Tokens.space1 : card.y + card.height - height / 2 - Tokens.space1
        }
        Rectangle {
            id: card
            width: Tokens.coachMarkWidth
            height: col.implicitHeight + Tokens.space5 * 2
            radius: Tokens.radiusXl
            color: Colors.inverseSurface
            x: Math.max(Tokens.space6, Math.min(stage.width - width - Tokens.space6, stage.cx - width / 2))
            y: !root.target ? stage.height * 0.4 - height / 2
                : stage.below ? hy.value + hh.value + Tokens.coachTail
                : hy.value - height - Tokens.coachTail
            Accessible.role: Accessible.Dialog
            Accessible.name: I18n.tr("Tip: %1", root.m.title ?? "")

            Column {
                id: col
                x: Tokens.space5
                y: Tokens.space5
                width: parent.width - Tokens.space5 * 2
                spacing: Tokens.space2
                StyledText {
                    style: "titleMd"
                    color: Colors.inverseOnSurface
                    text: root.m.title ?? ""
                }
                StyledText {
                    width: parent.width
                    wrapMode: Text.Wrap
                    style: "bodyMd"
                    textFormat: Text.StyledText
                    color: Colors.inverseOnSurface
                    // The key in bold (escaped: it's put in markup).
                    text: (root.m.text ?? "").replace("%1", "<b>" + String(root.m.key ?? "").replace(/&/g, "&amp;").replace(/</g, "&lt;") + "</b>")
                }
                Item {
                    width: parent.width
                    height: nextButton.height
                    StyledText {
                        anchors.verticalCenter: parent.verticalCenter
                        style: "labelMd"
                        color: Colors.inverseOnSurface
                        opacity: Tokens.widgetSecondaryOpacity
                        text: I18n.tr("%1 of %2", FirstRun.markIndex + 1, FirstRun.tourMarks.length)
                    }
                    Row {
                        anchors.right: parent.right
                        spacing: Tokens.space1
                        MarkButton {
                            visible: FirstRun.markIndex < FirstRun.tourMarks.length - 1
                            text: I18n.tr("End tour")
                            onClicked: FirstRun.endTour()
                        }
                        MarkButton {
                            id: nextButton
                            filled: true
                            text: FirstRun.markIndex < FirstRun.tourMarks.length - 1 ? I18n.tr("Next") : I18n.tr("Done")
                            onClicked: FirstRun.nextMark()
                        }
                    }
                }
            }
        }
    }

    component MarkButton: Rectangle {
        id: btn
        property string text: ""
        property bool filled: false
        signal clicked
        width: label.implicitWidth + Tokens.space4 * 2
        height: Tokens.dialogButtonHeight
        radius: Tokens.pill(height)
        color: filled ? Colors.inversePrimary : "transparent"
        activeFocusOnTab: true
        Accessible.role: Accessible.Button
        Accessible.name: text
        Keys.onReturnPressed: clicked()
        Keys.onSpacePressed: clicked()
        Rectangle {
            anchors.fill: parent
            radius: parent.radius
            color: btn.filled ? Colors.inverseSurface : Colors.inversePrimary
            opacity: area.pressed ? Tokens.statePressedOpacity : area.containsMouse || btn.activeFocus ? Tokens.stateHoverOpacity : 0
        }
        StyledText {
            id: label
            anchors.centerIn: parent
            style: "labelLg"
            color: btn.filled ? Colors.inverseSurface : Colors.inversePrimary
            text: btn.text
        }
        MouseArea {
            id: area
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: btn.clicked()
        }
    }
}
