import QtQuick
import QtMultimedia
import Quickshell
import Quickshell.Widgets
import qs.theme
import qs.services
import qs.components

// The Photos viewer (apps/Photos): over the whole window on surface-container-lowest, the
// picture grows from its thumbnail into place (spatial-default) and fits the window. The
// wheel or a pinch zooms (to 800%; dragging pans), Left/Right go through the album, a
// filmstrip sits at the bottom. The toolbar's round buttons are on island-container, so
// they read over any picture, and fade after photos-chrome-hide without the pointer:
// back, the name and date, zoom, Edit, Set as wallpaper, Add to Shelf, Copy, Info,
// Slideshow, Trash. A video plays in place (QtMultimedia) with its own bar: play/pause,
// wavy progress to seek, its times, mute and Open in the video player; Space plays or pauses.
// GIFs and WebPs animate. Every format Qt reads shows (RAW, HEIF, AVIF, JXL, PSD… through
// kimageformats).
// Slideshow fills the screen and crossfades every few seconds (Space pauses).
Item {
    id: root

    anchors.fill: parent
    visible: open || shown.value > 0.01
    z: 50

    property bool open: false
    property var list: []
    property int index: 0
    readonly property var file: list[index] ?? null
    property rect origin: Qt.rect(width / 2, height / 2, 0, 0)
    property bool info: false
    property bool sliding: false
    property bool paused: false
    property bool wasFullscreen: false
    readonly property bool editing: editorLoader.active
    readonly property bool isVideo: file?.kind === "video"
    // The player exists only while a video is shown: making one loads QtMultimedia's backend
    // and the video drivers, which stay in memory for good once loaded.
    readonly property var video: videoLoader.item
    readonly property bool videoPlaying: video !== null && video.playbackState === MediaPlayer.PlayingState
    property bool videoMuted: false
    property bool videoFailed: false
    onFileChanged: videoFailed = false
    // GIFs and WebPs may move: drawn by AnimatedImage (a still one just stays still).
    readonly property bool animated: file?.kind === "image" && /\.(gif|webp)$/i.test(file?.path ?? "")

    function show(files, path, from) {
        list = files;
        index = Math.max(0, files.findIndex(f => f.path === path));
        if (from) {
            const p = from.mapToItem(root, 0, 0);
            origin = Qt.rect(p.x, p.y, from.width, from.height);
        } else
            origin = Qt.rect(width / 2, height / 2, 0, 0);
        info = false;
        resetZoom();
        open = true;
        shown.restartFrom(0);
        grow.restartFrom(0);
        poke();
        forceActiveFocus();
    }
    function close() {
        if (sliding)
            stopSlideshow();
        open = false;
        info = false;
    }
    // Escape: the editor, Info, the slideshow, then the viewer.
    function back() {
        if (editing)
            editorLoader.item.cancel();
        else if (info)
            info = false;
        else if (sliding)
            stopSlideshow();
        else
            close();
    }
    function go(d) {
        if (list.length === 0)
            return;
        index = (index + d + list.length) % list.length;
        resetZoom();
        film.positionViewAtIndex(index, ListView.Contain);
    }
    function trashCurrent() {
        const f = file;
        if (!f)
            return;
        Photos.trash([f.path]);
        const l = list.slice();
        l.splice(index, 1);
        list = l;
        if (list.length === 0)
            close();
        else
            index = Math.min(index, list.length - 1);
        resetZoom();
    }

    // ── zoom ──
    property real zoom: 1                       // 1 = fitted
    property real panX: 0
    property real panY: 0
    readonly property real fitScale: {
        const w = file?.w || pic.implicitWidth || 1, h = file?.h || pic.implicitHeight || 1;
        return Math.min(stage.width / w, stage.height / h, 1);
    }
    readonly property real actual: fitScale * zoom          // 1 = 100%
    function resetZoom() {
        zoom = 1;
        panX = 0;
        panY = 0;
    }
    function zoomTo(z, at) {
        const nz = Math.max(1, Math.min(8 / Math.max(fitScale, 0.0001), z));
        const p = at ?? Qt.point(stage.width / 2, stage.height / 2);
        // Keep the point under the pointer where it is.
        const cx = p.x - stage.width / 2 - panX, cy = p.y - stage.height / 2 - panY;
        panX -= cx * (nz / zoom - 1);
        panY -= cy * (nz / zoom - 1);
        zoom = nz;
        clampPan();
    }
    function clampPan() {
        const w = (file?.w || pic.implicitWidth) * actual, h = (file?.h || pic.implicitHeight) * actual;
        const mx = Math.max(0, (w - stage.width) / 2), my = Math.max(0, (h - stage.height) / 2);
        panX = Math.max(-mx, Math.min(mx, panX));
        panY = Math.max(-my, Math.min(my, panY));
    }

    // ── chrome ──
    property bool chrome: true
    function poke() {
        chrome = true;
        hideChrome.restart();
    }
    Timer {
        id: hideChrome
        interval: Tokens.photosChromeHide
        onTriggered: if (!root.info && !toolbarHover.hovered && !filmHover.hovered && !videoHover.hovered) root.chrome = false
    }
    Spring {
        id: chromeFade
        spec: Motion.effectsDefault
        target: root.chrome && !root.sliding && !root.editing ? 1 : 0
    }

    // ── motion ──
    Spring {
        id: grow
        spec: Motion.spatialDefault
        target: root.open ? 1 : 0
    }
    Spring {
        id: shown
        spec: Motion.effectsDefault
        target: root.open ? 1 : 0
    }

    focus: open
    Keys.onLeftPressed: if (!editing) go(-1)
    Keys.onRightPressed: if (!editing) go(1)
    Keys.onSpacePressed: {
        if (isVideo && !sliding)
            videoPlaying ? video.pause() : video?.play();
        else if (sliding)
            paused = !paused;
        else
            startSlideshow();
    }
    Keys.onDeletePressed: if (!editing && !sliding) trashCurrent()
    Keys.onPressed: event => {
        if (editing)
            return;
        if (event.key === Qt.Key_Plus || event.key === Qt.Key_Equal)
            zoomTo(zoom * 1.25);
        else if (event.key === Qt.Key_Minus)
            zoomTo(zoom / 1.25);
        else if (event.key === Qt.Key_0)
            resetZoom();
        else if (event.key === Qt.Key_I)
            info = !info;
        else if (event.key === Qt.Key_E && file?.kind === "image")
            editorLoader.active = true;
        else
            return;
        event.accepted = true;
    }

    Rectangle {
        anchors.fill: parent
        color: Colors.surfaceContainerLowest
        opacity: shown.value
    }

    // ── the picture ──
    Item {
        id: stage
        anchors.fill: parent
        opacity: shown.value
        clip: true

        // The fitted rectangle, grown from the thumbnail.
        Item {
            id: fitted
            readonly property real fw: (root.file?.w || pic.implicitWidth) * root.fitScale
            readonly property real fh: (root.file?.h || pic.implicitHeight) * root.fitScale
            readonly property real k: grow.value
            x: root.origin.x + ((stage.width - fw) / 2 - root.origin.x) * k
            y: root.origin.y + ((stage.height - fh) / 2 - root.origin.y) * k
            width: root.origin.width + (fw - root.origin.width) * k
            height: root.origin.height + (fh - root.origin.height) * k

            // While growing, the thumbnail; then the picture itself.
            Image {
                anchors.fill: parent
                visible: root.animated ? anim.status !== Image.Ready : root.isVideo ? (root.video?.position ?? 0) <= 0 : pic.status !== Image.Ready
                source: root.file?.hasThumb ? "file://" + root.file.thumb : ""
                fillMode: Image.PreserveAspectFit
                asynchronous: true
            }
            Image {
                id: pic
                anchors.centerIn: parent
                width: parent.width
                height: parent.height
                source: root.file && root.file.kind === "image" && !root.animated && root.open ? "file://" + root.file.path + "?" + root.version : ""
                cache: false
                sourceSize: root.zoom > 1.01 ? undefined : Qt.size(Math.ceil(fitted.fw * 2), Math.ceil(fitted.fh * 2))
                fillMode: Image.PreserveAspectFit
                autoTransform: true
                asynchronous: true
                smooth: true
                mipmap: true
                transform: [
                    Scale {
                        origin.x: pic.width / 2
                        origin.y: pic.height / 2
                        xScale: root.zoom
                        yScale: root.zoom
                    },
                    Translate {
                        x: root.panX
                        y: root.panY
                    }
                ]
            }
            // A GIF or WebP, moving (zoomed and panned like a picture).
            AnimatedImage {
                id: anim
                anchors.centerIn: parent
                width: parent.width
                height: parent.height
                visible: root.animated
                source: root.animated && root.open ? "file://" + root.file.path + "?" + root.version : ""
                cache: false
                playing: root.open && !root.editing
                fillMode: Image.PreserveAspectFit
                asynchronous: true
                smooth: true
                transform: [
                    Scale {
                        origin.x: anim.width / 2
                        origin.y: anim.height / 2
                        xScale: root.zoom
                        yScale: root.zoom
                    },
                    Translate {
                        x: root.panX
                        y: root.panY
                    }
                ]
            }
            // A video, playing in place; its still (the thumbnail above) shows until it starts.
            Loader {
                id: videoLoader
                anchors.fill: parent
                active: root.isVideo
                sourceComponent: Video {
                    visible: root.isVideo
                    source: root.isVideo && root.open && !root.sliding ? "file://" + root.file.path : ""
                    fillMode: VideoOutput.PreserveAspectFit
                    muted: root.videoMuted
                    onSourceChanged: if (source != "") play()
                    onErrorOccurred: (error, message) => {
                        console.warn("Photos: can't play", root.file?.path, message);
                        root.videoFailed = true;
                    }
                }
            }
        }

        WheelHandler {
            enabled: !root.editing && !root.sliding
            acceptedDevices: PointerDevice.Mouse | PointerDevice.TouchPad
            onWheel: event => {
                root.zoomTo(root.zoom * Math.pow(1.0015, event.angleDelta.y), point.position);
                root.poke();
            }
        }
        PinchHandler {
            id: pinch
            enabled: !root.editing && !root.sliding
            target: null
            property real startZoom: 1
            onActiveChanged: if (active) startZoom = root.zoom
            onActiveScaleChanged: root.zoomTo(startZoom * activeScale, centroid.position)
        }
        DragHandler {
            enabled: root.zoom > 1.01 && !root.editing
            target: null
            property real sx: 0
            property real sy: 0
            onActiveChanged: if (active) {
                sx = root.panX;
                sy = root.panY;
            }
            onTranslationChanged: {
                root.panX = sx + translation.x;
                root.panY = sy + translation.y;
                root.clampPan();
            }
        }
        TapHandler {
            enabled: !root.editing
            onDoubleTapped: point => root.zoom > 1.01 ? root.resetZoom() : root.zoomTo(Math.max(2, 1 / Math.max(root.fitScale, 0.01)), point.position)
            onTapped: root.poke()
        }
        HoverHandler {
            onPointChanged: root.poke()
        }
    }

    // ── slideshow ──
    function startSlideshow() {
        if (list.length === 0)
            return;
        info = false;
        resetZoom();
        sliding = true;
        paused = false;
        wasFullscreen = ActiveWindow.fullscreen;
        if (!wasFullscreen)
            ActiveWindow.toggleFullscreen();
        slideA.source = "file://" + (file?.kind === "image" ? file.path : file?.thumb ?? "");
        slideA.opacity = 1;
        slideB.opacity = 0;
    }
    function stopSlideshow() {
        sliding = false;
        if (!wasFullscreen && ActiveWindow.fullscreen)
            ActiveWindow.toggleFullscreen();
    }
    Rectangle {
        anchors.fill: parent
        visible: root.sliding
        color: Colors.surfaceContainerLowest
        z: 5
        Image {
            id: slideA
            anchors.fill: parent
            fillMode: Image.PreserveAspectFit
            autoTransform: true
            asynchronous: true
            sourceSize: Qt.size(width, height)
            Behavior on opacity {
                MotionAnimation {
                    spec: Motion.effectsSlow
                }
            }
        }
        Image {
            id: slideB
            anchors.fill: parent
            fillMode: Image.PreserveAspectFit
            autoTransform: true
            asynchronous: true
            sourceSize: Qt.size(width, height)
            opacity: 0
            Behavior on opacity {
                MotionAnimation {
                    spec: Motion.effectsSlow
                }
            }
        }
        Timer {
            interval: Math.max(2, Config.options.photos.slideSeconds) * 1000
            running: root.sliding && !root.paused
            repeat: true
            onTriggered: {
                root.go(1);
                const src = "file://" + (root.file?.kind === "image" ? root.file.path : root.file?.thumb ?? "");
                const front = slideA.opacity > 0.5 ? slideB : slideA, back = front === slideA ? slideB : slideA;
                front.source = src;
                front.opacity = 1;
                back.opacity = 0;
            }
        }
        MouseArea {
            anchors.fill: parent
            onClicked: root.paused = !root.paused
            onDoubleClicked: root.stopSlideshow()
        }
        Rectangle {
            visible: root.paused
            anchors.centerIn: parent
            width: Tokens.photosViewerButton * 1.5
            height: width
            radius: Tokens.pill(width)
            color: Colors.islandContainer
            Icon {
                anchors.centerIn: parent
                name: "pause"
                filled: true
                size: Tokens.iconMd * 1.6
                color: Colors.on.island
            }
        }
    }

    // ── toolbar ──
    component RoundButton: Rectangle {
        id: rb
        property string icon: ""
        property string label: ""
        property bool danger: false
        signal clicked
        width: Tokens.photosViewerButton
        height: width
        radius: Tokens.pill(width)
        color: Colors.islandContainer
        border.width: activeFocus ? 2 : 0
        border.color: Colors.islandAccent
        activeFocusOnTab: true
        Accessible.role: Accessible.Button
        Accessible.name: label
        Keys.onReturnPressed: clicked()
        Keys.onSpacePressed: clicked()
        Icon {
            anchors.centerIn: parent
            name: rb.icon
            size: Tokens.iconMd
            color: rb.danger ? Colors.error : Colors.on.island
        }
        Rectangle {
            anchors.fill: parent
            radius: parent.radius
            color: Colors.on.island
            opacity: rbMouse.pressed ? Tokens.statePressedOpacity : rbMouse.containsMouse ? Tokens.stateHoverOpacity : 0
        }
        MouseArea {
            id: rbMouse
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: rb.clicked()
        }
    }

    Row {
        id: toolbar
        x: Tokens.space4
        y: Tokens.space4
        width: parent.width - Tokens.space4 * 2
        spacing: Tokens.space2
        opacity: chromeFade.value * shown.value
        visible: opacity > 0.01
        z: 10
        HoverHandler {
            id: toolbarHover
        }

        RoundButton {
            icon: "arrow_back"
            label: I18n.tr("Back")
            onClicked: root.close()
        }
        Rectangle {
            id: namePill
            height: Tokens.photosViewerButton
            width: Math.min(nameRow.implicitWidth + Tokens.space5 * 2, toolbar.width - Tokens.photosViewerButton - tools.width - Tokens.space2 * 3)
            radius: Tokens.pill(height)
            color: Colors.islandContainer
            Row {
                id: nameRow
                x: Tokens.space5
                width: parent.width - Tokens.space5 * 2
                anchors.verticalCenter: parent.verticalCenter
                spacing: Tokens.space2
                clip: true
                StyledText {
                    anchors.baseline: dateText.baseline
                    style: "titleMdEmphasized"
                    color: Colors.on.island
                    text: root.file?.name ?? ""
                }
                StyledText {
                    id: dateText
                    anchors.verticalCenter: parent.verticalCenter
                    style: "bodyMd"
                    color: Colors.on.islandVariant
                    text: root.file ? I18n.date(new Date(root.file.date), "ddd d MMM · hh:mm") : ""
                }
            }
        }
        Item {
            width: toolbar.width - Tokens.photosViewerButton - namePill.width - tools.width - Tokens.space2 * 3
            height: 1
        }
        Row {
            id: tools
            spacing: Tokens.space2
            RoundButton {
                visible: root.file?.kind === "image"
                icon: "zoom_out"
                label: I18n.tr("Zoom out")
                onClicked: root.zoomTo(root.zoom / 1.5)
            }
            Rectangle {
                visible: root.file?.kind === "image"
                height: Tokens.photosViewerButton
                width: zoomText.implicitWidth + Tokens.space3 * 2
                radius: Tokens.pill(height)
                color: Colors.islandContainer
                StyledText {
                    id: zoomText
                    anchors.centerIn: parent
                    style: "monoMd"
                    color: Colors.on.island
                    text: Math.round(root.actual * 100) + "%"
                }
                MouseArea {
                    anchors.fill: parent
                    cursorShape: Qt.PointingHandCursor
                    Accessible.role: Accessible.Button
                    Accessible.name: I18n.tr("Fit to the window")
                    onClicked: root.resetZoom()
                }
            }
            RoundButton {
                visible: root.file?.kind === "image"
                icon: "zoom_in"
                label: I18n.tr("Zoom in")
                onClicked: root.zoomTo(root.zoom * 1.5)
            }
            Item {
                width: Tokens.space2
                height: 1
            }
            RoundButton {
                visible: root.file?.kind === "image"
                icon: "crop_rotate"
                label: I18n.tr("Edit")
                onClicked: editorLoader.active = true
            }
            RoundButton {
                visible: root.file?.kind === "image"
                icon: "wallpaper"
                label: I18n.tr("Set as wallpaper")
                onClicked: Photos.setWallpaper(root.file.path)
            }
            RoundButton {
                icon: "shelves"
                label: I18n.tr("Add to Shelf")
                onClicked: Photos.toShelf([root.file.path])
            }
            RoundButton {
                icon: "content_copy"
                label: I18n.tr("Copy")
                onClicked: Photos.copy([root.file.path])
            }
            RoundButton {
                icon: "info"
                label: I18n.tr("Info")
                onClicked: root.info = !root.info
            }
            RoundButton {
                icon: "slideshow"
                label: I18n.tr("Slideshow")
                onClicked: root.startSlideshow()
            }
            RoundButton {
                icon: "delete"
                label: I18n.tr("Move to the trash")
                danger: true
                onClicked: root.trashCurrent()
            }
        }
    }

    // Previous and next
    RoundButton {
        visible: opacity > 0.01 && root.list.length > 1
        opacity: chromeFade.value * shown.value
        x: Tokens.space4
        anchors.verticalCenter: parent.verticalCenter
        icon: "chevron_left"
        label: I18n.tr("Previous")
        onClicked: root.go(-1)
    }
    RoundButton {
        visible: opacity > 0.01 && root.list.length > 1
        opacity: chromeFade.value * shown.value
        anchors.right: parent.right
        anchors.rightMargin: Tokens.space4
        anchors.verticalCenter: parent.verticalCenter
        icon: "chevron_right"
        label: I18n.tr("Next")
        onClicked: root.go(1)
    }


    // ── a video's bar (over the filmstrip): play/pause, the time, wavy progress, the length,
    // mute and Open in the video player; on island-container like the toolbar.
    Rectangle {
        id: videoBar
        visible: root.isVideo && opacity > 0.01
        opacity: (root.videoFailed ? 1 : chromeFade.value) * shown.value
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.bottom: parent.bottom
        anchors.bottomMargin: Tokens.space4 + (filmCard.visible ? filmCard.height + Tokens.space2 : 0)
        width: Math.min(parent.width - Tokens.space12 * 2, Tokens.photosVideoBar)
        height: Tokens.photosViewerButton + Tokens.space1 * 2
        radius: Tokens.pill(height)
        color: Colors.islandContainer
        HoverHandler {
            id: videoHover
            onHoveredChanged: if (hovered) root.poke()
        }
        Row {
            id: videoLead
            x: Tokens.space1
            anchors.verticalCenter: parent.verticalCenter
            spacing: Tokens.space2
            RoundButton {
                visible: !root.videoFailed
                icon: root.videoPlaying ? "pause" : "play_arrow"
                label: root.videoPlaying ? I18n.tr("Pause") : I18n.tr("Play")
                onClicked: root.videoPlaying ? root.video.pause() : root.video?.play()
            }
            StyledText {
                anchors.verticalCenter: parent.verticalCenter
                visible: !root.videoFailed
                style: "labelMd"
                color: Colors.on.island
                text: Photos.length(Math.floor((root.video?.position ?? 0) / 1000))
            }
        }
        WavyProgress {
            visible: !root.videoFailed
            anchors.verticalCenter: parent.verticalCenter
            x: videoLead.x + videoLead.width + Tokens.space3
            width: videoTail.x - x - Tokens.space3
            progress: (root.video?.duration ?? 0) > 0 ? root.video.position / root.video.duration : 0
            playing: root.videoPlaying
            interactive: root.video?.seekable ?? false
            onSeek: f => root.video.position = f * root.video.duration
            Accessible.role: Accessible.Slider
            Accessible.name: I18n.tr("Position")
        }
        StyledText {
            visible: root.videoFailed
            anchors.verticalCenter: parent.verticalCenter
            x: Tokens.space5
            style: "labelLg"
            color: Colors.on.island
            text: I18n.tr("Can't play this video here")
        }
        Row {
            id: videoTail
            anchors.right: parent.right
            anchors.rightMargin: Tokens.space1
            anchors.verticalCenter: parent.verticalCenter
            spacing: Tokens.space2
            StyledText {
                anchors.verticalCenter: parent.verticalCenter
                visible: !root.videoFailed
                style: "labelMd"
                color: Colors.on.islandVariant
                text: Photos.length(Math.round((root.video?.duration ?? 0) / 1000))
            }
            RoundButton {
                visible: !root.videoFailed && (root.video?.hasAudio ?? false)
                icon: root.videoMuted ? "volume_off" : "volume_up"
                label: root.videoMuted ? I18n.tr("Unmute") : I18n.tr("Mute")
                onClicked: root.videoMuted = !root.videoMuted
            }
            RoundButton {
                icon: "open_in_new"
                label: I18n.tr("Open in the video player")
                onClicked: {
                    root.video?.pause();
                    Photos.openExternal(root.file.path);
                }
            }
        }
    }
    // ── filmstrip ──
    Rectangle {
        id: filmCard
        visible: opacity > 0.01 && root.list.length > 1
        opacity: chromeFade.value * shown.value
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.bottom: parent.bottom
        anchors.bottomMargin: Tokens.space4
        width: Math.min(root.list.length * (Tokens.photosFilm + Tokens.space1 + Tokens.spaceHalf) + Tokens.space1 * 2, parent.width - Tokens.space12 * 2)
        height: Tokens.photosFilm + Tokens.space1 * 3
        radius: Tokens.radiusLg
        color: Colors.islandContainer
        HoverHandler {
            id: filmHover
        }
        ListView {
            id: film
            anchors.fill: parent
            anchors.margins: Tokens.space1 + Tokens.spaceHalf
            orientation: ListView.Horizontal
            spacing: Tokens.space1 + Tokens.spaceHalf
            clip: true
            model: root.list
            currentIndex: root.index
            highlightRangeMode: ListView.ApplyRange
            preferredHighlightBegin: width / 2 - Tokens.photosFilm / 2
            preferredHighlightEnd: width / 2 + Tokens.photosFilm / 2
            boundsBehavior: Flickable.StopAtBounds
            Accessible.role: Accessible.List
            Accessible.name: I18n.tr("Filmstrip")
            delegate: ClippingRectangle {
                id: frame
                required property var modelData
                required property int index
                readonly property bool current: index === root.index
                width: Tokens.photosFilm
                height: Tokens.photosFilm
                radius: Tokens.radiusSm + Tokens.spaceHalf
                color: Colors.surfaceContainerHigh
                border.width: current ? 2 : 0
                border.color: Colors.islandAccent
                Component.onCompleted: if (!modelData.hasThumb) Photos.requestThumb(modelData.path)
                property int version: 0
                Connections {
                    target: Photos
                    function onThumbReady(path) {
                        if (path === frame.modelData.path)
                            frame.version++;
                    }
                }
                Image {
                    anchors.fill: parent
                    source: frame.modelData.hasThumb || frame.version > 0 ? "file://" + frame.modelData.thumb + "?" + frame.version : ""
                    sourceSize: Qt.size(Tokens.photosFilm * 2, Tokens.photosFilm * 2)
                    fillMode: Image.PreserveAspectCrop
                    asynchronous: true
                    cache: false
                }
                MouseArea {
                    anchors.fill: parent
                    cursorShape: Qt.PointingHandCursor
                    Accessible.role: Accessible.Button
                    Accessible.name: frame.modelData.name
                    onClicked: {
                        root.index = frame.index;
                        root.resetZoom();
                    }
                }
            }
        }
    }

    // ── info ──
    Rectangle {
        visible: root.info && !root.sliding && !root.editing
        anchors.right: parent.right
        anchors.rightMargin: Tokens.space4
        y: Tokens.space4 * 2 + Tokens.photosViewerButton
        width: Tokens.photosInfoWidth
        height: infoColumn.implicitHeight + Tokens.space4 * 2
        radius: Tokens.radiusXl
        color: Colors.islandContainer
        z: 10
        Accessible.role: Accessible.Pane
        Accessible.name: I18n.tr("Info")
        Column {
            id: infoColumn
            x: Tokens.space4
            y: Tokens.space4
            width: parent.width - Tokens.space4 * 2
            spacing: Tokens.space3
            Repeater {
                model: root.file ? [
                    ["calendar_today", I18n.date(new Date(root.file.date), "dddd d MMMM yyyy, hh:mm")],
                    ["photo_size_select_large", root.file.w > 0 ? `${root.file.w} × ${root.file.h}` + (root.file.kind === "video" ? " · " + Photos.length(root.file.duration) : "") : ""],
                    ["description", Photos.sizeText(root.file.size)],
                    ["photo_camera", root.file.camera],
                    ["folder", root.file.dir.replace(Photos.home, "~")]
                ].filter(r => r[1] !== "") : []
                Row {
                    required property var modelData
                    width: infoColumn.width
                    spacing: Tokens.space3
                    Icon {
                        name: parent.modelData[0]
                        size: Tokens.iconMd
                        color: Colors.on.islandVariant
                    }
                    StyledText {
                        width: parent.width - Tokens.iconMd - parent.spacing
                        wrapMode: Text.WrapAnywhere
                        style: "bodyMd"
                        color: Colors.on.island
                        text: parent.modelData[1]
                    }
                }
            }
        }
    }

    // ── the editor ──
    Loader {
        id: editorLoader
        anchors.fill: parent
        active: false
        z: 20
        sourceComponent: Editor {
            file: root.file
            onFinished: saved => {
                editorLoader.active = false;
                root.forceActiveFocus();
                if (saved !== "") {
                    // The library is read again; show what was saved once it's there.
                    root.pendingSaved = saved;
                }
            }
        }
    }
    property string pendingSaved: ""
    property int version: 0             // a picture saved over reloads
    Connections {
        target: Photos
        function onFilesChanged() {
            if (root.pendingSaved === "")
                return;
            const f = Photos.files.find(x => x.path === root.pendingSaved);
            if (!f)
                return;
            const l = root.list.filter(x => x.path !== f.path);
            l.splice(root.index + 1, 0, f);
            root.list = l;
            root.index = l.indexOf(f);
            root.pendingSaved = "";
            root.version++;
            root.resetZoom();
        }
    }
}
