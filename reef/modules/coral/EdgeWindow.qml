import QtQuick
import Quickshell
import Quickshell.Wayland
import qs.theme
import qs.services
import qs.components

// The screen's edges while Coral listens (screens/Dictation), on one monitor: the edge waves
// (components/EdgeWaves, following the voice) over everything, and while dictating the
// floating island: pure black (Colors.island), a pill dictation-island-height tall,
// dictation-margin from the bottom (or top, coral.dictation.position), holding the mic disc
// (island-accent), the voice as bars, the words so far (the start fading out, at most
// dictation-transcript-width), the language, Pause, Cancel and Done. It never takes the
// keyboard, so what's said is typed where you were; only the island takes the pointer.
// While Coral is in control (screens/ComputerUse, coral.control.sign) the waves show on
// every monitor and ControlIsland on the focused one; all of it is hidden while Coral takes
// a screenshot (CoralAgent.signHidden).
PanelWindow {
    id: root

    required property ShellScreen modelData
    screen: modelData
    readonly property string name: modelData?.name ?? ""

    readonly property var waves: Config.options.coral?.waves
    readonly property bool dictating: Dictation.active && Dictation.screen === name
    readonly property bool voicing: CoralVoice.active && CoralVoice.screen === name
    readonly property bool controlling: CoralAgent.inControl && (Config.options.coral?.control?.sign ?? true)
    readonly property bool controlHere: controlling && Monitors.focused === name
    readonly property bool wavesOn: (dictating && (waves?.dictation ?? true)) || (voicing && (waves?.voice ?? true))
        || (controlling && (waves?.control ?? true))
    readonly property bool wanted: wavesOn || dictating || controlHere

    anchors {
        top: true
        bottom: true
        left: true
        right: true
    }
    exclusionMode: ExclusionMode.Ignore
    color: "transparent"
    // Hidden at once for Coral's screenshots, so they never show it.
    visible: !CoralAgent.signHidden && (wanted || edge.visible || islandForm.value > 0.01 || controlForm.value > 0.01)
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.namespace: "reef-edge"
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.None
    mask: Region {
        item: island
        Region {
            item: control
        }
    }

    EdgeWaves {
        id: edge
        anchors.fill: parent
        radius: Tokens.radiusXl
        shown: root.wavesOn
        // In control the band is steady (no voice to follow).
        level: root.dictating ? Dictation.level : root.voicing ? CoralVoice.level : 0
    }

    // ── Coral in control ────────────────────────────────────────
    Spring {
        id: controlForm
        spec: root.controlHere ? Motion.spatialBouncy : Motion.spatialDefault
        target: root.controlHere ? 1 : 0
    }
    readonly property bool controlTop: (Config.options.coral?.control?.position ?? "bottom") === "top"
    ControlIsland {
        id: control
        anchors.horizontalCenter: parent.horizontalCenter
        // Clear of dictation's island when both are up on the same edge.
        readonly property real shift: root.dictating && root.controlTop === root.top ? Tokens.dictationIslandHeight + Tokens.space3 : 0
        y: root.controlTop ? (Tokens.dictationMargin + shift) * controlForm.value - height * (1 - controlForm.value)
            : root.height - (Tokens.dictationMargin + shift) * controlForm.value - height * controlForm.value
        opacity: Math.min(1, controlForm.value * 2)
        visible: controlForm.value > 0.01
    }

    // ── the island ──────────────────────────────────────────────
    Spring {
        id: islandForm
        spec: root.dictating ? Motion.spatialBouncy : Motion.spatialDefault
        target: root.dictating ? 1 : 0
    }
    readonly property bool top: (Config.options.coral?.dictation?.position ?? "bottom") === "top"

    Rectangle {
        id: island
        anchors.horizontalCenter: parent.horizontalCenter
        // Rises from the edge it sits by.
        y: root.top ? Tokens.dictationMargin * islandForm.value - height * (1 - islandForm.value)
            : root.height - Tokens.dictationMargin * islandForm.value - height * islandForm.value
        width: content.implicitWidth + Tokens.space2 * 2
        height: Tokens.dictationIslandHeight
        radius: Tokens.pill(height)
        color: Colors.island
        opacity: Math.min(1, islandForm.value * 2)
        visible: islandForm.value > 0.01
        Accessible.role: Accessible.Grouping
        Accessible.name: I18n.tr("Dictation")

        Row {
            id: content
            anchors.verticalCenter: parent.verticalCenter
            x: Tokens.space2
            spacing: Tokens.space3

            // The mic, its disc breathing with the voice.
            Rectangle {
                anchors.verticalCenter: parent.verticalCenter
                width: Tokens.dictationMic
                height: width
                radius: Tokens.pill(width)
                color: Dictation.phase === "paused" ? Colors.islandContainerHigh : Colors.islandAccent
                scale: 1 + Tokens.coralPulse * 0.25 * micPulse.value
                Spring {
                    id: micPulse
                    spec: Motion.spatialFast
                    target: Dictation.phase === "listening" ? Dictation.level : 0
                }
                Icon {
                    anchors.centerIn: parent
                    name: Dictation.phase === "writing" || Dictation.phase === "tidying" ? "edit_note"
                        : Dictation.phase === "paused" ? "mic_off" : "mic"
                    filled: true
                    size: Tokens.iconMd
                    color: Dictation.phase === "paused" ? Colors.on.island : Colors.on.islandAccent
                }
                Accessible.role: Accessible.StaticText
                Accessible.name: ({ listening: I18n.tr("Listening"), paused: I18n.tr("Paused"), writing: I18n.tr("Writing it down"), tidying: I18n.tr("Tidying up") })[Dictation.phase] ?? ""
            }

            // The voice as bars, a little history scrolling left.
            Row {
                id: bars
                anchors.verticalCenter: parent.verticalCenter
                spacing: Tokens.spaceHalf
                property var history: []
                Timer {
                    interval: Tokens.coralBeat / 6
                    repeat: true
                    running: root.dictating
                    onTriggered: {
                        const h = bars.history.slice(-17);
                        h.push(Dictation.phase === "listening" ? Dictation.level : 0);
                        bars.history = h;
                    }
                }
                Repeater {
                    model: 18
                    Rectangle {
                        required property int index
                        readonly property real v: bars.history[index - (18 - bars.history.length)] ?? 0
                        anchors.verticalCenter: parent.verticalCenter
                        width: Tokens.dictationBar
                        height: Math.max(Tokens.dictationBar, Tokens.dictationBarsHeight * v)
                        radius: Tokens.pill(width)
                        color: Colors.islandAccent
                        opacity: 0.45 + 0.55 * (index / 17)
                    }
                }
            }

            // The words so far; their start fades out.
            Item {
                anchors.verticalCenter: parent.verticalCenter
                width: Math.min(words.implicitWidth, Tokens.dictationTranscriptWidth)
                height: words.implicitHeight
                visible: Dictation.transcript !== ""
                clip: true
                StyledText {
                    id: words
                    anchors.right: parent.right
                    style: "bodyLg"
                    color: Colors.on.island
                    text: Dictation.transcript
                }
                Rectangle {
                    width: Tokens.space8
                    height: parent.height
                    visible: words.implicitWidth > parent.width
                    gradient: Gradient {
                        orientation: Gradient.Horizontal
                        GradientStop { position: 0; color: Colors.island }
                        GradientStop { position: 1; color: Qt.alpha(Colors.island, 0) }
                    }
                }
                Accessible.role: Accessible.StaticText
                Accessible.name: Dictation.transcript
            }

            // The language: Auto, or the one set.
            Rectangle {
                anchors.verticalCenter: parent.verticalCenter
                width: lang.implicitWidth + Tokens.space2_5 * 2
                height: Tokens.chipHeight
                radius: Tokens.pill(height)
                color: Colors.islandContainerHigh
                StyledText {
                    id: lang
                    anchors.centerIn: parent
                    style: "labelMd"
                    font.capitalization: Font.AllUppercase
                    color: Colors.islandAccent
                    text: Dictation.language === "auto" ? I18n.tr("Auto") : Dictation.language
                }
                Accessible.role: Accessible.StaticText
                Accessible.name: I18n.tr("Language: %1", lang.text)
            }

            IslandRound {
                icon: Dictation.phase === "paused" ? "play_arrow" : "pause"
                label: Dictation.phase === "paused" ? I18n.tr("Resume") : I18n.tr("Pause")
                enabledState: Dictation.phase === "listening" || Dictation.phase === "paused"
                onClicked: Dictation.togglePause()
            }
            IslandRound {
                icon: "close"
                label: I18n.tr("Cancel")
                onClicked: Dictation.cancel()
            }
            IslandRound {
                size: Tokens.dictationMic
                icon: "check"
                label: I18n.tr("Done")
                accent: true
                enabledState: Dictation.phase === "listening" || Dictation.phase === "paused"
                onClicked: Dictation.done()
            }
        }
    }

    component IslandRound: Rectangle {
        id: btn
        property string icon: ""
        property string label: ""
        property bool accent: false
        property bool enabledState: true
        property real size: Tokens.dictationButton
        signal clicked
        anchors.verticalCenter: parent?.verticalCenter
        width: size
        height: size
        radius: Tokens.pill(size)
        color: accent ? Colors.islandAccent : Colors.islandContainerHigh
        opacity: enabledState ? 1 : Tokens.disabledOpacity
        Accessible.role: Accessible.Button
        Accessible.name: label
        Rectangle {
            anchors.fill: parent
            radius: parent.radius
            color: btn.accent ? Colors.on.islandAccent : Colors.on.island
            opacity: mouse.pressed ? Tokens.statePressedOpacity : mouse.containsMouse ? Tokens.stateHoverOpacity : 0
        }
        Icon {
            anchors.centerIn: parent
            name: btn.icon
            filled: true
            size: Tokens.iconMd
            color: btn.accent ? Colors.on.islandAccent : Colors.on.island
        }
        MouseArea {
            id: mouse
            anchors.fill: parent
            enabled: btn.enabledState
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: btn.clicked()
        }
    }
}
