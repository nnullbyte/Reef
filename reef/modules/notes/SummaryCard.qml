import QtQuick
import qs.theme
import qs.services
import qs.components

// Coral's summary of a note (SURFACES.md → Notes → Summarize with Coral): a
// tertiary-container card above the text. Three dots while Coral thinks, then the summary
// as it streams in, with Insert at top, Copy and close. Nothing goes into the file unless
// Insert is pressed.
Rectangle {
    id: root

    signal insertRequested(string text)

    readonly property var summary: Notes.summary
    readonly property bool busy: summary?.busy ?? false
    readonly property string body: summary?.text ?? ""
    readonly property string error: summary?.error ?? ""

    height: column.implicitHeight + Tokens.space4 * 2
    radius: Tokens.radiusCard
    color: Colors.tertiaryContainer

    Column {
        id: column
        x: Tokens.space4 + Tokens.spaceHalf
        y: Tokens.space4
        width: parent.width - x * 2
        spacing: Tokens.space2_5

        Item {
            width: parent.width
            height: Tokens.appTool
            Row {
                anchors.verticalCenter: parent.verticalCenter
                spacing: Tokens.space2
                Icon {
                    anchors.verticalCenter: parent.verticalCenter
                    name: "auto_awesome"
                    size: Tokens.iconMd
                    color: Colors.on.tertiaryContainer
                }
                StyledText {
                    anchors.verticalCenter: parent.verticalCenter
                    style: "titleMdEmphasized"
                    color: Colors.on.tertiaryContainer
                    text: I18n.tr("Coral's summary")
                }
            }
            CayButton {
                anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter
                icon: "close"
                label: root.busy ? I18n.tr("Stop and close the summary") : I18n.tr("Close the summary")
                contentColor: Colors.on.tertiaryContainer
                onClicked: Notes.closeSummary()
            }
        }

        // Three dots that rise in turn until the first words arrive (as in Coral's chat).
        Row {
            visible: root.busy && root.body === ""
            spacing: Tokens.space1
            Accessible.role: Accessible.StaticText
            Accessible.name: I18n.tr("Coral is summarizing")
            Repeater {
                model: 3
                Rectangle {
                    required property int index
                    width: Tokens.space2
                    height: width
                    radius: Tokens.pill(width)
                    color: Colors.on.tertiaryContainer
                    transform: Translate {
                        y: dot.value
                    }
                    Spring {
                        id: dot
                        spec: Motion.spatialBouncy
                        target: 0
                    }
                    Timer {
                        interval: Tokens.coralBeat / Motion.speed
                        repeat: true
                        running: parent.visible && !Motion.reduceMotion
                        triggeredOnStart: true
                        onTriggered: lift.restart()
                    }
                    Timer {
                        id: lift
                        interval: Math.max(1, Motion.stagger(index * 4))
                        onTriggered: dot.kick(-Tokens.space1)
                    }
                }
            }
        }

        StyledText {
            visible: root.body !== "" || root.error !== ""
            width: parent.width
            wrapMode: Text.Wrap
            style: "bodyLg"
            color: Colors.on.tertiaryContainer
            text: root.error !== "" ? root.error : root.body
        }

        Row {
            visible: !root.busy && root.body !== ""
            spacing: Tokens.space2
            ToneButton {
                text: I18n.tr("Insert at top")
                fill: Qt.alpha(Colors.on.tertiaryContainer, 0.14)
                content: Colors.on.tertiaryContainer
                onClicked: root.insertRequested(root.body)
            }
            ToneButton {
                icon: "content_copy"
                text: I18n.tr("Copy")
                fill: Qt.alpha(Colors.on.tertiaryContainer, 0.14)
                content: Colors.on.tertiaryContainer
                onClicked: Notes.copyText(root.body)
            }
        }
    }
}
