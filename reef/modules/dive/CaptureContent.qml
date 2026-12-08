import QtQuick
import qs.theme
import qs.services
import qs.components

// Dive's Capture card: Screenshot, Record (its time while recording), Save the last 30 s
// (only with gpu-screen-recorder; it starts the replay buffer when it's off) and mic mute.
Grid {
    id: root
    width: parent?.width ?? 0
    columns: Dive.hasReplay ? 4 : 3
    spacing: Tokens.space2
    readonly property real cell: (width - spacing * (columns - 1)) / columns

    ToneButton {
        width: root.cell
        height: Tokens.tileHeight
        radius: Tokens.radiusTile
        stacked: true
        textStyle: "labelSm"
        icon: "photo_camera"
        text: "Screenshot"
        onClicked: Dive.screenshot()
    }
    ToneButton {
        width: root.cell
        height: Tokens.tileHeight
        radius: Tokens.radiusTile
        stacked: true
        textStyle: "labelSm"
        tone: Recording.active ? "error" : "neutral"
        icon: Recording.active ? "stop_circle" : "videocam"
        text: Recording.active ? Recording.text : "Record"
        label: Recording.active ? "Stop recording, " + Recording.text : "Record the screen"
        onClicked: Dive.record()
    }
    ToneButton {
        visible: Dive.hasReplay
        width: root.cell
        height: Tokens.tileHeight
        radius: Tokens.radiusTile
        stacked: true
        textStyle: "labelSm"
        icon: "history"
        text: Dive.replayOn ? "Last " + Dive.options.replaySeconds + " s" : "Replay"
        label: Dive.replayOn ? "Save the last " + Dive.options.replaySeconds + " seconds" : "Start the replay buffer"
        onClicked: Dive.replayOn ? Dive.saveReplay() : Dive.options.replay = true
    }
    ToneButton {
        width: root.cell
        height: Tokens.tileHeight
        radius: Tokens.radiusTile
        stacked: true
        textStyle: "labelSm"
        tone: Audio.micMuted ? "error" : "neutral"
        icon: Audio.micMuted ? "mic_off" : "mic"
        text: Audio.micMuted ? "Mic off" : "Mic on"
        label: Audio.micMuted ? "Unmute the microphone" : "Mute the microphone"
        onClicked: Audio.toggleMicMute()
    }
}
