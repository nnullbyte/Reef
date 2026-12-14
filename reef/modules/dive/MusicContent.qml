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
            text: Media.active ? Media.title : I18n.tr("Nothing playing")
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
        ToneButton {
            icon: "skip_previous"
            label: I18n.tr("Previous")
            filled: true
            onClicked: Media.previous()
        }
        ToneButton {
            icon: Media.playing ? "pause" : "play_arrow"
            label: Media.playing ? I18n.tr("Pause") : I18n.tr("Play")
            tone: "accent"
            radius: Tokens.radiusTile
            onClicked: Media.togglePlaying()
        }
        ToneButton {
            icon: "skip_next"
            label: I18n.tr("Next")
            filled: true
            onClicked: Media.next()
        }
    }
}
