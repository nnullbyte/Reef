import QtQuick
import Quickshell
import qs.theme
import qs.services
import qs.components

// The Coral app (SURFACES.md → Coral → App): a workspace for working with Coral, on the window
// Reef's apps share (AppWindow), quieter than the others: its text keeps the shell's size, the
// surfaces are the darkest ones (surface-container-lowest, the sidebar and the side pane on
// surface-container-low) and controls are small and bare until they're hovered.
//
//   the sidebar     CoralSidebar: Coral's mark and name, New session, Search, Images, Extensions, Scheduled; conversations
//                   by project; Models, Dashboard, Settings. Its button, or Ctrl+B, hides it
//   the session     a bar (coral-head) with its title and project and the side pane's button, the
//                   conversation (a column of coral-app-column at most) and the prompt box
//                   (CoralComposer) under it; a new session has the prompt box in the middle, under a
//                   greeting, and it springs down with the first question
//   the side pane   CoralPane: Changes, Files, Terminal, Plan (Ctrl+J). It goes over the
//                   conversation when both don't fit
//
// What Coral does between its words is a line each (CoralStep), folded into one once it's done
// (CoralSteps). The other pages (Images, Extensions, Scheduled, Models, Dashboard) take the
// session's place; Coral.appPage says which shows.
//
// Files can be dropped anywhere on the window. Ctrl+N starts a session, Ctrl+K or Ctrl+F searches,
// Ctrl+1…9 open the first nine; Escape closes a menu, the search or a page, or stops Coral.
AppWindow {
    id: root

    title: "Coral"
    // A tiling window like any app (hypr rules.lua no longer floats it).
    tiled: true
    textScale: 1
    color: Colors.surfaceContainerLowest
    navColor: Colors.surfaceContainerLow
    navWidth: Tokens.coralSideWidth
    railWidth: Tokens.coralSideRow + Tokens.space2 * 2
    navShown: workspace.sidebar
    // The sidebar folds to its rail before the side pane has to go over the conversation.
    compactWidth: Math.max(Tokens.coralSideWidth + Tokens.coralMainMin, paneShown.wanted ? Tokens.coralSideWidth + Tokens.coralMainMin + Tokens.coralPaneWidth * 0.8 : 0)
    closeSize: Tokens.coralControl
    closeMargin: (Tokens.coralHead - Tokens.coralControl) / 2
    closeColor: Qt.alpha(Colors.surfaceContainerHigh, 0)
    designWidth: Tokens.coralAppWidth
    designHeight: Tokens.coralAppHeight
    closeLabel: I18n.tr("Close Coral")

    readonly property var workspace: Config.options.coral.workspace
    readonly property bool onChat: Coral.appPage === "chat"

    onClosed: Coral.appOpen = false
    onCloseRequested: Coral.appOpen = false
    onPageRequested: index => {
        const c = side.shownChats[index];
        if (c) {
            Coral.appPage = "chat";
            Coral.openChat(c.id);
        }
    }
    function newSession(folder) {
        Coral.appPage = "chat";
        Coral.newChat(folder ?? "");
        composer.focusField();
    }
    Component.onCompleted: {
        Coral.watching(true);
        CoralWork.watch(true);
        CoralEngine.watch(true);
        if (Coral.models.length === 0)
            Coral.refreshModels();
        Qt.callLater(() => composer.focusField());
    }
    Component.onDestruction: {
        Coral.watching(false);
        CoralWork.watch(false);
        CoralEngine.watch(false);
    }
    Connections {
        target: Coral
        function onChatIdChanged() {
            if (root.onChat)
                composer.focusField();
        }
    }

    // Attachments come from the portal's picker (Nautilus).
    function attachFiles() {
        FilePicker.open({ title: I18n.tr("Attach to the conversation"), multiple: true }, paths => Coral.attach(paths));
    }

    // ── keys ────────────────────────────────────────────────────
    Shortcut {
        sequence: "Ctrl+N"
        onActivated: root.newSession(Coral.folder)
    }
    Shortcut {
        sequences: ["Ctrl+K", "Ctrl+F"]
        onActivated: {
            Config.options.coral.workspace.sidebar = true;
            side.search();
        }
    }
    Shortcut {
        sequence: "Ctrl+B"
        onActivated: Config.options.coral.workspace.sidebar = !root.workspace.sidebar
    }
    Shortcut {
        sequence: "Ctrl+J"
        enabled: root.onChat
        onActivated: Config.options.coral.workspace.pane = !root.workspace.pane
    }
    Shortcut {
        sequence: "Escape"
        onActivated: {
            if (viewer.active)
                viewer.active = false;
            else if (popup.open)
                popup.hide();
            else if (root.onChat && composer.closeSuggestions())
                return;
            else if (Coral.appPage === "workflows")
                Coral.appPage = "images";
            else if (side.searching)
                side.closeSearch();
            else if (!root.onChat)
                Coral.appPage = "chat";
            else if (Coral.busy)
                Coral.stop();
        }
    }

    // Anywhere on the window, sidebar included.
    DropArea {
        id: drop
        parent: root.contentItem.parent
        anchors.fill: parent
        keys: ["text/uri-list"]
        onDropped: event => {
            if (event.hasUrls)
                Coral.attach(event.urls.map(u => u.toString()));
        }
    }

    // ── sidebar ─────────────────────────────────────────────────
    sidebar: CoralSidebar {
        id: side
        anchors.fill: parent
        folded: root.folded
        onNewRequested: folder => root.newSession(folder)
        onMenu: (model, item, x, y) => {
            const p = item.mapToItem(popup, x, y);
            popup.show(model, { at: Qt.point(p.x, p.y) });
        }
    }

    // ── the other pages ─────────────────────────────────────────
    component Page: Loader {
        anchors.fill: parent
        anchors.topMargin: Tokens.coralHead
        visible: active
    }
    Page {
        active: Coral.appPage === "models"
        sourceComponent: CoralModels {}
    }
    Page {
        active: Coral.appPage === "dashboard"
        sourceComponent: CoralDashboard {
            onModelsRequested: Coral.appPage = "models"
        }
    }
    Page {
        active: Coral.appPage === "extras"
        sourceComponent: CoralExtras {
            onCompose: text => composer.prefill(text)
        }
    }
    Page {
        active: Coral.appPage === "jobs"
        sourceComponent: CoralJobs {}
    }
    // Images and Workflows & models (apps/CoralImages).
    Page {
        active: (Coral.appPage === "images" || Coral.appPage === "workflows") && CoralImages.enabled
        sourceComponent: CoralImagesPage {
            mode: Coral.appPage
            onView: (paths, at) => root.view(paths, at)
            onMenu: (model, item) => root.showMenu(model, item, "above")
        }
    }
    // A model's settings (the model menu → Model settings…).
    Page {
        active: Coral.appPage === "modelSettings" && Coral.settingsModel !== ""
        sourceComponent: Flickable {
            id: settingsPage
            contentHeight: settingsCol.implicitHeight + Tokens.space8
            clip: true
            boundsBehavior: Flickable.StopAtBounds
            Column {
                id: settingsCol
                width: Math.min(settingsPage.width - Tokens.space6 * 2, Tokens.coralAppColumn)
                x: (settingsPage.width - width) / 2
                y: Tokens.space2
                spacing: Tokens.space3
                StyledText {
                    width: parent.width
                    elide: Text.ElideRight
                    style: "bodySm"
                    color: Colors.on.surfaceVariant
                    readonly property var entry: CoralEngine.catalog.find(m => m.key === Coral.settingsModel)
                    text: Coral.settingsModel.includes("/") ? I18n.tr("%1 · a cloud model", Coral.settingsModel)
                        : I18n.tr("%1 · on this computer", entry?.name ?? Coral.settingsModel)
                }
                CoralModelSettings {
                    width: parent.width
                    modelKey: Coral.settingsModel
                }
                StyledText {
                    width: parent.width
                    visible: Coral.settingsModel.includes("/")
                    wrapMode: Text.Wrap
                    style: "bodySm"
                    color: Colors.on.surfaceVariant
                    text: I18n.tr("Context and memory belong to the service; only models on this computer have them.")
                }
            }
        }
    }

    // ── the bar ─────────────────────────────────────────────────
    Item {
        id: head
        width: root.contentItem.width - (paneShown.over ? 0 : paneShown.value)
        height: Tokens.coralHead
        z: 2
        CoralToolButton {
            id: sideButton
            x: Tokens.space2
            anchors.verticalCenter: parent.verticalCenter
            size: Tokens.coralControl
            icon: root.workspace.sidebar ? "left_panel_close" : "left_panel_open"
            label: root.workspace.sidebar ? I18n.tr("Hide the sidebar") : I18n.tr("Show the sidebar")
            onClicked: Config.options.coral.workspace.sidebar = !root.workspace.sidebar
        }
        StyledText {
            id: titleText
            anchors.left: sideButton.right
            anchors.leftMargin: Tokens.space2
            anchors.verticalCenter: parent.verticalCenter
            width: Math.min(implicitWidth, headTools.x - x - Tokens.space3)
            elide: Text.ElideRight
            style: "tileLabel"
            color: Colors.on.surface
            text: root.onChat ? (Coral.messages.length > 0 ? Coral.chat?.title ?? I18n.tr("New session") : "")
                : ({ images: I18n.tr("Images"), workflows: I18n.tr("Workflows & models"), extras: I18n.tr("Extensions"), jobs: I18n.tr("Scheduled"),
                    models: I18n.tr("Models"), dashboard: I18n.tr("Dashboard"), modelSettings: I18n.tr("Model settings") })[Coral.appPage] ?? ""
            Accessible.role: Accessible.Heading
        }
        StyledText {
            anchors.left: titleText.right
            anchors.leftMargin: Tokens.space2
            anchors.baseline: titleText.baseline
            visible: root.onChat && Coral.messages.length > 0 && Coral.folder !== ""
            width: Math.min(implicitWidth, Math.max(0, headTools.x - x - Tokens.space3))
            elide: Text.ElideRight
            style: "bodySm"
            color: Colors.on.surfaceVariant
            text: composer.folderName
        }
        Row {
            id: headTools
            anchors.right: parent.right
            // The window's close button keeps its corner.
            anchors.rightMargin: paneShown.value > 0 && !paneShown.over ? Tokens.space2 : root.closeMargin + root.closeSize + Tokens.space1
            anchors.verticalCenter: parent.verticalCenter
            CoralToolButton {
                visible: root.onChat && Coral.agentAvailable
                size: Tokens.coralControl
                icon: root.workspace.pane ? "right_panel_close" : "right_panel_open"
                label: root.workspace.pane ? I18n.tr("Hide the side pane") : I18n.tr("Changes, files and terminal")
                onClicked: Config.options.coral.workspace.pane = !root.workspace.pane
            }
        }
    }

    // ── the session ─────────────────────────────────────────────
    Item {
        id: main
        y: Tokens.coralHead
        width: head.width
        height: root.contentItem.height - y
        visible: root.onChat
        clip: true
        readonly property bool empty: Coral.messages.length === 0
        readonly property real column: Math.min(width - Tokens.space4 * 2, Tokens.coralAppColumn)

        // A folder whose own hooks, servers or rules wait for the person's word.
        Rectangle {
            id: trustBar
            visible: CoralWork.untrusted
            x: (main.width - width) / 2
            width: main.column
            height: visible ? Math.max(trustText.implicitHeight, Tokens.coralControl) + Tokens.space2 * 2 : 0
            radius: Tokens.radiusLg
            color: Colors.surfaceContainerLow
            Icon {
                id: trustIcon
                x: Tokens.space3
                anchors.verticalCenter: parent.verticalCenter
                name: "shield_question"
                size: Tokens.iconXs
                color: Colors.tertiary
            }
            StyledText {
                id: trustText
                anchors.left: trustIcon.right
                anchors.leftMargin: Tokens.space2
                anchors.right: trustButton.left
                anchors.rightMargin: Tokens.space2
                anchors.verticalCenter: parent.verticalCenter
                wrapMode: Text.Wrap
                style: "bodySm"
                text: I18n.tr("This project has its own %1, which can run things on this computer. They're off until you trust it.", (CoralWork.trust?.files ?? []).join(", "))
            }
            CoralPill {
                id: trustButton
                anchors.right: parent.right
                anchors.rightMargin: Tokens.space2
                anchors.verticalCenter: parent.verticalCenter
                size: Tokens.coralControl
                text: I18n.tr("Trust it")
                onClicked: CoralWork.trustFolder(true)
            }
        }

        // The conversation, as rows: a message, one thing Coral did, or several in a row.
        readonly property var rows: {
            const out = [], m = Coral.messages;
            for (let i = 0; i < m.length; i++) {
                if (m[i].role !== "tool") {
                    // A reply with nothing in it yet but its place.
                    out.push({ kind: "message", at: i });
                    continue;
                }
                const alone = m[i].tool === "info" || m[i].tool === "make_image" || (m[i].state === "asking" && !m[i].ask?.answered);
                const last = out[out.length - 1];
                if (!alone && last?.kind === "steps" && last.to === i - 1)
                    last.to = i;
                else
                    out.push({ kind: alone ? "step" : "steps", at: i, to: i });
            }
            return out;
        }

        ListView {
            id: messages
            anchors.top: trustBar.bottom
            anchors.bottom: composer.top
            anchors.bottomMargin: Tokens.space3
            width: parent.width
            visible: !main.empty
            clip: true
            spacing: Tokens.space3
            boundsBehavior: Flickable.StopAtBounds
            model: main.rows.length
            // Follow a reply as it streams, unless scrolled up to read.
            property bool atEnd: true
            onMovementEnded: atEnd = contentY + height >= contentHeight - Tokens.space8
            onContentHeightChanged: if (atEnd) positionViewAtEnd()
            onHeightChanged: if (atEnd) positionViewAtEnd()
            onCountChanged: {
                atEnd = true;
                Qt.callLater(positionViewAtEnd);
            }
            header: Item {
                width: 1
                height: Tokens.space2
            }
            footer: Item {
                width: messages.width
                height: working.visible ? Tokens.coralStep + Tokens.space3 : Tokens.space3
                // Between two steps, and while the model loads.
                Row {
                    id: working
                    x: (parent.width - main.column) / 2
                    y: Tokens.space2
                    visible: CoralAgent.running && !CoralAgent.asksIn(Coral.chatId) && (Coral.status === "thinking" || CoralAgent.loading !== "" || root.betweenSteps)
                    spacing: Tokens.space2
                    CoralMark {
                        anchors.verticalCenter: parent.verticalCenter
                        size: Tokens.iconSm
                        busy: true
                    }
                    StyledText {
                        anchors.verticalCenter: parent.verticalCenter
                        style: "rowLabel"
                        color: Colors.on.surfaceVariant
                        text: CoralAgent.loading !== "" ? I18n.tr("Loading %1…", CoralAgent.loading) : I18n.tr("Working…")
                    }
                }
            }
            delegate: Item {
                id: slot
                required property int index
                readonly property var row: main.rows[index] ?? null
                width: messages.width
                height: content.item?.implicitHeight ?? 0
                Loader {
                    id: content
                    x: (parent.width - main.column) / 2
                    width: main.column
                    sourceComponent: slot.row?.kind === "steps" ? stepsRow : slot.row?.kind === "step" ? stepRow : slot.row ? messageRow : null
                }
                Component {
                    id: messageRow
                    CoralMessage {
                        width: content.width
                        index: slot.row?.at ?? 0
                    }
                }
                Component {
                    id: stepRow
                    CoralStep {
                        width: content.width
                        index: slot.row?.at ?? 0
                        onView: (paths, at) => root.view(paths, at)
                    }
                }
                Component {
                    id: stepsRow
                    CoralSteps {
                        width: content.width
                        from: slot.row?.at ?? 0
                        to: slot.row?.to ?? 0
                        // Open while Coral is at it.
                        fold: root.workspace.foldSteps && !(CoralAgent.running && slot.index === main.rows.length - 1)
                        onView: (paths, at) => root.view(paths, at)
                    }
                }
            }
        }

        // A new session: a greeting over the prompt box.
        Column {
            anchors.horizontalCenter: parent.horizontalCenter
            anchors.bottom: composer.top
            anchors.bottomMargin: Tokens.space6
            opacity: greet.value
            visible: opacity > 0.01
            width: main.column
            spacing: Tokens.space3
            Spring {
                id: greet
                spec: Motion.effectsFast
                target: main.empty ? 1 : 0
            }
            CoralMark {
                anchors.horizontalCenter: parent.horizontalCenter
                size: Tokens.coralGreetingMark
            }
            StyledText {
                width: parent.width
                horizontalAlignment: Text.AlignHCenter
                wrapMode: Text.Wrap
                style: "headlineSm"
                color: Colors.on.surface
                text: Coral.folder !== "" ? I18n.tr("What should we do in %1?", composer.folderName) : I18n.tr("What can I help with?")
                Accessible.role: Accessible.Heading
            }
        }

        CoralComposer {
            id: composer
            x: (parent.width - width) / 2
            width: main.column
            y: place.value
            // Down at the bottom, or a little over the middle for a new session.
            Spring {
                id: place
                spec: Motion.spatialDefault
                target: main.empty ? Math.round((main.height - composer.height) * 0.5) : main.height - composer.height - Tokens.space2
            }
            // The window's size isn't motion.
            Connections {
                target: main
                function onHeightChanged() {
                    if (main.height > 0)
                        place.jump(place.target);
                }
            }
            onHeightChanged: if (!main.empty) place.jump(place.target)
            onAttachRequested: root.attachFiles()
            onMenu: (model, item, side) => root.showMenu(model, item, side)
            onModelMenu: item => root.toggleModels(item)
        }

        // Files over the window
        Rectangle {
            anchors.fill: parent
            anchors.margins: Tokens.space4
            visible: drop.containsDrag
            radius: Tokens.radiusXl
            color: Qt.alpha(Colors.primaryContainer, Tokens.scrimLightOpacity)
            border.width: 2
            border.color: Colors.primary
            Column {
                anchors.centerIn: parent
                spacing: Tokens.space2
                Icon {
                    anchors.horizontalCenter: parent.horizontalCenter
                    name: "upload_file"
                    size: Tokens.iconMd
                    color: Colors.on.primaryContainer
                }
                StyledText {
                    style: "tileLabel"
                    color: Colors.on.primaryContainer
                    text: I18n.tr("Drop to attach")
                }
            }
        }
    }
    // The last thing done is over and the next hasn't begun.
    readonly property bool betweenSteps: {
        const m = Coral.messages[Coral.messages.length - 1];
        return m?.role === "tool" ? m.state !== "running" && m.state !== "asking" : m?.role === "user";
    }

    // ── the side pane ───────────────────────────────────────────
    Spring {
        id: paneShown
        readonly property bool wanted: root.onChat && root.workspace.pane && Coral.agentAvailable
        // As wide as asked, less when the conversation needs the room; when even its narrowest
        // doesn't leave enough, it goes over the conversation.
        readonly property real room: root.contentItem.width
        readonly property bool over: room - Tokens.coralPaneMin < Tokens.coralMainMin
        readonly property real asked: Math.max(Tokens.coralPaneMin, root.workspace.paneWidth > 0 ? root.workspace.paneWidth * Tokens.zoom : Tokens.coralPaneWidth)
        readonly property real full: over ? Math.min(asked, room) : Math.min(asked, room - Tokens.coralMainMin)
        spec: Motion.spatialDefault
        target: wanted ? full : 0
    }
    CoralPane {
        id: pane
        z: 3
        visible: paneShown.value > 1
        x: root.contentItem.width - paneShown.value
        width: paneShown.full
        height: root.contentItem.height
        closable: paneShown.over
        onCloseRequested: Config.options.coral.workspace.pane = false
        onMention: path => composer.insert(/\s/.test(path) ? "@\"" + path + "\"" : "@" + path)
        onMenu: (model, item, side) => root.showMenu(model, item, side)

        // Its edge, to drag.
        MouseArea {
            width: Tokens.space2
            x: -width / 2
            height: parent.height
            cursorShape: Qt.SplitHCursor
            property real from: 0
            property real was: 0
            onPressed: mouse => {
                from = mapToItem(root.contentItem, mouse.x, 0).x;
                was = pane.width;
            }
            onPositionChanged: mouse => {
                if (!pressed)
                    return;
                const w = Math.max(Tokens.coralPaneMin, Math.min(root.contentItem.width - Tokens.coralMainMin, was + from - mapToItem(root.contentItem, mouse.x, 0).x));
                Config.options.coral.workspace.paneWidth = Math.round(w / Tokens.zoom);
                paneShown.jump(paneShown.target);
            }
            onDoubleClicked: Config.options.coral.workspace.paneWidth = 0
        }
    }

    // ── menus ───────────────────────────────────────────────────
    // One for all of them: over the window, by the button that opened it.
    ContextMenuPopup {
        id: popup
        parent: root.contentItem.parent
        anchors.fill: parent
        z: 100
        dense: true
        property var from: null
        property bool models: false
        Accessible.name: I18n.tr("Menu")
        onDismissed: {
            models = false;
            if (from === null || root.onChat)
                composer.focusField();
            else
                from.forceActiveFocus();
        }
    }
    function showMenu(model, item, side) {
        if (popup.open && popup.from === item)
            return popup.hide();
        popup.from = item;
        popup.models = false;
        // Its edge meets the button's, on the side with room.
        popup.show(model, { beside: item, side: side, align: item.mapToItem(head, 0, 0).x < head.width / 2 ? "start" : "end" });
    }
    // The models: the chosen one checked, kept live while the list loads.
    function toggleModels(item) {
        if (popup.open && popup.models)
            return popup.hide();
        Coral.refreshModels();
        CoralEngine.refresh();
        CoralEngine.refreshModelSettings();
        showMenu(modelChoices(), item, "above");
        popup.models = true;
    }
    Connections {
        target: Coral
        function onModelsChanged() {
            root.updateModels();
        }
    }
    Connections {
        target: CoralEngine
        function onModelSettingsChanged() {
            root.updateModels();
        }
    }
    function updateModels() {
        if (popup.open && popup.models)
            popup.model = modelChoices();
    }
    function modelChoices() {
        const chosen = Coral.chatModel || "";
        const name = id => CoralEngine.catalog.find(m => m.key === id)?.name ?? id;
        const rows = [{ text: I18n.tr("Default · %1", name(Coral.target?.model && Coral.target.model !== "default" ? Coral.target.model : CoralEngine.engine.model || I18n.tr("the last one used"))), checked: chosen === "" ? true : undefined, run: () => Coral.setModel("") }]
            .concat(Coral.models.map(m => ({ text: name(m), checked: chosen === m ? true : undefined, run: () => Coral.setModel(m) })));
        if (Coral.models.length === 0)
            rows.push({ text: I18n.tr("Looking for models…"), enabled: false });
        // The model's own settings (Coral's daemon only).
        const key = Coral.currentModel;
        if (Coral.options?.chat !== "coral")
            return [rows];
        const own = CoralEngine.modelSettings[key] ?? {};
        const extra = [];
        if (key !== "" && !key.includes("/"))
            extra.push({ icon: "psychology", text: I18n.tr("Thinking"), checked: own.think ?? true, run: () => CoralEngine.setModelSettings(key, { think: !(own.think ?? true) }) });
        if (key.includes("/"))
            extra.push({ segmented: { label: I18n.tr("Thinking"), options: [{ value: "", label: I18n.tr("Default") }, { value: "low", label: I18n.tr("Low") }, { value: "medium", label: I18n.tr("Medium") }, { value: "high", label: I18n.tr("High") }],
                current: own.effort ?? "", select: v => CoralEngine.setModelSettings(key, { effort: v === "" ? null : v }) } });
        if (key !== "")
            extra.push({ icon: "tune", text: I18n.tr("Model settings…"), run: () => Coral.openModelSettings(key) });
        extra.push({ icon: "deployed_code", text: I18n.tr("Get more models…"), run: () => Coral.appPage = "models" });
        return [rows, extra];
    }

    // ── a picture, fullscreen ───────────────────────────────────
    function view(paths, at) {
        viewer.paths = paths;
        viewer.at = at;
        viewer.active = true;
    }
    LazyLoader {
        id: viewer
        property var paths: []
        property int at: 0
        active: false
        CoralViewer {
            screen: root.screen
            paths: viewer.paths
            at: viewer.at
            onLeave: viewer.active = false
        }
    }
}
