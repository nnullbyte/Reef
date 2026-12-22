import QtQuick
import qs.theme
import qs.services
import qs.components

// The music home widget (SURFACES.md → Home widgets), laid out per size on a MusicSurface:
//   Small   a square: the artwork top left, play/pause top right, title and artist below
//   Medium  a rectangle: the artwork beside the title, artist, wavy progress (seekable)
//           and previous / play-pause / next
//   Large   a square: Medium's player on top, the lyrics (LyricsView) below
// Options: the artwork's shape and the background (the art's color or the theme).
MusicSurface {
    id: root

    Accessible.role: Accessible.Grouping
    Accessible.name: Media.active ? I18n.tr("Music, %1", Media.artist ? Media.title + ", " + Media.artist : Media.title) : I18n.tr("Music, nothing playing")

    // The layout for the size, faded in when the size changes (the card springs meanwhile).
    Loader {
        id: layout
        anchors.fill: parent
        anchors.margins: root.padding
        sourceComponent: root.size === "small" ? small : root.size === "large" ? large : medium
        opacity: fade.value
        onLoaded: fade.restartFrom(0)
    }
    Spring {
        id: fade
        spec: Motion.effectsDefault
        target: 1
    }

    // ── Small ───────────────────────────────────────────────────
    Component {
        id: small
        Item {
            Art {
                width: Tokens.widgetMusicArtSm
                height: Tokens.widgetMusicArtSm
            }
            PlayButton {
                anchors.right: parent.right
                width: Tokens.widgetMusicPlaySm
                height: Tokens.widgetMusicPlaySm
                round: true
            }
            Titles {
                anchors.bottom: parent.bottom
                width: parent.width
            }
        }
    }

    // ── Medium ──────────────────────────────────────────────────
    Component {
        id: medium
        Player {}
    }

    // ── Large ───────────────────────────────────────────────────
    Component {
        id: large
        Item {
            Player {
                id: player
                width: parent.width
                height: Tokens.widgetMusicSmall - root.padding * 2
            }
            LyricsView {
                anchors.top: player.bottom
                anchors.topMargin: root.padding
                anchors.bottom: parent.bottom
                width: parent.width
                ink: root.ink
                fadeColor: root.color
            }
        }
    }

    // The artwork beside the titles, progress and controls (Medium, and Large's top).
    component Player: Item {
        id: player
        Art {
            id: art
            anchors.verticalCenter: parent.verticalCenter
            width: Math.min(player.height, player.width / 2)
            height: width
        }
        Item {
            x: art.width + root.padding
            width: parent.width - x
            height: parent.height

            Titles {
                width: parent.width
            }
            WavyProgress {
                anchors.bottom: controls.top
                anchors.bottomMargin: Tokens.space2
                width: parent.width
                height: Tokens.waveHeight
                visible: Media.active
                progress: Media.progress
                playing: Media.playing
                interactive: root.interactive && Media.canSeek
                color: root.ink
                trackColor: root.track
                onSeek: f => Media.seekTo(f)
            }
            Row {
                id: controls
                anchors.bottom: parent.bottom
                anchors.horizontalCenter: parent.horizontalCenter
                spacing: Tokens.space3
                Control {
                    anchors.verticalCenter: parent.verticalCenter
                    icon: "skip_previous"
                    label: I18n.tr("Previous")
                    available: Media.canGoPrevious
                    onClicked: Media.previous()
                }
                PlayButton {
                    anchors.verticalCenter: parent.verticalCenter
                    width: Tokens.widgetMusicPlay
                    height: Tokens.widgetMusicPlay
                }
                Control {
                    anchors.verticalCenter: parent.verticalCenter
                    icon: "skip_next"
                    label: I18n.tr("Next")
                    available: Media.canGoNext
                    onClicked: Media.next()
                }
            }
        }
    }

    component Art: ShapeImage {
        shape: root.options.art ?? "squircle"
        source: Media.artUrl
        color: root.track
        icon: "music_note"
        iconSize: Tokens.widgetMusicArtIcon
        iconColor: root.ink
    }

    component Titles: Column {
        StyledText {
            width: parent.width
            style: "widgetTitle"
            elide: Text.ElideRight
            color: root.ink
            text: Media.active ? Media.title : I18n.tr("Nothing playing")
        }
        StyledText {
            width: parent.width
            visible: text !== ""
            style: "rowLabel"
            elide: Text.ElideRight
            color: root.softInk
            text: Media.active ? Media.artist : ""
        }
    }

    // Play/pause: radius-play (or round), tightening its corners while pressed.
    component PlayButton: Item {
        id: play
        property bool round: false
        enabled: root.interactive && Media.active
        opacity: Media.active ? 1 : Tokens.disabledOpacity

        activeFocusOnTab: enabled
        Accessible.role: Accessible.Button
        Accessible.name: Media.playing ? I18n.tr("Pause") : I18n.tr("Play")
        Keys.onReturnPressed: Media.togglePlaying()
        Keys.onSpacePressed: Media.togglePlaying()

        Spring {
            id: corner
            spec: Motion.spatialFast
            target: playMouse.pressed ? Tokens.radiusMd : play.round ? Tokens.pill(play.height) : Tokens.radiusPlay
        }
        Rectangle {
            anchors.fill: parent
            radius: corner.value
            color: root.accent
            border.width: play.activeFocus ? 2 : 0
            border.color: root.accentInk
        }
        Icon {
            anchors.centerIn: parent
            name: Media.playing ? "pause" : "play_arrow"
            filled: true
            size: Tokens.iconLg
            color: root.accentInk
        }
        MouseArea {
            id: playMouse
            anchors.fill: parent
            cursorShape: Qt.PointingHandCursor
            onClicked: Media.togglePlaying()
        }
    }

    // Previous and next: an icon on a round hover layer.
    component Control: Item {
        id: control
        property string icon
        property string label
        property bool available: true
        signal clicked

        width: Tokens.widgetMusicControl
        height: Tokens.widgetMusicControl
        enabled: root.interactive && available
        opacity: available ? 1 : Tokens.disabledOpacity

        activeFocusOnTab: enabled
        Accessible.role: Accessible.Button
        Accessible.name: label
        Keys.onReturnPressed: clicked()
        Keys.onSpacePressed: clicked()

        Rectangle {
            anchors.fill: parent
            radius: Tokens.pill(width)
            color: root.ink
            opacity: hover.value
            Spring {
                id: hover
                spec: Motion.effectsFast
                target: controlMouse.pressed ? Tokens.statePressedOpacity : controlMouse.containsMouse ? Tokens.stateHoverOpacity : 0
            }
        }
        Rectangle {
            anchors.fill: parent
            radius: Tokens.pill(width)
            color: "transparent"
            border.width: control.activeFocus ? 2 : 0
            border.color: root.ink
        }
        Icon {
            anchors.centerIn: parent
            name: control.icon
            filled: true
            size: Tokens.iconLg
            color: root.ink
        }
        MouseArea {
            id: controlMouse
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: control.clicked()
        }
    }
}
