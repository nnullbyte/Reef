import QtQuick
import qs.theme
import qs.services
import qs.components

// The music lock widget, on secondary-container: the artwork (cookie-12), the title and
// artist, previous / play-pause / next and a wavy progress line. Small is the artwork with
// play-pause; large stacks the artwork above the rest.
LockTile {
    id: root

    color: Colors.secondaryContainer
    readonly property color ink: Colors.on.secondaryContainer
    readonly property real art: size === "large" ? innerW * 0.55 : size === "wide" ? innerH : innerW - Tokens.space4

    Accessible.role: Accessible.Grouping
    Accessible.name: Media.active ? I18n.tr("Music, %1", Media.artist ? Media.title + ", " + Media.artist : Media.title) : I18n.tr("Music, nothing playing")

    ShapeImage {
        id: artwork
        x: root.size === "wide" ? root.pad : (root.width - width) / 2
        y: root.size === "small" ? (root.height - height) / 2 - Tokens.space2 : root.pad
        width: root.art
        height: root.art
        shape: "cookie12"
        source: root.live && Media.active ? Media.artUrl : ""
        icon: "music_note"
        iconSize: Tokens.iconLg
        color: Colors.surfaceContainerHigh
        iconColor: root.ink
    }
    // Small: play-pause on the artwork.
    CayButton {
        visible: root.size === "small" && Media.active
        anchors.right: parent.right
        anchors.bottom: parent.bottom
        anchors.margins: Tokens.space2
        size: Tokens.lockIslandButton
        icon: Media.playing ? "pause" : "play_arrow"
        label: Media.playing ? I18n.tr("Pause") : I18n.tr("Play")
        selected: true
        selectedColor: Colors.primary
        selectedContentColor: Colors.on.primary
        onClicked: Media.togglePlaying()
    }

    Column {
        visible: root.size !== "small"
        x: root.size === "wide" ? artwork.x + artwork.width + Tokens.space3 : root.pad
        y: root.size === "wide" ? root.pad : artwork.y + artwork.height + Tokens.space3
        width: root.size === "wide" ? root.width - x - root.pad : root.innerW
        spacing: Tokens.spaceHalf

        StyledText {
            width: parent.width
            horizontalAlignment: root.size === "large" ? Text.AlignHCenter : Text.AlignLeft
            elide: Text.ElideRight
            style: "islandTitle"
            color: root.ink
            text: Media.active ? Media.title : I18n.tr("Nothing playing")
        }
        StyledText {
            width: parent.width
            visible: text !== ""
            horizontalAlignment: root.size === "large" ? Text.AlignHCenter : Text.AlignLeft
            elide: Text.ElideRight
            style: "bodySm"
            color: root.ink
            opacity: Tokens.widgetSecondaryOpacity
            text: Media.artist
        }
        Item {
            width: 1
            height: Tokens.space1
        }
        WavyProgress {
            visible: Media.active && Media.length > 0
            width: parent.width
            progress: Media.progress
            playing: Media.playing && root.live
            interactive: Media.canSeek
            color: root.ink
            onSeek: f => Media.seekTo(f)
        }
        Row {
            anchors.horizontalCenter: root.size === "large" ? parent.horizontalCenter : undefined
            visible: Media.active
            spacing: Tokens.space1
            CayButton {
                anchors.verticalCenter: parent.verticalCenter
                icon: "skip_previous"
                label: I18n.tr("Previous track")
                contentColor: root.ink
                filled: false
                enabled: Media.canGoPrevious
                onClicked: Media.previous()
            }
            CayButton {
                anchors.verticalCenter: parent.verticalCenter
                size: Tokens.lockIslandButton
                icon: Media.playing ? "pause" : "play_arrow"
                label: Media.playing ? I18n.tr("Pause") : I18n.tr("Play")
                selected: true
                selectedColor: Colors.primary
                selectedContentColor: Colors.on.primary
                onClicked: Media.togglePlaying()
            }
            CayButton {
                anchors.verticalCenter: parent.verticalCenter
                icon: "skip_next"
                label: I18n.tr("Next track")
                contentColor: root.ink
                filled: false
                enabled: Media.canGoNext
                onClicked: Media.next()
            }
        }
    }
}
