import QtQuick
import qs.theme
import qs.services
import qs.components

// The current song's lyrics (services/Lyrics) for the music and lyrics widgets.
// Synced lyrics keep the line being sung widget-lyrics-anchor from the top at full
// opacity and size, the rest at widget-lyric-dim and widget-lyric-dim-scale; the lines
// scroll on a spatial spring. Plain
// lyrics scroll with the song's progress. The edges fade into `fadeColor`.
//
//   LyricsView { ink: card.ink; fadeColor: card.color }
Item {
    id: root

    property color ink: Colors.on.surface
    property color fadeColor: Colors.surfaceContainerHigh

    readonly property bool showing: Media.active && Lyrics.status === "ready" && Lyrics.lines.length > 0
    readonly property string message: !Media.active ? I18n.tr("Nothing playing")
        : Lyrics.status === "loading" || Lyrics.status === "idle" ? I18n.tr("Looking for lyrics…")
        : Lyrics.status === "instrumental" ? I18n.tr("Instrumental")
        : I18n.tr("No lyrics for this song")

    Accessible.role: Accessible.StaticText
    Accessible.name: showing ? (Lyrics.synced && Lyrics.current >= 0 ? Lyrics.lines[Lyrics.current].text : I18n.tr("Lyrics")) : message

    // Lyrics are looked up only while a view wants them.
    Component.onCompleted: Lyrics.users++
    Component.onDestruction: Lyrics.users--

    readonly property real _maxScroll: Math.max(0, lines.height - height)
    readonly property real _wanted: {
        if (!showing)
            return 0;
        if (!Lyrics.synced)
            return Media.progress * _maxScroll;
        const item = Lyrics.current >= 0 ? repeater.itemAt(Lyrics.current) : null;
        const y = item ? item.y - height * Tokens.widgetLyricsAnchor : 0;
        return Math.max(0, Math.min(_maxScroll, y));
    }
    Spring {
        id: scroll
        spec: Motion.spatialDefault
        target: root._wanted
    }
    // A new song starts at its top (restartFrom keeps the target's binding; snap wouldn't).
    Connections {
        target: Lyrics
        function onLinesChanged() { scroll.restartFrom(0); }
    }

    Item {
        anchors.fill: parent
        clip: true
        visible: root.showing

        Column {
            id: lines
            y: -scroll.value
            width: parent.width
            spacing: Tokens.space2

            Repeater {
                id: repeater
                model: Lyrics.lines

                StyledText {
                    id: line
                    required property var modelData
                    required property int index
                    readonly property bool now: !Lyrics.synced || index === Lyrics.current
                    width: lines.width
                    style: "widgetLyric"
                    wrapMode: Text.WordWrap
                    color: root.ink
                    // A blank timed line is an instrumental break.
                    text: modelData.text !== "" ? modelData.text : "•••"
                    opacity: dim.value
                    transformOrigin: Item.Left
                    scale: grow.value
                    Spring {
                        id: dim
                        spec: Motion.effectsDefault
                        target: line.now ? 1 : Tokens.widgetLyricDimOpacity
                    }
                    Spring {
                        id: grow
                        spec: Motion.spatialDefault
                        target: line.now ? 1 : Tokens.widgetLyricDimScale
                    }
                }
            }
        }

        // The edges fade into the card.
        Rectangle {
            width: parent.width
            height: Tokens.widgetMusicLyricsFade
            visible: scroll.value > 0
            gradient: Gradient {
                GradientStop { position: 0; color: root.fadeColor }
                GradientStop { position: 1; color: Qt.alpha(root.fadeColor, 0) }
            }
        }
        Rectangle {
            anchors.bottom: parent.bottom
            width: parent.width
            height: Tokens.widgetMusicLyricsFade
            visible: scroll.value < root._maxScroll
            gradient: Gradient {
                GradientStop { position: 0; color: Qt.alpha(root.fadeColor, 0) }
                GradientStop { position: 1; color: root.fadeColor }
            }
        }
    }

    Column {
        anchors.centerIn: parent
        width: parent.width
        visible: !root.showing
        spacing: Tokens.space2
        Icon {
            anchors.horizontalCenter: parent.horizontalCenter
            name: "lyrics"
            filled: true
            size: Tokens.iconLg
            color: root.ink
        }
        StyledText {
            width: parent.width
            horizontalAlignment: Text.AlignHCenter
            wrapMode: Text.WordWrap
            style: "bodyMd"
            color: root.ink
            text: root.message
        }
    }
}
