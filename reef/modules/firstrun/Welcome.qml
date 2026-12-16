import QtQuick
import Quickshell
import Quickshell.Wayland
import qs.theme
import qs.services
import qs.components

// The welcome (screens/Welcome), on one monitor, over the real desktop dimmed by the scrim:
// hello (the Reef mark, Welcome to Reef, Get started, the language), then a card
// (welcome-card-width, radius-2xl, surface-container-low) for Your look, Your layout, Meet
// Coral and Done, with the step dots on top and Back / Next at the foot. Each choice applies
// at once, so the desktop behind the card (lighter dim, welcome-card-scrim) shows it. Skip
// (and Escape) ends it, counted as welcomed; Done offers the tour (FirstRun.tour).
PanelWindow {
    id: root

    required property ShellScreen modelData
    screen: modelData
    readonly property bool shown: FirstRun.welcomeOpen && FirstRun.screen === (modelData?.name ?? "")
    readonly property string stepName: FirstRun.steps[FirstRun.step] ?? "hello"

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
    WlrLayershell.namespace: "reef-welcome"
    WlrLayershell.keyboardFocus: shown ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None

    Spring {
        id: fade
        spec: Motion.effectsDefault
        target: root.shown ? 1 : 0
    }
    // 0 on hello, 1 on the card's steps: the card rises in, the hello fades out.
    Spring {
        id: carded
        spec: Motion.spatialDefault
        target: root.stepName === "hello" ? 0 : 1
    }

    Rectangle {
        anchors.fill: parent
        color: Qt.alpha(Colors.scrim, Tokens.welcomeScrimOpacity + (Tokens.welcomeCardScrimOpacity - Tokens.welcomeScrimOpacity) * carded.value)
        opacity: fade.value
    }

    Item {
        id: stage
        anchors.fill: parent
        opacity: fade.value
        focus: root.shown
        Keys.onEscapePressed: FirstRun.finish(false)
        Keys.onReturnPressed: root.stepName === "done" ? FirstRun.finish(true) : FirstRun.next()
        Keys.onEnterPressed: root.stepName === "done" ? FirstRun.finish(true) : FirstRun.next()

        TextLink {
            anchors.top: parent.top
            anchors.right: parent.right
            anchors.margins: Tokens.space6
            visible: root.stepName !== "done"
            text: I18n.tr("Skip")
            onClicked: FirstRun.finish(false)
        }

        // ── hello ───────────────────────────────────────────────
        Column {
            anchors.centerIn: parent
            spacing: Tokens.space2
            opacity: 1 - carded.value
            visible: opacity > 0.01
            scale: 1 - Tokens.space2 / Tokens.welcomeCardWidth * carded.value * 4

            // The Reef mark on its disc, a halo breathing round it.
            Item {
                anchors.horizontalCenter: parent.horizontalCenter
                width: Tokens.welcomePearl * 1.5
                height: width
                Spring {
                    id: breath
                    spec: Motion.spatialSlow
                    target: 0
                }
                Timer {
                    interval: Tokens.coralBeat * 2
                    repeat: true
                    running: root.shown && !Motion.reduceMotion && root.stepName === "hello"
                    triggeredOnStart: true
                    onTriggered: breath.target = breath.target > 0.5 ? 0 : 1
                }
                Rectangle {
                    anchors.centerIn: parent
                    width: parent.width * (0.9 + 0.1 * breath.value)
                    height: width
                    radius: Tokens.pill(width)
                    color: Qt.alpha(Colors.primary, Tokens.stateHoverOpacity * 2)
                }
                Rectangle {
                    anchors.centerIn: parent
                    width: Tokens.welcomePearl
                    height: width
                    radius: Tokens.pill(width)
                    color: Colors.primaryContainer
                    Logo {
                        anchors.centerIn: parent
                        size: Tokens.welcomeLogo
                        color: Colors.on.primaryContainer
                    }
                    Accessible.role: Accessible.Graphic
                    Accessible.name: I18n.tr("Reef")
                }
            }
            Item {
                width: 1
                height: Tokens.space4
            }
            StyledText {
                anchors.horizontalCenter: parent.horizontalCenter
                style: "displaySm"
                color: Colors.on.surface
                text: I18n.tr("Welcome to Reef")
                Accessible.role: Accessible.Heading
            }
            StyledText {
                anchors.horizontalCenter: parent.horizontalCenter
                width: Math.min(implicitWidth, Tokens.welcomeCardWidth * 0.6)
                horizontalAlignment: Text.AlignHCenter
                wrapMode: Text.Wrap
                style: "bodyLg"
                color: Colors.on.surfaceVariant
                text: I18n.tr("Let's make it yours. A few short steps, and you can change everything later in Settings.")
            }
            Item {
                width: 1
                height: Tokens.space6
            }
            PillButton {
                anchors.horizontalCenter: parent.horizontalCenter
                accent: true
                text: I18n.tr("Get started")
                onClicked: FirstRun.next()
            }
            // The language: tapping steps through Reef's languages.
            TextLink {
                anchors.horizontalCenter: parent.horizontalCenter
                icon: "translate"
                text: (I18n.languages.find(l => l.code === I18n.language)?.name ?? I18n.language)
                label: I18n.tr("Language: %1", text)
                muted: true
                onClicked: {
                    const list = I18n.languages;
                    const i = list.findIndex(l => l.code === I18n.language);
                    Config.options.region.language = list[(i + 1) % list.length].code;
                }
            }
        }

        // ── the card ────────────────────────────────────────────
        Rectangle {
            id: card
            anchors.horizontalCenter: parent.horizontalCenter
            y: (parent.height - height) / 2 + Tokens.space8 * (1 - carded.value)
            width: Math.min(Tokens.welcomeCardWidth, parent.width - Tokens.space6 * 2)
            height: Math.min(Tokens.welcomeCardHeight, parent.height - Tokens.space6 * 2)
            radius: Tokens.radius2xl
            color: Colors.surfaceContainerLow
            opacity: carded.value
            visible: opacity > 0.01

            // The step dots: done, the current one long, the rest.
            Row {
                id: dots
                x: Tokens.space12
                y: Tokens.space8
                spacing: Tokens.space1
                Accessible.role: Accessible.ProgressBar
                Accessible.name: I18n.tr("Step %1 of %2", FirstRun.step, FirstRun.steps.length - 1)
                Repeater {
                    model: FirstRun.steps.length - 1
                    Rectangle {
                        id: dot
                        required property int index
                        readonly property bool current: index + 1 === FirstRun.step
                        anchors.verticalCenter: parent.verticalCenter
                        width: dotW.value
                        height: Tokens.welcomeStepDot
                        radius: Tokens.pill(height)
                        color: current ? Colors.primary : index + 1 < FirstRun.step ? Colors.on.surfaceVariant : Colors.outlineVariant
                        Spring {
                            id: dotW
                            spec: Motion.spatialFast
                            target: dot.current ? Tokens.welcomeStepActive : Tokens.welcomeStepDot
                        }
                    }
                }
            }

            Flickable {
                id: body
                x: Tokens.space12
                y: dots.y + dots.height + Tokens.space6
                width: parent.width - Tokens.space12 * 2
                height: foot.y - y - Tokens.space4
                contentHeight: steps.height
                clip: true
                boundsBehavior: Flickable.StopAtBounds
                Item {
                    id: steps
                    width: body.width
                    height: Math.max(look.visible ? look.implicitHeight : 0, layout.visible ? layout.implicitHeight : 0,
                        coral.visible ? coral.implicitHeight : 0, done.visible ? done.implicitHeight : 0)
                    WelcomeLook {
                        id: look
                        width: parent.width
                        visible: root.stepName === "look"
                    }
                    WelcomeLayout {
                        id: layout
                        width: parent.width
                        visible: root.stepName === "layout"
                    }
                    WelcomeCoral {
                        id: coral
                        width: parent.width
                        visible: root.stepName === "coral"
                        active: visible && root.shown
                    }
                    Column {
                        id: done
                        width: parent.width
                        visible: root.stepName === "done"
                        spacing: Tokens.space2
                        StyledText {
                            style: "headlineSm"
                            text: I18n.tr("You're all set")
                            Accessible.role: Accessible.Heading
                        }
                        StyledText {
                            width: parent.width
                            wrapMode: Text.Wrap
                            style: "bodyLg"
                            color: Colors.on.surfaceVariant
                            text: I18n.tr("Want a quick look round? A few tips point at the Island, search and the bar, one at a time.")
                        }
                    }
                }
            }

            Item {
                id: foot
                x: Tokens.space12
                width: parent.width - Tokens.space12 * 2
                height: next.height
                y: parent.height - height - Tokens.space8
                TextLink {
                    anchors.verticalCenter: parent.verticalCenter
                    icon: "arrow_back"
                    text: I18n.tr("Back")
                    onClicked: FirstRun.back()
                }
                Row {
                    anchors.right: parent.right
                    spacing: Tokens.space2
                    PillButton {
                        visible: root.stepName === "done"
                        text: I18n.tr("Finish")
                        onClicked: FirstRun.finish(false)
                    }
                    PillButton {
                        id: next
                        accent: true
                        text: root.stepName === "done" ? I18n.tr("Take the tour") : I18n.tr("Next")
                        onClicked: root.stepName === "done" ? FirstRun.finish(true) : FirstRun.next()
                    }
                }
            }
        }
    }

    // A text button (Skip, Back, the language): primary text, an optional icon before it.
    component TextLink: Item {
        id: link
        property string text: ""
        property string icon: ""
        property string label: text
        property bool muted: false
        signal clicked
        implicitWidth: linkRow.implicitWidth + Tokens.space4 * 2
        implicitHeight: Tokens.dialogButtonHeight
        activeFocusOnTab: true
        Accessible.role: Accessible.Button
        Accessible.name: label
        Keys.onReturnPressed: clicked()
        Keys.onSpacePressed: clicked()
        Rectangle {
            anchors.fill: parent
            radius: Tokens.pill(height)
            color: link.muted ? Colors.on.surfaceVariant : Colors.primary
            opacity: mouse.pressed ? Tokens.statePressedOpacity : mouse.containsMouse || link.activeFocus ? Tokens.stateHoverOpacity : 0
        }
        Row {
            id: linkRow
            anchors.centerIn: parent
            spacing: Tokens.space2
            Icon {
                anchors.verticalCenter: parent.verticalCenter
                visible: link.icon !== ""
                name: link.icon
                size: Tokens.iconMd
                color: link.muted ? Colors.on.surfaceVariant : Colors.primary
            }
            StyledText {
                anchors.verticalCenter: parent.verticalCenter
                style: "labelLg"
                color: link.muted ? Colors.on.surfaceVariant : Colors.primary
                text: link.text
            }
        }
        MouseArea {
            id: mouse
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: link.clicked()
        }
    }
}
