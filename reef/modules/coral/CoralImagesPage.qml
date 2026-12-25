import QtQuick
import Quickshell
import Quickshell.Widgets
import qs.theme
import qs.services
import qs.components

// The Coral app's Images page (apps/CoralImages): ComfyUI on this computer, run by Coral's
// daemon (services/CoralImages). The pictures are a carousel in the middle that goes round: the one
// in the middle large, its neighbours smaller and dimmer; the wheel, a drag or Left and Right turn it,
// and a press on one shows it fullscreen (CoralViewer). The one being made is the first, with its
// live preview and steps. Under it the prompt box, like the session's: on its top edge the workflow;
// in it what to make, Improve with Coral and Generate (Stop while one is made); under it the size, how
// many, the steps and the seed. A picture added to the box (or Change this picture, in one's menu) is
// changed as the prompt says, by a workflow that does that. mode "workflows" shows Workflows & models (CoralWorkflows).
// Without ComfyUI yet: what Set up installs, and its log while it runs.
Item {
    id: root

    property string mode: "images"          // images | workflows
    signal view(var paths, int at)
    signal menu(var model, var item)

    Component.onCompleted: {
        CoralImages.watch(true);
        prompt.forceActiveFocus();
    }
    Component.onDestruction: CoralImages.watch(false)

    // What the next picture uses (the workflow's own values until changed here).
    property string workflowId: ""
    readonly property var wf: CoralImages.workflows.find(w => w.id === workflowId) ?? CoralImages.current
    property string size: "square"
    property int steps: 0                   // 0: the workflow's
    property bool randomSeed: true
    property int seed: 0
    property int count: 1
    property bool improving: false
    property string picture: ""             // the one to change
    readonly property bool editing: wf?.edit ?? false
    function has(setting) { return (wf?.params ?? []).includes(setting); }
    function change(path) {
        picture = path;
        if (path !== "" && !has("image") && CoralImages.editor)
            use(CoralImages.editor.id);
        else if (path === "" && editing)
            use("");
        prompt.forceActiveFocus();
    }
    function use(id) {
        workflowId = id;
        steps = 0;
        if (!has("image"))
            picture = "";
    }

    readonly property var screenReal: Quickshell.screens[0] ? [Quickshell.screens[0].width, Quickshell.screens[0].height] : [1920, 1080]
    readonly property var screenSize: screenReal.map(v => Math.ceil(v / 16) * 16)       // models want multiples of 16
    readonly property var dims: size === "portrait" ? [832, 1216] : size === "wallpaper" ? screenSize : [1024, 1024]
    readonly property int stepsShown: steps > 0 ? steps : (wf?.values?.steps ?? 0)
    readonly property bool canRun: wf !== null && CoralImages.installed && (wf.models ?? []).every(m => m.have) && (wf.note ?? "") === "" || (wf?.note === "converting")

    function generate() {
        if (prompt.text.trim() === "" || CoralImages.making || !canRun || (editing && picture === ""))
            return;
        if (!randomSeed && seed === 0)
            seed = Math.floor(Math.random() * 1e9);
        CoralImages.make({ workflow: wf?.id, prompt: prompt.text.trim(), width: dims[0], height: dims[1],
            steps: steps > 0 ? steps : undefined, seed: randomSeed ? undefined : seed, count: count, image: picture });
    }

    Loader {
        anchors.fill: parent
        active: root.mode === "workflows"
        visible: active
        sourceComponent: CoralWorkflows {}
    }

    Item {
        id: page
        anchors.fill: parent
        visible: root.mode === "images"

        // ── nothing to show yet ─────────────────────────────────
        Column {
            anchors.centerIn: stage
            width: Math.min(stage.width - Tokens.space6 * 2, Tokens.coralAppBubbleWidth)
            visible: carousel.count === 0
            spacing: Tokens.space3
            Icon {
                anchors.horizontalCenter: parent.horizontalCenter
                name: "brush"
                size: Tokens.iconMd
            }
            StyledText {
                width: parent.width
                horizontalAlignment: Text.AlignHCenter
                wrapMode: Text.Wrap
                style: "bodyMd"
                color: Colors.on.surfaceVariant
                text: !CoralImages.reachable ? I18n.tr("Coral isn't running")
                    : !CoralImages.installed ? I18n.tr("Coral makes images with ComfyUI. Setting it up downloads it with PyTorch for this computer's graphics card, about 7 GB, into Coral's folder.")
                    : I18n.tr("Pictures you make show here, and stay in %1.", CoralImages.folder.replace(Quickshell.env("HOME"), "~"))
            }
            CoralPill {
                anchors.horizontalCenter: parent.horizontalCenter
                visible: CoralImages.reachable && !CoralImages.installed
                size: Tokens.coralControl
                icon: CoralImages.setupState === "running" ? "progress_activity" : "download"
                text: CoralImages.setupState === "running" ? I18n.tr("Setting up…") : CoralImages.setupState === "error" ? I18n.tr("Try again") : I18n.tr("Set up")
                tone: "primary"
                enabledState: CoralImages.setupState !== "running"
                onClicked: CoralImages.setup()
            }
            StyledText {
                width: parent.width
                visible: text !== "" && !CoralImages.installed
                wrapMode: Text.WrapAnywhere
                style: "monoSm"
                color: CoralImages.setupState === "error" ? Colors.error : Colors.on.surfaceVariant
                text: (CoralImages.state.setup?.log ?? []).join("\n")
            }
        }

        // ── the carousel ────────────────────────────────────────
        Item {
            id: stage
            width: parent.width
            anchors.top: parent.top
            anchors.bottom: about.top
            anchors.bottomMargin: Tokens.space2

            PathView {
                id: carousel
                anchors.fill: parent
                clip: true
                focus: false
                activeFocusOnTab: count > 0
                Accessible.role: Accessible.List
                Accessible.name: I18n.tr("Pictures")
                // The one being made first, then the newest.
                readonly property int extra: CoralImages.making ? 1 : 0
                readonly property var pictures: CoralImages.gallery
                model: extra + pictures.length
                readonly property real side: Math.max(1, Math.min(height - Tokens.space4 * 2, width * 0.5))
                // From the middle of one to the middle of the next: half of the large one and half of a
                // smaller one, with the gap between them.
                readonly property real wide: side * 0.86
                readonly property real small: 0.74
                readonly property real stepWidth: wide * (1 + small) / 2 + Tokens.coralCarouselGap
                // Few pictures: only as much of the round as they fill.
                readonly property int slots: Math.max(1, Math.min(count, 2 * Math.ceil((width / 2) / stepWidth) + 1))
                pathItemCount: slots + 1
                cacheItemCount: 2
                preferredHighlightBegin: 0.5
                preferredHighlightEnd: 0.5
                highlightRangeMode: PathView.StrictlyEnforceRange
                snapMode: PathView.SnapToItem
                highlightMoveDuration: Motion.reduceMotion ? 0 : Tokens.coralBeat / Motion.speed
                path: Path {
                    startX: carousel.width / 2 - carousel.stepWidth * (carousel.slots + 1) / 2
                    startY: carousel.height / 2
                    PathAttribute { name: "near"; value: 0 }
                    PathLine {
                        x: carousel.width / 2
                        y: carousel.height / 2
                    }
                    PathAttribute { name: "near"; value: 1 }
                    PathLine {
                        x: carousel.width / 2 + carousel.stepWidth * (carousel.slots + 1) / 2
                        y: carousel.height / 2
                    }
                    PathAttribute { name: "near"; value: 0 }
                }
                Keys.onLeftPressed: decrementCurrentIndex()
                Keys.onRightPressed: incrementCurrentIndex()
                Keys.onReturnPressed: open(currentIndex)
                Keys.onSpacePressed: open(currentIndex)
                function open(i) {
                    if (i >= extra)
                        root.view(pictures.map(p => p.path), i - extra);
                }
                // A new one comes to the middle.
                onModelChanged: if (CoralImages.making) positionViewAtIndex(0, PathView.Center)

                delegate: Item {
                    id: tile
                    required property int index
                    readonly property bool making: index < carousel.extra
                    readonly property string path: making ? "" : carousel.pictures[index - carousel.extra]?.path ?? ""
                    // 1 in the middle, 0 one place away and beyond.
                    readonly property real mid: Math.max(0, 1 - (1 - (PathView.near ?? 0)) * (carousel.slots + 1) / 2)
                    readonly property real ratio: making && !root.editing ? root.dims[0] / root.dims[1] : picture.implicitHeight > 0 ? picture.implicitWidth / picture.implicitHeight : 1
                    width: carousel.wide
                    height: carousel.side
                    z: mid
                    scale: carousel.small + (1 - carousel.small) * mid
                    opacity: 0.45 + 0.55 * mid
                    Accessible.role: Accessible.Button
                    Accessible.name: making ? I18n.tr("The picture being made") : I18n.tr("Show %1 fullscreen", path.split("/").pop())
                    Accessible.onPressAction: carousel.open(index)

                    ClippingRectangle {
                        anchors.centerIn: parent
                        // The picture's own shape, inside its place.
                        width: Math.min(tile.width, tile.height * tile.ratio)
                        height: width / tile.ratio
                        radius: Tokens.radiusLg
                        color: Colors.surfaceContainerLow
                        border.width: carousel.activeFocus && tile.PathView.isCurrentItem ? 2 : 0
                        border.color: Colors.primary
                        Image {
                            id: picture
                            anchors.fill: parent
                            source: tile.making ? (CoralImages.preview !== "" ? "file://" + CoralImages.preview + "?" + CoralImages.previewTick : "") : tile.path !== "" ? "file://" + tile.path : ""
                            sourceSize.height: Math.ceil(carousel.side / 64) * 64 * 1.5
                            fillMode: Image.PreserveAspectCrop
                            asynchronous: !tile.making
                            cache: !tile.making
                        }
                        // How far it is.
                        Rectangle {
                            visible: tile.making
                            anchors.bottom: parent.bottom
                            width: parent.width
                            height: stepText.implicitHeight + Tokens.space3 * 2
                            color: Qt.alpha(Colors.surfaceContainerLowest, Tokens.scrimLightOpacity + 0.3)
                            StyledText {
                                id: stepText
                                x: Tokens.space3
                                anchors.verticalCenter: parent.verticalCenter
                                width: parent.width - Tokens.space3 * 2
                                elide: Text.ElideRight
                                style: "labelMd"
                                color: Colors.on.surface
                                text: CoralImages.total > 0 ? I18n.tr("Step %1 of %2", CoralImages.step, CoralImages.total)
                                    : CoralImages.phase === "converting" ? I18n.tr("Getting the workflow ready…")
                                    : CoralImages.phase === "writing" ? I18n.tr("Coral is writing the caption…")
                                    : CoralImages.phase === "starting" ? I18n.tr("Starting ComfyUI…") : I18n.tr("Loading the models…")
                            }
                            Rectangle {
                                anchors.bottom: parent.bottom
                                width: parent.width * bar.value
                                height: Tokens.space1
                                color: Colors.primary
                                Spring {
                                    id: bar
                                    spec: Motion.spatialDefault
                                    target: CoralImages.total > 0 ? CoralImages.step / CoralImages.total : 0
                                }
                            }
                        }
                        MouseArea {
                            anchors.fill: parent
                            enabled: !tile.making
                            acceptedButtons: Qt.LeftButton | Qt.RightButton
                            cursorShape: Qt.PointingHandCursor
                            onClicked: mouse => {
                                if (mouse.button === Qt.RightButton)
                                    return root.menu([[{ icon: "fullscreen", text: I18n.tr("Show fullscreen"), run: () => carousel.open(tile.index) },
                                        { icon: "edit", text: I18n.tr("Change this picture"), run: () => root.change(tile.path) },
                                        { icon: "wallpaper", text: I18n.tr("Set as wallpaper"), run: () => Photos.setWallpaper(tile.path) },
                                        { icon: "photo_library", text: I18n.tr("Open in Photos"), run: () => Photos.open(tile.path) }],
                                        [{ icon: "delete", text: I18n.tr("Move to trash"), danger: true, run: () => CoralImages.trash(tile.path) }]], tile);
                                carousel.open(tile.index);
                            }
                        }
                    }
                }
            }
            // The wheel turns it, one picture a notch.
            WheelHandler {
                property real sum: 0
                acceptedDevices: PointerDevice.Mouse | PointerDevice.TouchPad
                orientation: Qt.Vertical
                onWheel: event => {
                    const d = Math.abs(event.angleDelta.x) > Math.abs(event.angleDelta.y) ? event.angleDelta.x : event.angleDelta.y;
                    sum += d;
                    while (Math.abs(sum) >= 120) {
                        sum > 0 ? carousel.decrementCurrentIndex() : carousel.incrementCurrentIndex();
                        sum -= Math.sign(sum) * 120;
                    }
                }
            }
            CoralToolButton {
                x: Tokens.space3
                anchors.verticalCenter: parent.verticalCenter
                visible: carousel.count > 1
                size: Tokens.coralControl
                fill: Colors.surfaceContainerHigh
                color: Colors.on.surface
                icon: "chevron_left"
                label: I18n.tr("The picture before")
                onClicked: carousel.decrementCurrentIndex()
            }
            CoralToolButton {
                anchors.right: parent.right
                anchors.rightMargin: Tokens.space3
                anchors.verticalCenter: parent.verticalCenter
                visible: carousel.count > 1
                size: Tokens.coralControl
                fill: Colors.surfaceContainerHigh
                color: Colors.on.surface
                icon: "chevron_right"
                label: I18n.tr("The next picture")
                onClicked: carousel.incrementCurrentIndex()
            }
        }

        // When it was made and which it is, or what went wrong.
        StyledText {
            id: about
            anchors.bottom: composer.top
            anchors.bottomMargin: Tokens.space3
            anchors.horizontalCenter: parent.horizontalCenter
            width: Math.min(implicitWidth, composer.width)
            horizontalAlignment: Text.AlignHCenter
            wrapMode: Text.Wrap
            style: "bodySm"
            color: CoralImages.error !== "" ? Colors.error : Colors.on.surfaceVariant
            readonly property var shown: carousel.pictures[carousel.currentIndex - carousel.extra] ?? null
            text: CoralImages.error !== "" ? CoralImages.error
                : CoralImages.reachable && !CoralImages.installed ? (carousel.count > 0 ? I18n.tr("ComfyUI isn't set up yet") : "")
                : root.wf !== null && !root.canRun && CoralImages.reachable ? ((root.wf.note ?? "") !== "" ? root.wf.note
                    : I18n.tr("%1 needs %2 GB of models: Workflows & models downloads them.", root.wf.name, root.wf.missing_gb ?? 0))
                : root.editing && root.picture === "" ? I18n.tr("Add the picture to change")
                : shown ? I18n.tr("%1 of %2", carousel.currentIndex - carousel.extra + 1, carousel.pictures.length) + " · " + I18n.date(new Date(shown.time), "d MMMM, HH:mm") : ""
        }

        CoralPill {
            anchors.left: about.right
            anchors.leftMargin: Tokens.space3
            anchors.verticalCenter: about.verticalCenter
            visible: carousel.count > 0 && CoralImages.reachable && !CoralImages.installed
            size: Tokens.coralControl
            text: CoralImages.setupState === "running" ? I18n.tr("Setting up…") : I18n.tr("Set up")
            enabledState: CoralImages.setupState !== "running"
            onClicked: CoralImages.setup()
        }

        // ── the prompt box ──────────────────────────────────────
        Item {
            id: composer
            anchors.bottom: parent.bottom
            anchors.bottomMargin: Tokens.space2
            anchors.horizontalCenter: parent.horizontalCenter
            width: Math.min(parent.width - Tokens.space4 * 2, Tokens.coralAppColumn)
            height: tray.height + Tokens.space1 + Tokens.coralControl

            Rectangle {
                id: tray
                width: parent.width
                height: Tokens.coralControl + box.height + Tokens.space1 * 3
                radius: Tokens.radiusCard
                color: Colors.surfaceContainerLow
                CoralQuiet {
                    id: workflowButton
                    x: Tokens.space2
                    y: Tokens.space1
                    icon: "account_tree"
                    text: root.wf?.name ?? I18n.tr("No workflow")
                    label: I18n.tr("Workflow: %1", text)
                    menu: true
                    onClicked: root.menu([CoralImages.workflows.map(w => ({ text: w.name + ((w.models ?? []).every(m => m.have) ? "" : " · " + I18n.tr("needs downloads")), checked: w.id === root.wf?.id ? true : undefined,
                        run: () => root.use(w.id) })), [{ icon: "tune", text: I18n.tr("Workflows & models"), run: () => Coral.appPage = "workflows" }]], workflowButton)
                }
                Rectangle {
                    id: box
                    x: Tokens.space1
                    anchors.bottom: parent.bottom
                    anchors.bottomMargin: Tokens.space1
                    width: parent.width - Tokens.space1 * 2
                    height: scroller.y + scroller.height + Tokens.coralControl + Tokens.space2 * 2
                    radius: Tokens.radiusCard - Tokens.space1
                    color: Colors.surfaceContainer
                    border.width: 1
                    border.color: prompt.activeFocus ? Colors.outline : Colors.outlineVariant
                    MouseArea {
                        anchors.fill: parent
                        cursorShape: Qt.IBeamCursor
                        onClicked: prompt.forceActiveFocus()
                    }
                    // The picture to change.
                    Item {
                        id: chip
                        x: Tokens.space3
                        y: Tokens.space2
                        visible: root.picture !== ""
                        width: Tokens.coralAppThumb
                        height: Tokens.coralAppThumb
                        Accessible.role: Accessible.StaticText
                        Accessible.name: I18n.tr("Changing %1", root.picture.split("/").pop())
                        ShapeImage {
                            anchors.fill: parent
                            shape: "squircle"
                            source: root.picture !== "" ? "file://" + root.picture : ""
                            color: Colors.surfaceContainerHighest
                            icon: "image"
                            iconColor: Colors.on.surfaceVariant
                        }
                        CoralToolButton {
                            anchors.right: parent.right
                            anchors.top: parent.top
                            size: Tokens.coralAppTool - Tokens.space1
                            iconSize: Tokens.iconXs
                            icon: "close"
                            label: I18n.tr("Remove %1", root.picture.split("/").pop())
                            fill: Colors.surfaceContainerHighest
                            color: Colors.on.surface
                            onClicked: root.change("")
                        }
                    }
                    Flickable {
                        id: scroller
                        x: Tokens.space4
                        y: chip.visible ? chip.y + chip.height + Tokens.space2 : Tokens.space2
                        width: parent.width - Tokens.space4 * 2
                        height: Math.min(prompt.implicitHeight, Tokens.coralComposerMax)
                        contentHeight: prompt.implicitHeight
                        clip: true
                        boundsBehavior: Flickable.StopAtBounds
                        TextEdit {
                            TypingSounds {}
                            id: prompt
                            width: scroller.width
                            wrapMode: TextEdit.Wrap
                            font: Type.font("bodyMd")
                            color: Colors.on.surface
                            selectionColor: Colors.primaryContainer
                            selectedTextColor: Colors.on.primaryContainer
                            Accessible.role: Accessible.EditableText
                            Accessible.name: root.editing ? I18n.tr("Say what to change") : I18n.tr("Describe the image")
                            onCursorRectangleChanged: {
                                const r = cursorRectangle;
                                scroller.contentY = Math.max(Math.min(scroller.contentY, r.y), r.y + r.height - scroller.height);
                            }
                            Keys.onPressed: event => {
                                if ((event.key === Qt.Key_Return || event.key === Qt.Key_Enter) && !(event.modifiers & Qt.ShiftModifier)) {
                                    root.generate();
                                    event.accepted = true;
                                }
                            }
                            StyledText {
                                visible: prompt.text === ""
                                style: "bodyMd"
                                color: Colors.on.surfaceVariant
                                text: root.editing ? I18n.tr("Say what to change, and what stays…") : I18n.tr("Describe the image…")
                            }
                        }
                    }
                    CoralToolButton {
                        id: addPicture
                        x: Tokens.space2
                        anchors.bottom: parent.bottom
                        anchors.bottomMargin: Tokens.space2
                        size: Tokens.coralControl
                        icon: "add_photo_alternate"
                        label: I18n.tr("Add a picture to change")
                        enabledState: root.has("image") || CoralImages.editor !== null
                        onClicked: FilePicker.open({ title: I18n.tr("The picture to change"), images: true, folder: CoralImages.folder }, paths => {
                            if (paths.length > 0)
                                root.change(String(paths[0]).replace(/^file:\/\//, ""));
                        })
                    }
                    CoralToolButton {
                        anchors.left: addPicture.right
                        anchors.bottom: parent.bottom
                        anchors.bottomMargin: Tokens.space2
                        visible: !root.editing          // it writes a whole picture, not a change
                        size: Tokens.coralControl
                        icon: "auto_awesome"
                        label: root.improving ? I18n.tr("Improving…") : I18n.tr("Improve with Coral")
                        color: root.improving ? Colors.primary : Colors.on.surfaceVariant
                        enabledState: prompt.text.trim() !== "" && !root.improving
                        onClicked: {
                            root.improving = true;
                            CoralImages.improve(prompt.text, t => {
                                prompt.text = t;
                                root.improving = false;
                            });
                        }
                    }
                    CoralToolButton {
                        anchors.right: parent.right
                        anchors.rightMargin: Tokens.space2
                        anchors.bottom: parent.bottom
                        anchors.bottomMargin: Tokens.space2
                        size: Tokens.coralControl
                        icon: CoralImages.making ? "stop" : "arrow_upward"
                        filled: true
                        label: CoralImages.making ? I18n.tr("Stop") : I18n.tr("Generate")
                        enabledState: CoralImages.making || (prompt.text.trim() !== "" && root.canRun && !(root.editing && root.picture === ""))
                        fill: Colors.primary
                        color: Colors.on.primary
                        onClicked: CoralImages.making ? CoralImages.stop() : root.generate()
                    }
                }
            }
            Row {
                anchors.top: tray.bottom
                anchors.topMargin: Tokens.space1
                x: Tokens.space2
                CoralQuiet {
                    id: sizeButton
                    visible: root.has("width")
                    readonly property var sizes: ({ square: ["crop_square", I18n.tr("Square")], portrait: ["crop_portrait", I18n.tr("Portrait")],
                        wallpaper: ["crop_landscape", I18n.tr("Wallpaper · %1×%2", root.screenReal[0], root.screenReal[1])] })
                    icon: sizes[root.size][0]
                    text: sizes[root.size][1]
                    label: I18n.tr("Size: %1", text)
                    style: "labelMd"
                    menu: true
                    onClicked: root.menu([["square", "portrait", "wallpaper"].map(s => ({ icon: sizes[s][0], text: sizes[s][1], checked: root.size === s ? true : undefined, run: () => root.size = s }))], sizeButton)
                }
                CoralQuiet {
                    id: countButton
                    visible: root.has("count")
                    text: "×" + root.count
                    label: I18n.tr("%1 at once", root.count)
                    style: "labelMd"
                    menu: true
                    onClicked: root.menu([[1, 2, 3, 4].map(n => ({ text: "×" + n, checked: root.count === n ? true : undefined, run: () => root.count = n }))], countButton)
                }
                CoralQuiet {
                    id: stepsButton
                    visible: root.stepsShown > 0
                    text: I18n.tr("%1 steps", root.stepsShown)
                    style: "labelMd"
                    menu: true
                    onClicked: root.menu([[{ text: I18n.tr("The workflow's own (%1)", root.wf?.values?.steps ?? 0), checked: root.steps === 0 ? true : undefined, run: () => root.steps = 0 }]
                        .concat([4, 8, 12, 20, 28, 40].map(n => ({ text: String(n), checked: root.steps === n ? true : undefined, run: () => root.steps = n })))], stepsButton)
                }
                CoralQuiet {
                    icon: "casino"
                    text: root.randomSeed ? I18n.tr("Random seed") : I18n.tr("Seed %1", root.seed)
                    style: "labelMd"
                    onClicked: {
                        root.randomSeed = !root.randomSeed;
                        if (!root.randomSeed)
                            root.seed = Math.floor(Math.random() * 1e9);
                    }
                }
            }
        }
    }
}
