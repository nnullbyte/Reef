import QtQuick
import Quickshell
import Quickshell.Services.Pipewire
import qs.theme
import qs.services
import qs.components

// Dive's Audio card: the output and input devices, then each app playing sound with its
// icon, volume and mute (a click on the icon). Streams are tracked only while it shows.
Column {
    id: root
    property bool live: false
    width: parent?.width ?? 0
    spacing: Tokens.space2

    PwObjectTracker {
        objects: root.live ? Audio.streams : []
    }

    Row {
        width: parent.width
        spacing: Tokens.space2
        DeviceMenu {
            width: (parent.width - parent.spacing) / 2
            icon: "headphones"
            label: I18n.tr("Output")
            current: Audio.sink
            devices: Audio.outputs
            onPicked: node => Audio.setOutput(node)
        }
        DeviceMenu {
            width: (parent.width - parent.spacing) / 2
            icon: "mic"
            label: I18n.tr("Input")
            current: Audio.source
            devices: Audio.inputs
            onPicked: node => Audio.setInput(node)
        }
    }

    StyledText {
        visible: Audio.streams.length === 0
        style: "bodySm"
        color: Colors.on.surfaceVariant
        text: I18n.tr("No apps are playing sound")
    }

    Repeater {
        model: Audio.streams
        Row {
            id: stream
            required property var modelData
            readonly property bool muted: modelData?.audio?.muted ?? false
            width: root.width
            spacing: Tokens.space2_5
            Item {
                anchors.verticalCenter: parent.verticalCenter
                width: Tokens.diveAppIcon
                height: Tokens.diveAppIcon
                activeFocusOnTab: true
                Accessible.role: Accessible.Button
                Accessible.name: (stream.muted ? I18n.tr("Unmute ") : I18n.tr("Mute ")) + Audio.streamName(stream.modelData)
                Keys.onReturnPressed: toggle()
                Keys.onSpacePressed: toggle()
                function toggle() {
                    if (stream.modelData?.audio)
                        stream.modelData.audio.muted = !stream.muted;
                }
                AppIcon {
                    anchors.fill: parent
                    source: Audio.streamIcon(stream.modelData)
                    opacity: stream.muted ? Tokens.disabledOpacity : 1
                }
                Icon {
                    anchors.centerIn: parent
                    visible: stream.muted
                    name: "volume_off"
                    size: Tokens.iconSm
                    color: Colors.error
                }
                Rectangle {
                    anchors.fill: parent
                    anchors.margins: -Tokens.spaceHalf
                    radius: Tokens.radiusSm
                    color: "transparent"
                    border.width: parent.activeFocus ? 2 : 0
                    border.color: Colors.primary
                }
                MouseArea {
                    anchors.fill: parent
                    cursorShape: Qt.PointingHandCursor
                    onClicked: parent.toggle()
                }
            }
            ExpressiveSlider {
                anchors.verticalCenter: parent.verticalCenter
                width: parent.width - Tokens.diveAppIcon - percent.width - parent.spacing * 2
                label: I18n.tr("%1 volume", Audio.streamName(stream.modelData))
                value: stream.modelData?.audio?.volume ?? 0
                onMoved: v => { if (stream.modelData?.audio) stream.modelData.audio.volume = v; }
            }
            StyledText {
                id: percent
                anchors.verticalCenter: parent.verticalCenter
                width: Tokens.diveAppIcon + Tokens.space2
                horizontalAlignment: Text.AlignRight
                style: "monoSm"
                text: Math.round((stream.modelData?.audio?.volume ?? 0) * 100) + "%"
            }
        }
    }
}
