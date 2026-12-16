import QtQuick
import Quickshell
import qs.theme
import qs.services
import qs.components

// The Music app's library pages (SURFACES.md → Music → Library), on surface-container-low:
//   songs    every song A–Z (a click plays the list from it)
//   albums   a grid of covers (a click opens the album)
//   artists  a list (a click opens the artist: their songs, album by album)
//   album / artist  a header (cover, name, Play, Shuffle) over its songs
// `filter` (the sidebar's search) narrows each to what matches title, artist or album.
Item {
    id: root

    property string page: "songs"
    property var item: null                  // the album or artist (album / artist pages)
    property string filter: ""

    readonly property string q: filter.trim().toLowerCase()
    function matches(t) {
        return q === "" || t.title.toLowerCase().includes(q) || t.artist.toLowerCase().includes(q) || t.album.toLowerCase().includes(q);
    }
    readonly property var songs: page === "album" || page === "artist" ? (item?.tracks ?? []).filter(matches)
        : page === "songs" ? MusicLibrary.songs.filter(matches) : []
    readonly property var albums: page === "albums" ? MusicLibrary.albums.filter(a => q === "" || a.album.toLowerCase().includes(q) || a.artist.toLowerCase().includes(q)) : []
    readonly property var artists: page === "artists" ? MusicLibrary.artists.filter(a => q === "" || a.name.toLowerCase().includes(q)) : []
    readonly property string subtitle: page === "songs" ? songs.length + (songs.length === 1 ? " song" : " songs")
        : page === "albums" ? albums.length + (albums.length === 1 ? " album" : " albums")
        : page === "artists" ? artists.length + (artists.length === 1 ? " artist" : " artists") : ""

    Component.onCompleted: MusicLibrary.load()

    EmptyState {
        anchors.centerIn: parent
        visible: MusicLibrary.loaded && MusicLibrary.tracks.length === 0
        icon: "library_music"
        text: MusicLibrary.folders.length === 0 ? I18n.tr("No music folders") : I18n.tr("No music in your folders")
        tint: "tertiary"
        buttonText: I18n.tr("Add a folder")
        onClicked: FilePicker.open({ title: I18n.tr("Choose a music folder"), directory: true }, paths => {
            const home = Quickshell.env("HOME");
            const have = Array.from(Config.options.music.folders);
            const add = paths.map(p => p.replace(new RegExp("^" + home + "(?=/|$)"), "~")).filter(p => !have.includes(p));
            Config.options.music.folders = have.concat(add);
        })
    }

    // ── songs (and an album's or artist's) ──
    ListView {
        id: songList
        anchors.fill: parent
        anchors.leftMargin: Tokens.appPagePadding - Tokens.space3
        anchors.rightMargin: Tokens.appPagePadding - Tokens.space3
        visible: root.page === "songs" || root.page === "album" || root.page === "artist"
        clip: true
        boundsBehavior: Flickable.StopAtBounds
        reuseItems: true
        model: visible ? root.songs : []
        header: (root.page === "album" || root.page === "artist") ? detailHeader : null
        footer: Item { width: 1; height: Tokens.space6 }
        Accessible.role: Accessible.List
        Accessible.name: I18n.tr("Songs")
        delegate: SongRow {
            required property var modelData
            required property int index
            width: songList.width
            track: modelData
            showArt: root.page !== "album"
            onPlay: MusicLibrary.play(root.songs, index)
        }
    }

    Component {
        id: detailHeader
        Row {
            width: songList.width
            height: Tokens.musicAlbumHeader + Tokens.space6
            leftPadding: Tokens.space3
            spacing: Tokens.space5
            ShapeImage {
                width: Tokens.musicAlbumHeader
                height: width
                shape: root.page === "artist" ? "circle" : "squircle"
                source: root.page === "artist" ? (root.item?.albums?.[0]?.cover ? "file://" + root.item.albums[0].cover : "") : (root.item?.cover ? "file://" + root.item.cover : "")
                color: Colors.surfaceContainerHigh
                icon: root.page === "artist" ? "person" : "album"
                iconSize: Tokens.widgetMusicArtIcon
                iconColor: Colors.on.surfaceVariant
            }
            Column {
                anchors.verticalCenter: parent.verticalCenter
                width: parent.width - Tokens.musicAlbumHeader - parent.spacing - parent.leftPadding
                spacing: Tokens.space2
                StyledText {
                    width: parent.width
                    elide: Text.ElideRight
                    style: "headlineSm"
                    color: Colors.on.surface
                    text: root.page === "artist" ? (root.item?.name ?? "") : (root.item?.album ?? "")
                    Accessible.role: Accessible.Heading
                }
                StyledText {
                    width: parent.width
                    elide: Text.ElideRight
                    style: "bodyLg"
                    color: Colors.on.surfaceVariant
                    text: {
                        const n = root.item?.tracks?.length ?? 0;
                        const songs = I18n.trn("%1 song", "%1 songs", n);
                        if (root.page === "artist")
                            return I18n.trn("%1 album", "%1 albums", root.item?.albums?.length ?? 0) + " · " + songs;
                        return [root.item?.artist ?? "", root.item?.year > 0 ? String(root.item.year) : "", songs].filter(s => s !== "").join(" · ");
                    }
                }
                Item { width: 1; height: Tokens.space1 }
                Row {
                    spacing: Tokens.space2
                    ToneButton {
                        icon: "play_arrow"
                        text: I18n.tr("Play")
                        tone: "accent"
                        onClicked: MusicLibrary.play(root.songs, 0)
                    }
                    ToneButton {
                        icon: "shuffle"
                        text: I18n.tr("Shuffle")
                        tone: "secondary"
                        onClicked: MusicLibrary.shuffle(root.songs)
                    }
                }
            }
        }
    }

    // ── albums ──
    GridView {
        id: albumGrid
        anchors.fill: parent
        anchors.leftMargin: Tokens.appPagePadding - Tokens.space2
        anchors.rightMargin: Tokens.appPagePadding - Tokens.space2
        visible: root.page === "albums"
        clip: true
        boundsBehavior: Flickable.StopAtBounds
        readonly property int columns: Math.max(1, Math.ceil(width / (Tokens.musicAlbum + Tokens.space4)))
        cellWidth: width / columns
        // The cover, then its two lines (measured, so the window's text scale counts).
        cellHeight: cellWidth - Tokens.space4 + Tokens.space2 * 3 + measureTitle.height + measureArtist.height + Tokens.space3
        StyledText { id: measureTitle; visible: false; style: "titleMd"; text: I18n.tr("Ag") }
        StyledText { id: measureArtist; visible: false; style: "bodyMd"; text: I18n.tr("Ag") }
        model: visible ? root.albums : []
        Accessible.role: Accessible.List
        Accessible.name: I18n.tr("Albums")
        delegate: Item {
            id: tile
            required property var modelData
            width: albumGrid.cellWidth
            height: albumGrid.cellHeight
            activeFocusOnTab: true
            Accessible.role: Accessible.Button
            Accessible.name: modelData.album + ", " + modelData.artist
            Keys.onReturnPressed: root.openAlbum(modelData)
            Column {
                x: Tokens.space2
                y: Tokens.space2
                width: parent.width - Tokens.space4
                spacing: Tokens.space2
                ShapeImage {
                    width: parent.width
                    height: width
                    shape: "squircle"
                    source: tile.modelData.cover ? "file://" + tile.modelData.cover : ""
                    color: Colors.surfaceContainerHigh
                    icon: "album"
                    iconSize: Tokens.widgetMusicArtIcon
                    iconColor: Colors.on.surfaceVariant
                    // Pointed at it grows a little; pressed it gives.
                    scale: press.value
                    Spring {
                        id: press
                        spec: Motion.spatialFast
                        target: tileMouse.pressed ? 0.97 : tileMouse.containsMouse || tile.activeFocus ? 1.03 : 1
                    }
                }
                StyledText {
                    width: parent.width
                    elide: Text.ElideRight
                    style: "titleMd"
                    color: Colors.on.surface
                    text: tile.modelData.album
                }
                StyledText {
                    width: parent.width
                    elide: Text.ElideRight
                    style: "bodyMd"
                    color: Colors.on.surfaceVariant
                    text: tile.modelData.artist
                }
            }
            MouseArea {
                id: tileMouse
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: root.openAlbum(tile.modelData)
            }
        }
    }

    // ── artists ──
    ListView {
        id: artistList
        anchors.fill: parent
        anchors.leftMargin: Tokens.appPagePadding - Tokens.space3
        anchors.rightMargin: Tokens.appPagePadding - Tokens.space3
        visible: root.page === "artists"
        clip: true
        boundsBehavior: Flickable.StopAtBounds
        model: visible ? root.artists : []
        Accessible.role: Accessible.List
        Accessible.name: I18n.tr("Artists")
        delegate: Item {
            id: artistRow
            required property var modelData
            width: artistList.width
            height: Tokens.musicRow
            activeFocusOnTab: true
            Accessible.role: Accessible.Button
            Accessible.name: modelData.name
            Keys.onReturnPressed: root.openArtist(modelData)
            Rectangle {
                anchors.fill: parent
                radius: Tokens.radiusMd
                color: artistMouse.containsMouse ? Qt.alpha(Colors.on.surface, Tokens.stateHoverOpacity) : "transparent"
                border.width: artistRow.activeFocus ? 2 : 0
                border.color: Colors.primary
            }
            Row {
                x: Tokens.space3
                anchors.verticalCenter: parent.verticalCenter
                spacing: Tokens.space3
                ShapeImage {
                    anchors.verticalCenter: parent.verticalCenter
                    width: Tokens.musicRowArt
                    height: width
                    shape: "circle"
                    source: artistRow.modelData.albums[0]?.cover ? "file://" + artistRow.modelData.albums[0].cover : ""
                    color: Colors.surfaceContainerHigh
                    icon: "person"
                    iconSize: Tokens.iconMd
                    iconColor: Colors.on.surfaceVariant
                }
                Column {
                    anchors.verticalCenter: parent.verticalCenter
                    StyledText {
                        style: "titleMd"
                        color: Colors.on.surface
                        text: artistRow.modelData.name
                    }
                    StyledText {
                        style: "bodyMd"
                        color: Colors.on.surfaceVariant
                        text: I18n.trn("%1 album", "%1 albums", artistRow.modelData.albums.length) + " · " + I18n.trn("%1 song", "%1 songs", artistRow.modelData.tracks.length)
                    }
                }
            }
            MouseArea {
                id: artistMouse
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: root.openArtist(artistRow.modelData)
            }
        }
    }

    function openAlbum(a) {
        Media.pageItem = a;
        Media.page = "album";
    }
    function openArtist(a) {
        Media.pageItem = a;
        Media.page = "artist";
    }

    // A song: its cover (not on an album's page, where its number is), title and artist,
    // album and length. Playing now: the title in primary with an equalizer glyph.
    component SongRow: Item {
        id: row
        property var track: ({})
        property bool showArt: true
        readonly property bool current: MusicLibrary.nowPath === track.path
        signal play
        height: Tokens.musicRow
        activeFocusOnTab: true
        Accessible.role: Accessible.Button
        Accessible.name: track.title + (track.artist ? ", " + track.artist : "")
        Keys.onReturnPressed: play()
        Keys.onSpacePressed: play()

        Rectangle {
            anchors.fill: parent
            radius: Tokens.radiusMd
            color: row.current ? Colors.secondaryContainer : rowMouse.containsMouse ? Qt.alpha(Colors.on.surface, Tokens.stateHoverOpacity) : "transparent"
            border.width: row.activeFocus ? 2 : 0
            border.color: Colors.primary
        }
        Item {
            id: lead
            x: Tokens.space3
            anchors.verticalCenter: parent.verticalCenter
            width: Tokens.musicRowArt
            height: Tokens.musicRowArt
            ShapeImage {
                anchors.fill: parent
                visible: row.showArt
                shape: "squircle"
                source: row.track.cover ? "file://" + row.track.cover : ""
                color: Colors.surfaceContainerHigh
                icon: "music_note"
                iconSize: Tokens.iconMd
                iconColor: Colors.on.surfaceVariant
            }
            StyledText {
                anchors.centerIn: parent
                visible: !row.showArt
                style: "labelLg"
                color: Colors.on.surfaceVariant
                text: row.current ? "" : row.track.track > 0 ? String(row.track.track) : "·"
            }
            Icon {
                anchors.centerIn: parent
                visible: !row.showArt && row.current
                name: "equalizer"
                size: Tokens.iconMd
                color: Colors.on.secondaryContainer
            }
        }
        Column {
            anchors.left: lead.right
            anchors.leftMargin: Tokens.space3
            anchors.right: meta.left
            anchors.rightMargin: Tokens.space4
            anchors.verticalCenter: parent.verticalCenter
            StyledText {
                width: parent.width
                elide: Text.ElideRight
                style: "titleMd"
                color: row.current ? Colors.on.secondaryContainer : Colors.on.surface
                text: row.track.title
            }
            StyledText {
                width: parent.width
                visible: text !== ""
                elide: Text.ElideRight
                style: "bodyMd"
                color: row.current ? Colors.on.secondaryContainer : Colors.on.surfaceVariant
                text: row.track.artist
            }
        }
        Row {
            id: meta
            anchors.right: parent.right
            anchors.rightMargin: Tokens.space3
            anchors.verticalCenter: parent.verticalCenter
            spacing: Tokens.space4
            StyledText {
                width: Math.min(implicitWidth, row.width * 0.28)
                visible: row.showArt && text !== "" && row.width > Tokens.musicAlbum * 3
                elide: Text.ElideRight
                style: "bodyMd"
                color: row.current ? Colors.on.secondaryContainer : Colors.on.surfaceVariant
                text: row.track.album
            }
            StyledText {
                style: "labelMd"
                color: row.current ? Colors.on.secondaryContainer : Colors.on.surfaceVariant
                text: row.track.duration > 0 ? Media.formatTime(row.track.duration) : ""
            }
        }
        MouseArea {
            id: rowMouse
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: row.play()
        }
    }
}
