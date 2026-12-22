import QtQuick
import Quickshell
import Quickshell.Widgets
import qs.theme
import qs.services
import qs.components

// The Coral app's Images page (apps/CoralImages): ComfyUI on this computer, run by Coral's
// daemon (services/CoralImages).
//   images     the title and what runs, Workflows & models; the prompt card (surface-container-
//              high, radius-xl): the prompt, then chips: the workflow, Square / Portrait /
//              Wallpaper, steps, the seed and how many, Improve with Coral and Generate; the one
//              being made (its live preview, coral-image-preview, the steps and Stop); the save
//              folder's pictures by day, as many coral-image-tile columns as fit.
//   workflows  Import workflow and Open ComfyUI; Reef's workflows and yours as one card of rows
//              (coral-workflow-row): the name with a Reef or Yours tag, what it's for, Default or
//              Use, and what's missing (its download size, one click fetches it); the models on
//              disk by kind.
// Without ComfyUI yet: what Set up installs, and its log while it runs.
Flickable {
    id: root

    property string mode: "images"          // images | workflows

    contentHeight: col.implicitHeight + Tokens.space8
    clip: true
    boundsBehavior: Flickable.StopAtBounds
    Component.onCompleted: CoralImages.watch(true)
    Component.onDestruction: CoralImages.watch(false)

    // What the next picture uses (the workflow's own values until changed here).
    property string workflowId: ""
    readonly property var wf: CoralImages.workflows.find(w => w.id === workflowId) ?? CoralImages.current
    property string size: "square"
    property int steps: 0                   // 0: the workflow's
    property bool randomSeed: true
    property int seed: 0
    property int count: 1
    property bool workflowMenu: false
    property bool improving: false

    readonly property var screenReal: Quickshell.screens[0] ? [Quickshell.screens[0].width, Quickshell.screens[0].height] : [1920, 1080]
    readonly property var screenSize: screenReal.map(v => Math.ceil(v / 16) * 16)       // models want multiples of 16
    readonly property var dims: size === "portrait" ? [832, 1216] : size === "wallpaper" ? screenSize : [1024, 1024]
    readonly property int stepsShown: steps > 0 ? steps : (wf?.values?.steps ?? 0)
    readonly property bool canRun: wf !== null && CoralImages.installed && (wf.models ?? []).every(m => m.have) && (wf.note ?? "") === "" || (wf?.note === "converting")

    function generate() {
        if (prompt.text.trim() === "" || CoralImages.making)
            return;
        if (!randomSeed && seed === 0)
            seed = Math.floor(Math.random() * 1e9);
        CoralImages.make({ workflow: wf?.id, prompt: prompt.text.trim(), width: dims[0], height: dims[1],
            steps: steps > 0 ? steps : undefined, seed: randomSeed ? undefined : seed, count: count });
    }

    // Pictures by day.
    readonly property var days: {
        const out = [];
        const day = 86400000;
        const today = new Date(Time.now.getFullYear(), Time.now.getMonth(), Time.now.getDate()).getTime();
        for (const g of CoralImages.gallery) {
            const h = g.time >= today ? I18n.tr("Today") : g.time >= today - day ? I18n.tr("Yesterday")
                : g.time >= today - 7 * day ? I18n.tr("Previous 7 days") : I18n.tr("Older");
            if (out.length === 0 || out[out.length - 1].header !== h)
                out.push({ header: h, items: [] });
            out[out.length - 1].items.push(g);
        }
        return out;
    }

    Shortcut {
        sequence: "Ctrl+Return"
        enabled: root.mode === "images"
        onActivated: root.generate()
    }

    component ToggleChip: Item {
        id: chip
        property string icon: ""
        property string text: ""
        property bool on: false
        property string label: text
        signal clicked
        implicitWidth: chipRow.implicitWidth + Tokens.space3 * 2
        implicitHeight: Tokens.coralQuant
        activeFocusOnTab: true
        Accessible.role: Accessible.Button
        Accessible.name: label
        Accessible.checked: on
        Keys.onReturnPressed: clicked()
        Keys.onSpacePressed: clicked()
        Rectangle {
            anchors.fill: parent
            radius: Tokens.radiusMd
            color: chip.on ? Colors.secondaryContainer : Colors.surfaceContainerHighest
            border.width: chip.activeFocus ? 2 : 0
            border.color: Colors.primary
            Rectangle {
                anchors.fill: parent
                radius: parent.radius
                color: Colors.on.surface
                opacity: chipMouse.pressed ? Tokens.statePressedOpacity : chipMouse.containsMouse ? Tokens.stateHoverOpacity : 0
            }
        }
        Row {
            id: chipRow
            anchors.centerIn: parent
            spacing: Tokens.space2
            Icon {
                anchors.verticalCenter: parent.verticalCenter
                visible: chip.icon !== ""
                name: chip.icon
                size: Tokens.iconXs
                color: chip.on ? Colors.on.secondaryContainer : Colors.on.surface
            }
            StyledText {
                anchors.verticalCenter: parent.verticalCenter
                style: "labelLg"
                color: chip.on ? Colors.on.secondaryContainer : Colors.on.surface
                text: chip.text
            }
        }
        MouseArea {
            id: chipMouse
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: chip.clicked()
        }
    }

    component Tag: Rectangle {
        property string text: ""
        property string tone: "reef"        // reef | yours | missing | plain
        implicitWidth: tagText.implicitWidth + Tokens.space2_5 * 2
        implicitHeight: Tokens.coralTag
        radius: Tokens.pill(height)
        color: tone === "reef" ? Colors.primaryContainer : tone === "yours" ? Colors.tertiaryContainer
            : tone === "missing" ? Colors.errorContainer : Colors.surfaceContainerHighest
        StyledText {
            id: tagText
            anchors.centerIn: parent
            style: "labelMd"
            color: parent.tone === "reef" ? Colors.on.primaryContainer : parent.tone === "yours" ? Colors.on.tertiaryContainer
                : parent.tone === "missing" ? Colors.on.errorContainer : Colors.on.surface
            text: parent.text
        }
    }

    Column {
        id: col
        x: Tokens.appPagePadding
        y: Tokens.space4
        width: root.width - Tokens.appPagePadding * 2
        spacing: Tokens.space4

        // ── header ──────────────────────────────────────────────
        Item {
            id: head
            width: parent.width
            // The buttons sit beside the title, or under it when there's no room (the window's
            // close button keeps its corner).
            readonly property real closeRoom: Tokens.appTool + Tokens.space3
            readonly property bool stacked: titleText.implicitWidth + headButtons.width + Tokens.space4 + closeRoom > width
            height: stacked ? titleCol.implicitHeight + Tokens.space3 + headButtons.height : Math.max(titleCol.implicitHeight, headButtons.implicitHeight)
            Column {
                id: titleCol
                width: parent.width - (head.stacked ? head.closeRoom : headButtons.width + Tokens.space3 + head.closeRoom)
                StyledText {
                    id: titleText
                    style: "settingsTitle"
                    color: Colors.on.surface
                    text: root.mode === "images" ? I18n.tr("Images") : I18n.tr("Workflows & models")
                    Accessible.role: Accessible.Heading
                }
                StyledText {
                    width: parent.width
                    wrapMode: Text.Wrap
                    style: "bodyMd"
                    color: Colors.on.surfaceVariant
                    text: !CoralImages.reachable ? I18n.tr("Coral isn't running")
                        : !CoralImages.installed ? I18n.tr("ComfyUI isn't set up yet")
                        : root.mode === "images" ? I18n.tr("ComfyUI on this computer · %1 %2", root.wf?.name ?? "",
                            root.canRun ? I18n.tr("ready") : I18n.tr("needs downloads"))
                        : I18n.tr("ComfyUI %1 · %2 GB of models", CoralImages.state.version ?? "",
                            Math.round((CoralImages.state.models ?? []).reduce((a, m) => a + m.size_gb, 0)))
                }
            }
            Row {
                id: headButtons
                x: head.stacked ? 0 : parent.width - width - head.closeRoom
                y: head.stacked ? titleCol.implicitHeight + Tokens.space3 : 0
                spacing: Tokens.space2
                CoralPill {
                    visible: root.mode === "images"
                    icon: "account_tree"
                    text: I18n.tr("Workflows & models")
                    onClicked: Coral.appPage = "workflows"
                }
                CoralPill {
                    visible: root.mode === "workflows"
                    icon: "upload_file"
                    text: I18n.tr("Import workflow")
                    enabledState: CoralImages.installed
                    onClicked: FilePicker.open({ title: I18n.tr("Import a ComfyUI workflow"), multiple: false }, paths => {
                        if (paths.length > 0)
                            CoralImages.importFile(paths[0]);
                    })
                }
                CoralPill {
                    visible: root.mode === "workflows"
                    icon: "open_in_new"
                    text: I18n.tr("Open ComfyUI")
                    enabledState: CoralImages.installed
                    onClicked: CoralImages.openComfy()
                }
            }
        }

        // ── setting up ──────────────────────────────────────────
        Rectangle {
            visible: CoralImages.reachable && !CoralImages.installed
            width: parent.width
            height: setupCol.implicitHeight + Tokens.space5 * 2
            radius: Tokens.radiusXl
            color: Colors.surfaceContainerHigh
            Column {
                id: setupCol
                x: Tokens.space5
                y: Tokens.space5
                width: parent.width - Tokens.space5 * 2
                spacing: Tokens.space3
                StyledText {
                    width: parent.width
                    wrapMode: Text.Wrap
                    style: "bodyLg"
                    color: Colors.on.surface
                    text: I18n.tr("Coral makes images with ComfyUI. Setting it up downloads it with PyTorch for this computer's graphics card, about 7 GB, into Coral's folder.")
                }
                CoralPill {
                    icon: CoralImages.setupState === "running" ? "progress_activity" : "download"
                    text: CoralImages.setupState === "running" ? I18n.tr("Setting up…") : CoralImages.setupState === "error" ? I18n.tr("Try again") : I18n.tr("Set up")
                    tone: "primary"
                    enabledState: CoralImages.setupState !== "running"
                    onClicked: CoralImages.setup()
                }
                StyledText {
                    width: parent.width
                    visible: (CoralImages.state.setup?.log ?? []).length > 0
                    wrapMode: Text.WrapAnywhere
                    style: "monoMd"
                    color: CoralImages.setupState === "error" ? Colors.error : Colors.on.surfaceVariant
                    text: (CoralImages.state.setup?.log ?? []).join("\n")
                }
            }
        }

        // ── the prompt ──────────────────────────────────────────
        Rectangle {
            visible: root.mode === "images" && CoralImages.installed
            width: parent.width
            height: promptCol.implicitHeight + Tokens.space4 * 2
            radius: Tokens.radiusXl
            color: Colors.surfaceContainerHigh
            Column {
                id: promptCol
                x: Tokens.space5
                y: Tokens.space4
                width: parent.width - Tokens.space5 * 2
                spacing: Tokens.space3

                TextEdit {
                    TypingSounds {}
                    id: prompt
                    width: parent.width
                    height: Math.max(implicitHeight, Tokens.coralDiffLine * 2)
                    wrapMode: TextEdit.Wrap
                    font: Type.font("bodyLg")
                    color: Colors.on.surface
                    selectionColor: Colors.primaryContainer
                    selectedTextColor: Colors.on.primaryContainer
                    focus: true
                    Accessible.role: Accessible.EditableText
                    Accessible.name: I18n.tr("Describe the image")
                    Keys.onPressed: event => {
                        if ((event.key === Qt.Key_Return || event.key === Qt.Key_Enter) && !(event.modifiers & Qt.ShiftModifier)) {
                            root.generate();
                            event.accepted = true;
                        }
                    }
                    StyledText {
                        visible: prompt.text === ""
                        style: "bodyLg"
                        color: Colors.on.surfaceVariant
                        text: I18n.tr("Describe the image…")
                    }
                }

                Flow {
                    width: parent.width
                    spacing: Tokens.space2
                    ToggleChip {
                        icon: "account_tree"
                        text: (root.wf?.name ?? I18n.tr("No workflow")) + " ▾"
                        label: I18n.tr("Workflow: %1", root.wf?.name ?? "")
                        on: true
                        onClicked: root.workflowMenu = !root.workflowMenu
                    }
                    ToggleChip {
                        icon: "crop_square"
                        text: I18n.tr("Square")
                        on: root.size === "square"
                        onClicked: root.size = "square"
                    }
                    ToggleChip {
                        icon: "crop_portrait"
                        text: I18n.tr("Portrait")
                        on: root.size === "portrait"
                        onClicked: root.size = "portrait"
                    }
                    ToggleChip {
                        icon: "crop_landscape"
                        text: I18n.tr("Wallpaper · %1×%2", root.screenReal[0], root.screenReal[1])
                        on: root.size === "wallpaper"
                        onClicked: root.size = "wallpaper"
                    }
                    ToggleChip {
                        visible: root.stepsShown > 0
                        icon: "tune"
                        text: I18n.tr("%1 steps", root.stepsShown)
                        label: I18n.tr("%1 steps; press for more", root.stepsShown)
                        on: root.steps > 0
                        // 4 → 8 → 12 … 40, then back to the workflow's own.
                        onClicked: root.steps = root.stepsShown >= 40 ? 0 : Math.ceil((root.stepsShown + 1) / 4) * 4
                    }
                    ToggleChip {
                        icon: "casino"
                        text: root.randomSeed ? I18n.tr("Random seed") : I18n.tr("Seed %1", root.seed)
                        on: !root.randomSeed
                        onClicked: {
                            root.randomSeed = !root.randomSeed;
                            if (!root.randomSeed)
                                root.seed = Math.floor(Math.random() * 1e9);
                        }
                    }
                    ToggleChip {
                        icon: "filter_none"
                        text: "×" + root.count
                        label: I18n.tr("%1 at once", root.count)
                        onClicked: root.count = root.count % 4 + 1
                    }
                    CoralPill {
                        icon: "auto_awesome"
                        text: root.improving ? I18n.tr("Improving…") : I18n.tr("Improve with Coral")
                        size: Tokens.coralQuant
                        enabledState: prompt.text.trim() !== "" && !root.improving
                        onClicked: {
                            root.improving = true;
                            CoralImages.improve(prompt.text, t => {
                                prompt.text = t;
                                root.improving = false;
                            });
                        }
                    }
                    CoralPill {
                        icon: "brush"
                        text: I18n.tr("Generate")
                        tone: "primary"
                        size: Tokens.coralQuant
                        enabledState: prompt.text.trim() !== "" && !CoralImages.making && root.canRun
                        onClicked: root.generate()
                    }
                }

                // The workflow menu.
                Column {
                    visible: root.workflowMenu
                    width: parent.width
                    spacing: Tokens.spaceHalf
                    Repeater {
                        model: CoralImages.workflows
                        AppNavRow {
                            required property var modelData
                            required property int index
                            width: parent.width
                            icon: "account_tree"
                            tint: modelData.source === "reef" ? "primary" : "tertiary"
                            text: modelData.name + ((modelData.models ?? []).every(m => m.have) ? "" : " · " + I18n.tr("needs downloads"))
                            first: index === 0
                            last: index === CoralImages.workflows.length - 1
                            current: modelData.id === root.wf?.id
                            onClicked: {
                                root.workflowId = modelData.id;
                                root.steps = 0;
                                root.workflowMenu = false;
                            }
                        }
                    }
                }

                StyledText {
                    width: parent.width
                    visible: root.wf !== null && !root.canRun && CoralImages.installed
                    wrapMode: Text.Wrap
                    style: "bodyMd"
                    color: Colors.on.surfaceVariant
                    text: (root.wf?.note ?? "") !== "" ? root.wf.note
                        : I18n.tr("%1 needs %2 GB of models: Workflows & models downloads them.", root.wf?.name ?? "", root.wf?.missing_gb ?? 0)
                }
            }
        }

        // ── the one being made ──────────────────────────────────
        Rectangle {
            visible: root.mode === "images" && (CoralImages.making || CoralImages.error !== "")
            width: parent.width
            height: (CoralImages.making ? Tokens.coralImagePreview : errText.implicitHeight) + Tokens.space3_5 * 2
            radius: Tokens.radiusXl
            color: Colors.surfaceContainer
            ClippingRectangle {
                id: previewBox
                visible: CoralImages.making
                x: Tokens.space3_5
                y: Tokens.space3_5
                width: Tokens.coralImagePreview
                height: Tokens.coralImagePreview
                radius: Tokens.radiusLg
                color: Colors.surfaceContainerHigh
                Image {
                    anchors.fill: parent
                    source: CoralImages.preview !== "" ? "file://" + CoralImages.preview + "?" + CoralImages.previewTick : ""
                    fillMode: Image.PreserveAspectCrop
                    cache: false
                    Accessible.role: Accessible.Graphic
                    Accessible.name: I18n.tr("The picture being made")
                }
            }
            Column {
                visible: CoralImages.making
                x: previewBox.x + previewBox.width + Tokens.space5
                anchors.verticalCenter: parent.verticalCenter
                width: parent.width - x - Tokens.space4
                spacing: Tokens.space2_5
                StyledText {
                    style: "titleMdEmphasized"
                    color: Colors.on.surface
                    text: CoralImages.total > 0 ? I18n.tr("Step %1 of %2", CoralImages.step, CoralImages.total)
                        : CoralImages.phase === "converting" ? I18n.tr("Getting the workflow ready…")
                        : CoralImages.phase === "writing" ? I18n.tr("Coral is writing the caption…")
                        : CoralImages.phase === "starting" ? I18n.tr("Starting ComfyUI…") : I18n.tr("Loading the models…")
                }
                Rectangle {
                    width: parent.width * 0.6
                    height: Tokens.space2
                    radius: Tokens.pill(height)
                    color: Colors.surfaceContainerHighest
                    Rectangle {
                        width: parent.width * (CoralImages.total > 0 ? CoralImages.step / CoralImages.total : 0)
                        height: parent.height
                        radius: parent.radius
                        color: Colors.primary
                        Behavior on width {
                            MotionAnimation {
                                spec: Motion.spatialDefault
                            }
                        }
                    }
                }
                StyledText {
                    width: parent.width
                    wrapMode: Text.Wrap
                    style: "bodyMd"
                    color: Colors.on.surfaceVariant
                    text: (root.wf?.name ?? "") + " · " + root.dims[0] + "×" + root.dims[1]
                }
                CoralPill {
                    icon: "stop"
                    text: I18n.tr("Stop")
                    onClicked: CoralImages.stop()
                }
            }
            StyledText {
                id: errText
                visible: !CoralImages.making
                x: Tokens.space4
                y: Tokens.space3_5
                width: parent.width - Tokens.space4 * 2
                wrapMode: Text.Wrap
                style: "bodyMd"
                color: Colors.error
                text: CoralImages.error
            }
        }

        // ── the pictures ────────────────────────────────────────
        StyledText {
            visible: root.mode === "images" && root.days.length === 0 && CoralImages.installed
            style: "bodyMd"
            color: Colors.on.surfaceVariant
            text: I18n.tr("Pictures you make show here, and stay in %1.", CoralImages.folder.replace(Quickshell.env("HOME"), "~"))
        }
        Repeater {
            model: root.mode === "images" ? root.days : []
            Column {
                id: dayCol
                required property var modelData
                width: col.width
                spacing: Tokens.space2
                readonly property int columns: Math.max(1, Math.floor((width + Tokens.space2) / (Tokens.coralImageTile + Tokens.space2)))
                readonly property real tile: (width - Tokens.space2 * (columns - 1)) / columns
                StyledText {
                    leftPadding: Tokens.space1
                    style: "settingsSection"
                    color: Colors.primary
                    text: dayCol.modelData.header
                    Accessible.role: Accessible.Heading
                }
                Flow {
                    width: parent.width
                    spacing: Tokens.space2
                    Repeater {
                        model: dayCol.modelData.items
                        ClippingRectangle {
                            id: tile
                            required property var modelData
                            width: dayCol.tile
                            height: dayCol.tile
                            radius: Tokens.radiusLg
                            color: Colors.surfaceContainerHigh
                            activeFocusOnTab: true
                            Accessible.role: Accessible.Button
                            Accessible.name: I18n.tr("Open %1 in Photos", modelData.path.split("/").pop())
                            Keys.onReturnPressed: Photos.open(modelData.path)
                            border.width: activeFocus ? 2 : 0
                            border.color: Colors.primary
                            Image {
                                anchors.fill: parent
                                source: "file://" + tile.modelData.path
                                sourceSize: Qt.size(Tokens.coralImageTile * 2, Tokens.coralImageTile * 2)
                                fillMode: Image.PreserveAspectCrop
                                asynchronous: true
                            }
                            MouseArea {
                                anchors.fill: parent
                                acceptedButtons: Qt.LeftButton | Qt.RightButton
                                cursorShape: Qt.PointingHandCursor
                                onClicked: mouse => mouse.button === Qt.RightButton ? Photos.setWallpaper(tile.modelData.path) : Photos.open(tile.modelData.path)
                            }
                        }
                    }
                }
            }
        }

        // ── workflows ───────────────────────────────────────────
        StyledText {
            visible: root.mode === "workflows"
            leftPadding: Tokens.space1
            style: "settingsSection"
            color: Colors.primary
            text: I18n.tr("Workflows")
        }
        Column {
            visible: root.mode === "workflows"
            width: parent.width
            spacing: Tokens.spaceHalf
            Repeater {
                model: CoralImages.workflows
                Rectangle {
                    id: wrow
                    required property var modelData
                    required property int index
                    readonly property var w: modelData
                    readonly property var missing: (w.models ?? []).filter(m => !m.have)
                    readonly property var job: missing.map(m => CoralImages.downloadOf(m.folder + "/" + m.file)).find(j => j) ?? null
                    readonly property bool isDefault: w.id === CoralImages.defaultId
                    property bool confirming: false
                    width: parent.width
                    height: Math.max(Tokens.coralWorkflowRow, wcol.implicitHeight + Tokens.space3 * 2)
                    topLeftRadius: index === 0 ? Tokens.radiusXl : Tokens.radiusXs
                    topRightRadius: topLeftRadius
                    bottomLeftRadius: index === CoralImages.workflows.length - 1 ? Tokens.radiusXl : Tokens.radiusXs
                    bottomRightRadius: bottomLeftRadius
                    color: Colors.surfaceContainerHigh
                    Timer {
                        running: wrow.confirming
                        interval: 3000
                        onTriggered: wrow.confirming = false
                    }
                    Column {
                        id: wcol
                        x: Tokens.space5
                        anchors.verticalCenter: parent.verticalCenter
                        width: parent.width - x - wactions.width - Tokens.space4 * 2
                        spacing: Tokens.spaceHalf
                        Row {
                            spacing: Tokens.space2
                            StyledText {
                                anchors.verticalCenter: parent.verticalCenter
                                width: Math.min(implicitWidth, wcol.width - wtag.width - Tokens.space2)
                                elide: Text.ElideRight
                                style: "titleMdEmphasized"
                                color: Colors.on.surface
                                text: wrow.w.name
                            }
                            Tag {
                                id: wtag
                                anchors.verticalCenter: parent.verticalCenter
                                tone: wrow.w.source === "reef" ? "reef" : "yours"
                                text: wrow.w.source === "reef" ? (wrow.w.edited ? I18n.tr("Reef · edited") : I18n.tr("Reef")) : I18n.tr("Yours")
                            }
                        }
                        StyledText {
                            width: parent.width
                            wrapMode: Text.Wrap
                            style: "bodyMd"
                            color: (wrow.w.note ?? "") !== "" && wrow.w.note !== "converting" ? Colors.error : Colors.on.surfaceVariant
                            text: (wrow.w.note ?? "") !== "" && wrow.w.note !== "converting" ? wrow.w.note
                                : wrow.w.note === "converting" ? I18n.tr("Gets ready the first time it runs")
                                : wrow.w.about !== "" ? wrow.w.about
                                : (wrow.w.models ?? []).map(m => m.file.replace(/\.(safetensors|gguf|pth?)$/, "")).join(" · ")
                        }
                        // A download under way.
                        Row {
                            visible: wrow.job !== null
                            spacing: Tokens.space3
                            Rectangle {
                                anchors.verticalCenter: parent.verticalCenter
                                width: wcol.width * 0.4
                                height: Tokens.space2
                                radius: Tokens.pill(height)
                                color: Colors.surfaceContainer
                                Rectangle {
                                    width: parent.width * (wrow.job && wrow.job.total > 0 ? wrow.job.done / wrow.job.total : 0)
                                    height: parent.height
                                    radius: parent.radius
                                    color: Colors.tertiary
                                }
                            }
                            StyledText {
                                anchors.verticalCenter: parent.verticalCenter
                                width: wcol.width * 0.6 - Tokens.space3
                                elide: Text.ElideMiddle
                                style: "labelLg"
                                color: Colors.on.surfaceVariant
                                text: wrow.job ? I18n.tr("%1 · %2 MB/s", wrow.job.file, (wrow.job.speed / 1e6).toFixed(1)) : ""
                            }
                        }
                    }
                    Row {
                        id: wactions
                        anchors.right: parent.right
                        anchors.rightMargin: Tokens.space4
                        anchors.verticalCenter: parent.verticalCenter
                        spacing: Tokens.space2
                        Tag {
                            anchors.verticalCenter: parent.verticalCenter
                            visible: wrow.missing.length > 0 && wrow.job === null
                            tone: "missing"
                            text: wrow.missing.length === 1 ? I18n.tr("Missing a model") : I18n.tr("Missing %1 models", wrow.missing.length)
                        }
                        Tag {
                            anchors.verticalCenter: parent.verticalCenter
                            visible: wrow.isDefault
                            tone: "plain"
                            text: I18n.tr("Default")
                        }
                        CoralPill {
                            anchors.verticalCenter: parent.verticalCenter
                            visible: wrow.missing.length > 0 && wrow.job === null && (wrow.w.missing_unknown ?? []).length === 0
                            icon: "download"
                            text: I18n.tr("%1 GB", wrow.w.missing_gb)
                            label: I18n.tr("Download %1 GB for %2", wrow.w.missing_gb, wrow.w.name)
                            onClicked: CoralImages.download(wrow.w.id)
                        }
                        CoralPill {
                            anchors.verticalCenter: parent.verticalCenter
                            visible: wrow.job !== null
                            icon: "close"
                            label: I18n.tr("Stop the download")
                            onClicked: CoralImages.cancelDownload(wrow.job.key)
                        }
                        CoralPill {
                            anchors.verticalCenter: parent.verticalCenter
                            visible: !wrow.isDefault && wrow.missing.length === 0
                            text: I18n.tr("Use")
                            label: I18n.tr("Use %1 for new pictures", wrow.w.name)
                            onClicked: CoralImages.setDefault(wrow.w.id)
                        }
                        CoralToolButton {
                            anchors.verticalCenter: parent.verticalCenter
                            visible: wrow.w.source !== "reef" || wrow.w.edited
                            icon: wrow.confirming ? "delete_forever" : wrow.w.source === "reef" ? "restart_alt" : "delete"
                            label: wrow.w.source === "reef" ? I18n.tr("Back to Reef's settings")
                                : wrow.confirming ? I18n.tr("Delete for good") : I18n.tr("Delete the workflow")
                            color: wrow.confirming ? Colors.error : Colors.on.surfaceVariant
                            onClicked: wrow.w.source === "reef" || wrow.confirming ? CoralImages.remove(wrow.w.id) : (wrow.confirming = true)
                        }
                    }
                }
            }
        }

        // ── models on disk ──────────────────────────────────────
        StyledText {
            visible: root.mode === "workflows"
            leftPadding: Tokens.space1
            style: "settingsSection"
            color: Colors.primary
            text: I18n.tr("Models")
        }
        Column {
            id: modelsCol
            visible: root.mode === "workflows"
            width: parent.width
            spacing: Tokens.spaceHalf
            readonly property var kinds: {
                const names = { diffusion_models: I18n.tr("Diffusion"), checkpoints: I18n.tr("Checkpoints"), text_encoders: I18n.tr("Text encoders"),
                    vae: I18n.tr("VAE"), loras: I18n.tr("LoRAs"), upscale_models: I18n.tr("Upscalers") };
                const out = [];
                for (const m of CoralImages.state.models ?? []) {
                    const k = names[m.folder] ?? m.folder;
                    let g = out.find(x => x.name === k);
                    if (!g)
                        out.push(g = { name: k, files: [] });
                    g.files.push(m.file.replace(/\.(safetensors|gguf|pth?|ckpt|sft)$/, "") + " · " + m.size_gb + " GB");
                }
                return out;
            }
            StyledText {
                visible: modelsCol.kinds.length === 0
                leftPadding: Tokens.space1
                style: "bodyMd"
                color: Colors.on.surfaceVariant
                text: I18n.tr("No models yet: download a workflow's above.")
            }
            Repeater {
                model: modelsCol.kinds
                Rectangle {
                    required property var modelData
                    required property int index
                    width: parent.width
                    height: Math.max(Tokens.coralWorkflowRow, mcol.implicitHeight + Tokens.space3 * 2)
                    topLeftRadius: index === 0 ? Tokens.radiusXl : Tokens.radiusXs
                    topRightRadius: topLeftRadius
                    bottomLeftRadius: index === modelsCol.kinds.length - 1 ? Tokens.radiusXl : Tokens.radiusXs
                    bottomRightRadius: bottomLeftRadius
                    color: Colors.surfaceContainerHigh
                    Column {
                        id: mcol
                        x: Tokens.space5
                        anchors.verticalCenter: parent.verticalCenter
                        width: parent.width - Tokens.space5 * 2
                        StyledText {
                            style: "titleMdEmphasized"
                            color: Colors.on.surface
                            text: modelData.name
                        }
                        StyledText {
                            width: parent.width
                            wrapMode: Text.Wrap
                            style: "bodyMd"
                            color: Colors.on.surfaceVariant
                            text: modelData.files.join("\n")
                        }
                    }
                }
            }
        }
    }
}
