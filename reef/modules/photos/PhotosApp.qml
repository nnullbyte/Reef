import QtQuick
import qs.theme
import qs.services
import qs.components

// The Photos app (SURFACES.md → Photos; apps/Photos) on the window Reef's apps share,
// photos-app-width wide. The sidebar: Search photos (names and dates), New album, then the
// Library (All photos, Screenshots, Recordings; primary tint) and Albums: the root folders'
// subfolders, each with its cover and a count; one with subfolders opens into them.
// Dropping pictures on an album moves them there. The content: the album's name, how
// many and where, with zoom, Select, Rename (albums) and Slideshow; while selecting, an
// action bar (how many, Copy, Add to Shelf, Move to album…, Trash, Cancel). The grid of
// pictures by date (PhotoGrid), and the Viewer over the whole window.
//
// Keys: Ctrl+F searches, Ctrl+N makes an album, Ctrl+A selects all, Ctrl+Z undoes the last
// move or rename, Ctrl+= / Ctrl+- zoom the grid, Delete trashes the selection; Escape
// closes the editor, the viewer, a dialog, the selection, the search, then the window.
AppWindow {
    id: root

    title: I18n.tr("Photos")
    closeLabel: I18n.tr("Close Photos")
    designWidth: Tokens.photosAppWidth
    searchPlaceholder: I18n.tr("Search photos")
    actionText: I18n.tr("New album")
    actionIcon: "create_new_folder"

    onClosed: Photos.close()
    onCloseRequested: Photos.close()
    onActionTriggered: newAlbum()
    onSearchTextChanged: Photos.query = searchText
    onPageRequested: index => {
        const views = ["all", "screenshots", "recordings"];
        if (index < views.length)
            Photos.view = views[index];
        else if (index - 3 < Photos.albums.length)
            root.showAlbum(Photos.albums[index - 3].path);
    }
    onEscapePressed: {
        if (viewer.open)
            viewer.back();
        else if (nameDialog.open)
            nameDialog.close();
        else if (moveMenu.open)
            moveMenu.open = false;
        else if (Photos.selecting)
            Photos.clearSelection();
        else if (searchText !== "")
            searchText = "";
        else
            Photos.close();
    }
    Component.onCompleted: searchText = Photos.query

    Shortcut {
        sequence: "Ctrl+N"
        onActivated: root.newAlbum()
    }
    Shortcut {
        sequence: "Ctrl+Z"
        enabled: !viewer.open
        onActivated: Photos.undo()
    }
    Shortcut {
        sequence: "Ctrl+A"
        enabled: !viewer.open && !root.searchField.activeFocus
        onActivated: {
            Photos.selecting = true;
            Photos.selected = Photos.shown.map(f => f.path);
        }
    }
    Shortcut {
        sequences: ["Ctrl+=", "Ctrl++"]
        enabled: !viewer.open
        onActivated: root.zoomGrid(1)
    }
    Shortcut {
        sequence: "Ctrl+-"
        enabled: !viewer.open
        onActivated: root.zoomGrid(-1)
    }
    Shortcut {
        sequence: "Delete"
        enabled: !viewer.open && Photos.selected.length > 0
        onActivated: Photos.trash(Photos.selected)
    }

    Connections {
        target: Photos
        function onViewRequested(path) {
            root.openFile(Photos.files.find(f => f.path === path), null);
        }
    }

    function newAlbum() {
        nameDialog.ask(I18n.tr("New album"), I18n.tr("Create"), "", name => Photos.newAlbum(name));
    }
    function showAlbum(path) {
        root.searchText = "";
        Photos.view = "album";
        Photos.album = path;
    }
    function zoomGrid(d) {
        const o = Config.options.photos;
        o.row = Math.max(Tokens.photosRowMin / Tokens.zoom, Math.min(Tokens.photosRowMax / Tokens.zoom, o.row + d * Tokens.photosRowStep / Tokens.zoom));
    }
    function openFile(f, from) {
        if (!f)
            return;
        // Pictures and videos alike open in the viewer (videos play there).
        viewer.show(Photos.shown, f.path, from);
    }

    // ── sidebar ──
    readonly property var libraryRows: [
        { id: "all", icon: "photo_library", text: I18n.tr("All photos"), count: Photos.files.length },
        { id: "screenshots", icon: "screenshot_monitor", text: I18n.tr("Screenshots"), count: Photos.count(Photos.screenshots) },
        { id: "recordings", icon: "videocam", text: I18n.tr("Recordings"), count: Photos.count(Photos.recordings) }
    ]
    navItems: [
        Column {
            width: parent.width
            spacing: Tokens.spaceHalf
            Accessible.role: Accessible.Grouping
            Accessible.name: I18n.tr("Library")
            Repeater {
                model: root.libraryRows
                AppNavRow {
                    id: libRow
                    required property var modelData
                    required property int index
                    width: parent.width
                    icon: modelData.icon
                    text: modelData.text
                    tint: "primary"
                    first: index === 0
                    last: index === root.libraryRows.length - 1
                    current: Photos.query === "" && Photos.view === modelData.id
                    onClicked: {
                        root.searchText = "";
                        Photos.view = modelData.id;
                    }
                    StyledText {
                        visible: libRow.showLabel && Photos.loaded
                        style: "labelMd"
                        color: Colors.on.surfaceVariant
                        text: libRow.modelData.count.toLocaleString(I18n.locale, "f", 0)
                    }
                }
            }
        },
        StyledText {
            visible: !root.folded && Photos.albums.length > 0
            topPadding: Tokens.space3
            bottomPadding: Tokens.space1
            leftPadding: Tokens.space3
            style: "settingsSection"
            color: Colors.on.surfaceVariant
            text: I18n.tr("Albums")
            Accessible.role: Accessible.Heading
        },
        Column {
            width: parent.width
            spacing: Tokens.spaceHalf
            Accessible.role: Accessible.Grouping
            Accessible.name: I18n.tr("Albums")
            Repeater {
                model: Photos.albums
                DropArea {
                    id: drop
                    required property var modelData
                    required property int index
                    width: parent.width
                    height: albumRow.height
                    keys: ["application/x-reef-photos"]
                    onDropped: event => {
                        const t = event.source;
                        const paths = t?.file ? (t.picked ? Photos.selected : [t.file.path]) : [];
                        if (paths.length > 0) {
                            Photos.move(paths, drop.modelData.path);
                            event.accept(Qt.MoveAction);
                        }
                    }
                    AppNavRow {
                        id: albumRow
                        width: parent.width
                        icon: "photo_album"
                        image: {
                            Photos.coversReady;
                            const c = drop.modelData;
                            const f = Photos.files.find(x => x.path === c.coverPath);
                            if (f && !f.hasThumb && !Photos.coversReady.includes(f.path))
                                Qt.callLater(() => Photos.requestThumb(f.path));
                            return f && (f.hasThumb || Photos.coversReady.includes(f.path)) ? c.cover : "";
                        }
                        text: drop.modelData.name
                        depth: drop.modelData.depth
                        first: drop.index === 0
                        last: drop.index === Photos.albums.length - 1
                        current: Photos.query === "" && Photos.view === "album" && Photos.album === drop.modelData.path
                        Rectangle {
                            // The drop target lights up.
                            parent: albumRow
                            anchors.fill: parent
                            radius: Tokens.pill(albumRow.height)
                            color: "transparent"
                            border.width: drop.containsDrag ? 2 : 0
                            border.color: Colors.primary
                            z: 5
                        }
                        onClicked: {
                            root.showAlbum(drop.modelData.path);
                            if (drop.modelData.hasChildren)
                                Photos.toggleExpanded(drop.modelData.path);
                        }
                        onDoubleClicked: root.renameAlbum(drop.modelData.path)
                        StyledText {
                            visible: albumRow.showLabel && !drop.modelData.hasChildren
                            style: "labelMd"
                            color: Colors.on.surfaceVariant
                            text: drop.modelData.count
                        }
                        Icon {
                            visible: albumRow.showLabel && drop.modelData.hasChildren
                            anchors.verticalCenter: parent.verticalCenter
                            name: drop.modelData.open ? "expand_more" : "chevron_right"
                            size: Tokens.iconMd
                            Accessible.role: Accessible.StaticText
                            Accessible.name: drop.modelData.open ? I18n.tr("Open") : I18n.tr("Has albums inside")
                        }
                    }
                }
            }
        }
    ]
    function renameAlbum(path) {
        nameDialog.ask(I18n.tr("Rename album"), I18n.tr("Rename"), path.split("/").pop(), name => Photos.renameAlbum(path, name));
    }

    // ── header ──
    Item {
        id: header
        width: parent.width
        height: titleRow.y + titleRow.height + Tokens.space3
        readonly property real line: Tokens.space3 + Tokens.settingsClose / 2

        // While selecting: the action bar, on the close button's line.
        Rectangle {
            id: actionBar
            visible: Photos.selecting
            x: Tokens.appPagePadding
            y: header.line - height / 2
            width: Math.min(actionRow.implicitWidth + Tokens.space5 + Tokens.space1 + Tokens.spaceHalf, parent.width - x - Tokens.settingsClose - Tokens.space3 * 2)
            height: Tokens.photosFilm
            radius: Tokens.pill(height)
            color: Colors.secondaryContainer
            clip: true
            Accessible.role: Accessible.ToolBar
            Accessible.name: I18n.tr("Selection")
            Row {
                id: actionRow
                x: Tokens.space5
                anchors.verticalCenter: parent.verticalCenter
                spacing: Tokens.space2
                StyledText {
                    anchors.verticalCenter: parent.verticalCenter
                    width: Math.max(implicitWidth, Tokens.calendarFieldLabel * 1.2)
                    style: "titleMd"
                    color: Colors.on.secondaryContainer
                    text: I18n.tr("%1 selected", Photos.selected.length)
                }
                ToneButton {
                    icon: "content_copy"
                    text: I18n.tr("Copy")
                    height: Tokens.settingsButtonHeight
                    neutralColor: Colors.surfaceContainerLow
                    enabled: Photos.selected.length > 0
                    onClicked: Photos.copy(Photos.selected)
                }
                ToneButton {
                    icon: "shelves"
                    text: I18n.tr("Add to Shelf")
                    height: Tokens.settingsButtonHeight
                    neutralColor: Colors.surfaceContainerLow
                    enabled: Photos.selected.length > 0
                    onClicked: Photos.toShelf(Photos.selected)
                }
                ToneButton {
                    id: moveButton
                    icon: "drive_file_move"
                    text: I18n.tr("Move to album…")
                    height: Tokens.settingsButtonHeight
                    neutralColor: Colors.surfaceContainerLow
                    enabled: Photos.selected.length > 0
                    onClicked: moveMenu.open = !moveMenu.open
                }
                ToneButton {
                    icon: "delete"
                    text: I18n.tr("Trash")
                    tone: "error"
                    height: Tokens.settingsButtonHeight
                    enabled: Photos.selected.length > 0
                    onClicked: Photos.trash(Photos.selected)
                }
                ToneButton {
                    icon: "close"
                    label: I18n.tr("Stop selecting")
                    height: Tokens.settingsButtonHeight
                    neutralColor: Colors.surfaceContainerLow
                    onClicked: Photos.clearSelection()
                }
            }
        }

        Row {
            id: titleRow
            x: Tokens.appPagePadding
            y: Photos.selecting ? actionBar.y + actionBar.height + Tokens.space3 : header.line - titleText.height / 2
            width: (Photos.selecting ? parent.width - Tokens.appPagePadding : tools.x) - x - Tokens.space3
            spacing: Tokens.space3
            StyledText {
                id: titleText
                width: Math.min(implicitWidth, parent.width * 0.6)
                elide: Text.ElideRight
                style: "settingsTitle"
                text: Photos.query.trim() !== "" ? I18n.tr("Search") : Photos.title
                Accessible.role: Accessible.Heading
            }
            StyledText {
                anchors.baseline: titleText.baseline
                width: parent.width - titleText.width - parent.spacing
                elide: Text.ElideMiddle
                style: "bodyLg"
                color: Colors.on.surfaceVariant
                text: {
                    const n = Photos.shown.length;
                    const what = I18n.trn("%2 picture", "%2 pictures", n, n.toLocaleString(I18n.locale, "f", 0));
                    return Photos.loading && !Photos.loaded ? I18n.tr("Looking for pictures…")
                        : Photos.view === "album" && Photos.query === "" ? what + " · " + Photos.album.replace(Photos.home, "~") : what;
                }
            }
        }

        Row {
            id: tools
            visible: !Photos.selecting
            anchors.right: parent.right
            anchors.rightMargin: Tokens.settingsClose + Tokens.space3 * 2
            y: header.line - height / 2
            spacing: Tokens.space2
            ToneButton {
                icon: "zoom_out"
                label: I18n.tr("Smaller pictures")
                enabled: Config.options.photos.row * Tokens.zoom > Tokens.photosRowMin + 1
                onClicked: root.zoomGrid(-1)
            }
            ToneButton {
                icon: "zoom_in"
                label: I18n.tr("Larger pictures")
                enabled: Config.options.photos.row * Tokens.zoom < Tokens.photosRowMax - 1
                onClicked: root.zoomGrid(1)
            }
            ToneButton {
                visible: Photos.view === "album"
                icon: "edit"
                label: I18n.tr("Rename album")
                onClicked: root.renameAlbum(Photos.album)
            }
            ToneButton {
                icon: "check_circle"
                text: I18n.tr("Select")
                onClicked: Photos.selecting = true
            }
            ToneButton {
                icon: "slideshow"
                label: I18n.tr("Slideshow")
                enabled: Photos.shown.some(f => f.kind === "image")
                onClicked: {
                    const first = Photos.shown.find(f => f.kind === "image");
                    root.openFile(first, null);
                    viewer.startSlideshow();
                }
            }
        }
    }

    // ── the grid ──
    PhotoGrid {
        id: grid
        anchors.top: header.bottom
        anchors.bottom: parent.bottom
        width: parent.width
        files: Photos.shown
        rowHeight: Math.max(Tokens.photosRowMin, Math.min(Tokens.photosRowMax, Config.options.photos.row * Tokens.zoom))
        onOpened: (f, from) => root.openFile(f, from)
    }
    EmptyState {
        visible: !Photos.loaded && Photos.loading
        anchors.centerIn: parent
        icon: "photo_library"
        tint: "primary"
        text: I18n.tr("Looking for pictures")
    }

    // ── Move to album… ──
    MouseArea {
        anchors.fill: parent
        visible: moveMenu.open
        z: 25
        onClicked: moveMenu.open = false
    }
    Rectangle {
        id: moveMenu
        property bool open: false
        visible: open
        z: 26
        x: Math.min(moveButton.mapToItem(root.contentItem, 0, 0).x, parent.width - width - Tokens.space3)
        y: actionBar.y + actionBar.height + Tokens.space1
        width: Tokens.photosInfoWidth
        height: Math.min(moveList.contentHeight + Tokens.space2 * 2, parent.height - y - Tokens.space4)
        radius: Tokens.radiusLg
        color: Colors.surfaceContainerHighest
        Accessible.role: Accessible.PopupMenu
        Accessible.name: I18n.tr("Move to album")
        onOpenChanged: if (open) Qt.callLater(() => moveList.itemAtIndex(0)?.forceActiveFocus())
        ListView {
            id: moveList
            anchors.fill: parent
            anchors.margins: Tokens.space2
            clip: true
            spacing: Tokens.spaceHalf
            boundsBehavior: Flickable.StopAtBounds
            model: Photos.allAlbums.filter(a => !(Photos.view === "album" && a.path === Photos.album))
            delegate: ListRow {
                required property var modelData
                width: moveList.width
                icon: "photo_album"
                title: modelData.name.split("/").pop()
                subtitle: modelData.name
                Keys.onEscapePressed: moveMenu.open = false
                onClicked: {
                    moveMenu.open = false;
                    Photos.move(Photos.selected, modelData.path);
                }
            }
        }
    }

    NameDialog {
        id: nameDialog
    }

    // Over the whole window (the sidebar too).
    Viewer {
        id: viewer
        parent: root.contentItem.parent
    }
}
