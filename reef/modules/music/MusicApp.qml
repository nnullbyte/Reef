import QtQuick
import Quickshell
import Quickshell.Services.Mpris
import qs.theme
import qs.services
import qs.components
import qs.modules.island
import qs.modules.home

// The Music app (SURFACES.md → Music): a front end for whatever plays over MPRIS (Spotify,
// browsers, mpv…) on the window Reef's apps share (AppWindow). Pages: Now playing (the art,
// the track, wavy progress, the controls, the player's volume, a visualizer in the art's
// color) and Lyrics (LyricsView, large). The sidebar lists the players; choosing one makes it
// the shell's player (Media.choose) until another one starts playing. With "Color from the
// album art" the page takes the art's tint (Media.artTint, on-art-tint text on it).
// Loaded only while open (shell.qml).
AppWindow {
    id: root

    title: I18n.tr("Music")
    closeLabel: I18n.tr("Close Music")
    designWidth: Tokens.musicWidth
    designHeight: Tokens.musicHeight

    searchPlaceholder: library ? I18n.tr("Search your music") : ""

    onClosed: Media.close()
    onCloseRequested: Media.close()
    onEscapePressed: {
        if (searchText !== "")
            searchText = "";
        else if (Media.page === "album" || Media.page === "artist")
            root.back();
        else
            Media.close();
    }
    onPageRequested: index => {
        const all = rows.concat(libraryRows);
        if (index < all.length)
            Media.page = all[index].id;
    }

    readonly property var rows: [
        { id: "now", icon: "music_note", text: I18n.tr("Now playing") },
        { id: "lyrics", icon: "lyrics", text: I18n.tr("Lyrics") }
    ]
    // The local library (MusicLibrary, played with mpv).
    readonly property var libraryRows: [
        { id: "songs", icon: "queue_music", text: I18n.tr("Songs") },
        { id: "albums", icon: "album", text: I18n.tr("Albums") },
        { id: "artists", icon: "person", text: I18n.tr("Artists") }
    ]
    readonly property bool library: ["songs", "albums", "artists", "album", "artist"].includes(Media.page)
    // An album or artist page goes back to the list it came from.
    property string _from: "albums"
    function back() {
        Media.page = _from;
        Media.pageItem = null;
    }
    Connections {
        target: Media
        function onPageChanged() {
            if (["songs", "albums", "artists"].includes(Media.page))
                root._from = Media.page;
        }
    }

    // The page's colors: the art's tint (white text on it is at least 4.5:1), or the theme's.
    // The library is always on the theme's colors.
    readonly property bool wantsTint: Config.options.music.tinted
    readonly property bool tinted: wantsTint && Media.artTint !== "" && !library
    readonly property color ink: tinted ? Colors.on.artTint : Colors.on.surface
    readonly property color softInk: tinted ? Qt.alpha(Colors.on.artTint, Tokens.widgetSecondaryOpacity) : Colors.on.surfaceVariant
    readonly property color accent: tinted ? Colors.on.artTint : Colors.primary
    readonly property color onAccent: tinted ? Media.artTint : Colors.on.primary
    readonly property color control: tinted ? Qt.alpha(Colors.on.artTint, Tokens.stateHoverOpacity * 2) : Colors.surfaceContainerHigh

    // Media reads the art's color only while something shows it.
    property bool _counted: false
    function _count(on) {
        if (on === _counted)
            return;
        _counted = on;
        Media.artTintUsers += on ? 1 : -1;
    }
    onWantsTintChanged: _count(wantsTint)
    Component.onCompleted: _count(wantsTint)
    Component.onDestruction: _count(false)

    navItems: [
        Column {
            width: parent.width
            spacing: Tokens.spaceHalf
            Accessible.role: Accessible.Grouping
            Accessible.name: I18n.tr("Music pages")
            Repeater {
                model: root.rows
                AppNavRow {
                    required property var modelData
                    required property int index
                    width: parent.width
                    icon: modelData.icon
                    text: modelData.text
                    first: index === 0
                    last: index === root.rows.length - 1
                    current: Media.page === modelData.id
                    onClicked: Media.page = modelData.id
                }
            }
        },
        Item {
            width: parent.width
            height: Tokens.space4
        },
        StyledText {
            visible: !(root.compact && !root.railOpen)
            leftPadding: Tokens.space4
            bottomPadding: Tokens.space2
            style: "labelMd"
            color: Colors.on.surfaceVariant
            text: I18n.tr("Library")
            Accessible.role: Accessible.Heading
        },
        Column {
            width: parent.width
            spacing: Tokens.spaceHalf
            Accessible.role: Accessible.Grouping
            Accessible.name: I18n.tr("Library")
            Repeater {
                model: root.libraryRows
                AppNavRow {
                    required property var modelData
                    required property int index
                    width: parent.width
                    icon: modelData.icon
                    text: modelData.text
                    tint: "secondary"
                    first: index === 0
                    last: index === root.libraryRows.length - 1
                    current: Media.page === modelData.id || (modelData.id === root._from && (Media.page === "album" || Media.page === "artist"))
                    onClicked: Media.page = modelData.id
                }
            }
        },
        Item {
            width: parent.width
            height: Tokens.space4
            visible: Media.players.length > 0
        },
        StyledText {
            visible: Media.players.length > 0 && !(root.compact && !root.railOpen)
            leftPadding: Tokens.space4
            bottomPadding: Tokens.space2
            style: "labelMd"
            color: Colors.on.surfaceVariant
            text: I18n.tr("Players")
            Accessible.role: Accessible.Heading
        },
        Column {
            width: parent.width
            spacing: Tokens.spaceHalf
            Accessible.role: Accessible.Grouping
            Accessible.name: I18n.tr("Players")
            Repeater {
                model: Media.players
                AppNavRow {
                    id: playerRow
                    required property var modelData
                    required property int index
                    width: parent.width
                    icon: modelData.isPlaying ? "equalizer" : "pause"
                    text: modelData.identity || "Player"
                    tint: "tertiary"
                    first: index === 0
                    last: index === Media.players.length - 1
                    current: Media.player === modelData
                    onClicked: Media.choose(modelData)
                }
            }
        }
    ]

    // ── the page ──
    Rectangle {
        anchors.fill: parent
        color: pageFill.value
        ColorSpring {
            id: pageFill
            target: root.tinted ? Media.artTint : Colors.surfaceContainerLow
        }
    }

    // Header: the page's title.
    Item {
        id: header
        z: 1
        width: parent.width
        height: Math.max(Tokens.space3 * 2 + Tokens.settingsClose, titleColumn.height + Tokens.space3 * 2)
        CayButton {
            id: backButton
            visible: Media.page === "album" || Media.page === "artist"
            x: Tokens.appPagePadding - Tokens.space2
            anchors.verticalCenter: parent.verticalCenter
            size: Tokens.appTool
            icon: "arrow_back"
            label: I18n.tr("Back")
            onClicked: root.back()
        }
        Column {
            id: titleColumn
            x: backButton.visible ? backButton.x + backButton.width + Tokens.space2 : Tokens.appPagePadding
            anchors.verticalCenter: parent.verticalCenter
            width: parent.width - x - Tokens.settingsClose - Tokens.space3 * 3
            StyledText {
                width: parent.width
                elide: Text.ElideRight
                style: "settingsTitle"
                color: root.ink
                text: Media.page === "album" ? I18n.tr("Album") : Media.page === "artist" ? I18n.tr("Artist") : root.rows.concat(root.libraryRows).find(r => r.id === Media.page)?.text ?? ""
                Accessible.role: Accessible.Heading
            }
            StyledText {
                width: parent.width
                visible: text !== ""
                elide: Text.ElideRight
                style: "bodyLg"
                color: root.softInk
                text: libraryLoader.item?.subtitle ?? ""
            }
        }
    }

    // ── the library ──
    Loader {
        id: libraryLoader
        anchors.top: header.bottom
        anchors.bottom: parent.bottom
        width: parent.width
        active: root.library
        sourceComponent: LibraryPage {
            page: Media.page
            item: Media.pageItem
            filter: root.searchText
        }
    }

    EmptyState {
        anchors.centerIn: parent
        visible: !Media.active && !root.library
        icon: "music_off"
        text: I18n.tr("Nothing playing")
        tint: "tertiary"
    }

    // ── Now playing ──
    Item {
        id: nowPage
        anchors.top: header.bottom
        anchors.bottom: parent.bottom
        width: parent.width
        visible: Media.active && Media.page === "now"

        Column {
            id: nowColumn
            anchors.horizontalCenter: parent.horizontalCenter
            y: Math.max(0, (parent.height - (Config.options.music.visualizer ? Tokens.musicVisualizerHeight : 0) - height) / 2)
            width: Math.min(parent.width - Tokens.appPagePadding * 2, Tokens.musicArt * 1.6)
            spacing: Tokens.space5

            ShapeImage {
                anchors.horizontalCenter: parent.horizontalCenter
                width: Math.min(Tokens.musicArt, nowPage.height * 0.45)
                height: width
                shape: "squircle"
                source: Media.artUrl
                color: root.control
                icon: "music_note"
                iconSize: Tokens.widgetMusicArtIcon * 2
                iconColor: root.ink
                Accessible.role: Accessible.Graphic
                Accessible.name: Media.album !== "" ? I18n.tr("Album art: %1", Media.album) : I18n.tr("Album art")
            }

            Column {
                width: parent.width
                spacing: Tokens.space1
                StyledText {
                    width: parent.width
                    horizontalAlignment: Text.AlignHCenter
                    elide: Text.ElideRight
                    style: "headlineSm"
                    color: root.ink
                    text: Media.title
                }
                StyledText {
                    width: parent.width
                    horizontalAlignment: Text.AlignHCenter
                    elide: Text.ElideRight
                    style: "bodyLg"
                    color: root.softInk
                    text: [Media.artist, Media.album].filter(s => s !== "").join(" · ")
                }
            }

            // Progress: elapsed, the wave, length.
            Row {
                width: parent.width
                spacing: Tokens.space3
                StyledText {
                    id: elapsed
                    anchors.verticalCenter: parent.verticalCenter
                    width: Math.max(implicitWidth, total.implicitWidth)
                    horizontalAlignment: Text.AlignRight
                    style: "labelMd"
                    color: root.softInk
                    text: Media.formatTime(Media.position)
                }
                WavyProgress {
                    anchors.verticalCenter: parent.verticalCenter
                    width: parent.width - elapsed.width - total.width - parent.spacing * 2
                    progress: Media.progress
                    playing: Media.playing
                    interactive: Media.canSeek
                    color: root.accent
                    trackColor: Qt.alpha(root.ink, Tokens.widgetTrackOpacity)
                    onSeek: f => Media.seekTo(f)
                    Accessible.role: Accessible.Slider
                    Accessible.name: I18n.tr("Position")
                }
                StyledText {
                    id: total
                    anchors.verticalCenter: parent.verticalCenter
                    style: "labelMd"
                    color: root.softInk
                    text: Media.length > 0 ? Media.formatTime(Media.length) : ""
                }
            }

            // Controls.
            Row {
                anchors.horizontalCenter: parent.horizontalCenter
                spacing: Tokens.space5
                IslandButton {
                    anchors.verticalCenter: parent.verticalCenter
                    width: Tokens.musicControl
                    height: Tokens.musicControl
                    color: "transparent"
                    filled: false
                    icon: "shuffle"
                    contentColor: Media.shuffle ? root.accent : root.softInk
                    enabledState: Media.shuffleSupported
                    label: Media.shuffle ? I18n.tr("Shuffle on") : I18n.tr("Shuffle off")
                    onClicked: Media.toggleShuffle()
                }
                IslandButton {
                    anchors.verticalCenter: parent.verticalCenter
                    width: Tokens.musicControl
                    height: Tokens.musicControl
                    color: root.control
                    contentColor: root.ink
                    icon: "skip_previous"
                    enabledState: Media.canGoPrevious
                    label: I18n.tr("Previous")
                    onClicked: Media.previous()
                }
                IslandButton {
                    anchors.verticalCenter: parent.verticalCenter
                    width: Tokens.musicPlayWidth
                    height: Tokens.musicPlayHeight
                    radius: Tokens.radiusPlay
                    color: root.accent
                    contentColor: root.onAccent
                    icon: Media.playing ? "pause" : "play_arrow"
                    iconSize: Tokens.iconLg + Tokens.space1
                    label: Media.playing ? I18n.tr("Pause") : I18n.tr("Play")
                    onClicked: Media.togglePlaying()
                }
                IslandButton {
                    anchors.verticalCenter: parent.verticalCenter
                    width: Tokens.musicControl
                    height: Tokens.musicControl
                    color: root.control
                    contentColor: root.ink
                    icon: "skip_next"
                    enabledState: Media.canGoNext
                    label: I18n.tr("Next")
                    onClicked: Media.next()
                }
                IslandButton {
                    anchors.verticalCenter: parent.verticalCenter
                    width: Tokens.musicControl
                    height: Tokens.musicControl
                    color: "transparent"
                    filled: false
                    icon: Media.loopState === MprisLoopState.Track ? "repeat_one" : "repeat"
                    contentColor: Media.loopState !== MprisLoopState.None ? root.accent : root.softInk
                    enabledState: Media.loopSupported
                    label: Media.loopState === MprisLoopState.Track ? I18n.tr("Repeat one") : Media.loopState === MprisLoopState.Playlist ? I18n.tr("Repeat all") : I18n.tr("Repeat off")
                    onClicked: Media.cycleLoop()
                }
            }

            // The player's own volume (not the system's), when it has one.
            ExpressiveSlider {
                anchors.horizontalCenter: parent.horizontalCenter
                width: parent.width * 0.6
                visible: Media.volumeSupported
                icon: Media.volume <= 0 ? "volume_off" : "volume_up"
                label: I18n.tr("Player volume")
                value: Media.volume
                onMoved: v => Media.setVolume(v)
            }
        }

        // Built only while it shows, so cava runs only then.
        Loader {
            anchors.bottom: parent.bottom
            width: parent.width
            height: Tokens.musicVisualizerHeight
            active: Config.options.music.visualizer && nowPage.visible
            sourceComponent: VisualizerBars {
                style: "bars"
                color: root.accent
                fromArtwork: !root.tinted
                opacity: Config.options.visualizer.opacity
            }
        }
    }

    // ── Lyrics ──
    // Built only on its page, so lyrics are looked up only then.
    Loader {
        anchors.top: header.bottom
        anchors.bottom: parent.bottom
        anchors.bottomMargin: Tokens.space6
        anchors.horizontalCenter: parent.horizontalCenter
        width: Math.min(parent.width - Tokens.appPagePadding * 2, Tokens.notesColumn)
        active: Media.active && Media.page === "lyrics"
        sourceComponent: LyricsView {
            ink: root.ink
            fadeColor: pageFill.value
        }
    }
}
