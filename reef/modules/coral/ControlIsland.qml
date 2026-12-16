import QtQuick
import qs.theme
import qs.services
import qs.components

// Coral in control (screens/ComputerUse): the floating black island while the agent uses the
// computer. The lead disc (island-accent), what it's doing (CoralAgent.describe) and Stop in
// island-stop with its key (KeyBinds' coralStop). While Coral asks (and coral.control.ask) the
// question waits here too: Don't, Always, Allow and a round Stop. It never takes the
// keyboard (the agent types into the window it's working in); the stop key reaches it from
// anywhere, and the same questions are in the Coral app, which the keyboard can reach.
Rectangle {
    id: root

    readonly property bool asking: CoralAgent.asking && (Config.options.coral?.control?.ask ?? true)
    readonly property var step: CoralAgent.step
    readonly property string stopKey: KeyBinds.of("coralStop")

    width: content.implicitWidth + Tokens.space2 * 2
    height: Tokens.dictationIslandHeight
    radius: Tokens.pill(height)
    color: Colors.island
    Accessible.role: Accessible.Grouping
    Accessible.name: asking ? I18n.tr("Coral asks") : I18n.tr("Coral is in control")

    Row {
        id: content
        anchors.verticalCenter: parent.verticalCenter
        x: Tokens.space2
        spacing: Tokens.space3

        Rectangle {
            anchors.verticalCenter: parent.verticalCenter
            width: Tokens.dictationMic
            height: width
            radius: Tokens.pill(width)
            color: Colors.islandAccent
            Icon {
                anchors.centerIn: parent
                name: root.asking ? "front_hand" : root.step?.tool === "keyboard" ? "keyboard" : root.step?.tool === "screenshot" ? "visibility" : "arrow_selector_tool"
                filled: true
                size: Tokens.iconMd
                color: Colors.on.islandAccent
            }
        }

        Column {
            anchors.verticalCenter: parent.verticalCenter
            width: Math.min(Tokens.controlStepWidth, Math.max(title.implicitWidth, what.implicitWidth))
            StyledText {
                id: title
                style: "labelMd"
                color: Colors.islandAccent
                text: root.asking ? I18n.tr("Coral wants to") : I18n.tr("Coral is using the computer")
            }
            StyledText {
                id: what
                width: parent.width
                style: "bodyLg"
                color: Colors.on.island
                elide: Text.ElideRight
                maximumLineCount: 1
                text: CoralAgent.describe(root.step)
            }
            Accessible.role: Accessible.StaticText
            Accessible.name: title.text + ": " + what.text
        }

        // Asking: answer here.
        Pill {
            visible: root.asking
            icon: "block"
            label: I18n.tr("Don't")
            onClicked: CoralAgent.answer(CoralAgent.stepIndex, "no")
        }
        Pill {
            visible: root.asking
            icon: "done_all"
            label: I18n.tr("Always")
            onClicked: CoralAgent.answer(CoralAgent.stepIndex, "always")
        }
        Pill {
            visible: root.asking
            icon: "check"
            label: I18n.tr("Allow")
            fill: Colors.islandAccent
            ink: Colors.on.islandAccent
            onClicked: CoralAgent.answer(CoralAgent.stepIndex, "yes")
        }
        // Stop: a round button while asking, else the pill with its key.
        Pill {
            visible: root.asking
            round: true
            icon: "stop"
            label: I18n.tr("Stop")
            onClicked: Actions.handlers.coralStop()
        }
        Pill {
            visible: !root.asking
            icon: "stop"
            label: I18n.tr("Stop")
            key: root.stopKey
            fill: Colors.islandStop
            ink: Colors.on.islandStop
            onClicked: Actions.handlers.coralStop()
        }
    }

    component Pill: Rectangle {
        id: pill
        property string icon: ""
        property string label: ""
        property string key: ""
        property bool round: false
        property color fill: Colors.islandContainerHigh
        property color ink: Colors.on.island
        signal clicked
        anchors.verticalCenter: parent?.verticalCenter
        height: round ? Tokens.dictationButton : Tokens.dictationMic
        width: round ? height : row.implicitWidth + Tokens.space3 + (key !== "" ? Tokens.space3 : Tokens.space4)
        radius: Tokens.pill(height)
        color: fill
        Accessible.role: Accessible.Button
        Accessible.name: key !== "" ? I18n.tr("%1 (%2)", label, key) : label
        Accessible.onPressAction: pill.clicked()
        Rectangle {
            anchors.fill: parent
            radius: parent.radius
            color: pill.ink
            opacity: mouse.pressed ? Tokens.statePressedOpacity : mouse.containsMouse ? Tokens.stateHoverOpacity : 0
        }
        Row {
            id: row
            anchors.verticalCenter: parent.verticalCenter
            x: pill.round ? (pill.width - implicitWidth) / 2 : Tokens.space3
            spacing: Tokens.space2
            Icon {
                anchors.verticalCenter: parent.verticalCenter
                name: pill.icon
                filled: true
                size: Tokens.iconSm
                color: pill.ink
            }
            StyledText {
                anchors.verticalCenter: parent.verticalCenter
                visible: !pill.round
                style: "buttonLabelEmphasized"
                color: pill.ink
                text: pill.label
            }
            Rectangle {
                anchors.verticalCenter: parent.verticalCenter
                visible: pill.key !== "" && !pill.round
                width: keyText.implicitWidth + Tokens.space2 * 2
                height: Tokens.controlKeyHeight
                radius: Tokens.radiusSm
                color: Qt.alpha(pill.ink, Tokens.controlKeyOpacity)
                StyledText {
                    id: keyText
                    anchors.centerIn: parent
                    style: "monoSm"
                    color: pill.ink
                    text: pill.key
                }
            }
        }
        MouseArea {
            id: mouse
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: pill.clicked()
        }
    }
}
