import QtQuick
import Quickshell.Widgets
import qs.theme
import qs.services
import qs.components

// Dive's Music card: the album art, title and artist, then previous, play/pause and next.
Row {
    id: root
    width: parent?.width ?? 0
    spacing: Tokens.space3

    ClippingRectangle {
        anchors.verticalCenter: parent.verticalCenter
        width: Tokens.diveArt
        height: Tokens.diveArt
        radius: Tokens.radiusMd
        color: Colors.surfaceContainerHigh
        Icon {
            anchors.centerIn: parent
            visible: art.status !== Image.Ready
            name: "music_note"
            color: Colors.on.surfaceVariant
        }
        Image {
            id: art
            anchors.fill: parent
            source: Media.artUrl
            fillMode: Image.PreserveAspectCrop
            sourceSize.width: width * 2
            sourceSize.height: height * 2
            asynchronous: true
        }
    }
    Column {
        anchors.verticalCenter: parent.verticalCenter
        width: parent.width - Tokens.diveArt - controls.width - parent.spacing * 2
        StyledText {
            width: parent.width
            elide: Text.ElideRight
            style: "titleMdEmphasized"
            text: Media.active ? Media.title : "Nothing playing"
        }
        StyledText {
            width: parent.width
            visible: text !== ""
            elide: Text.ElideRight
            style: "bodySm"
            color: Colors.on.surfaceVariant
            text: Media.artist
        }
    }
    Row {
        id: controls
        anchors.verticalCenter: parent.verticalCenter
        spacing: Tokens.space1
        enabled: Media.active
        opacity: enabled ? 1 : Tokens.disabledOpacity
        DiveButton {
            icon: "skip_previous"
            label: "Previous"
            filled: true
            onClicked: Media.previous()
        }
        DiveButton {
            icon: Media.playing ? "pause" : "play_arrow"
            label: Media.playing ? "Pause" : "Play"
            tone: "accent"
            radius: Tokens.radiusTile
            onClicked: Media.togglePlaying()
        }
        DiveButton {
            icon: "skip_next"
            label: "Next"
            filled: true
            onClicked: Media.next()
        }
    }
}
