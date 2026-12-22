import QtQuick
import qs.theme
import qs.services
import qs.components

// The Coral app (SURFACES.md → Coral → App; apps/Window): every conversation, with the
// model, files and tools a chat needs, on the window Reef's apps share (AppWindow). The
// sidebar: Search conversations (titles and messages), New conversation, then the
// conversations as AppNavRow groups under Today / Yesterday / Previous 7 days / Older
// (chat_bubble icons, primary for today and secondary before), the current one a
// secondary-container pill; double-click (or F2) renames, the bin asks once more. The
// conversation on surface-container-low, its column at most coral-app-column wide: a
// header (the title in settings-title, the model menu and where it runs), the messages
// (CoralMessage) or, empty, Coral's mark and a few starting points, and the composer
// (CoralComposer). Files can be dropped anywhere on the window. Ctrl+N starts a new
// conversation, Ctrl+1…9 open the first nine; Escape closes the model menu, clears the
// search, goes back from Workflows & models to Images or stops a reply. It shares its conversations with the Island's Coral tab and
// voice mode.
//
// Above the conversations, Models and Dashboard (apps/CoralFramework) open Coral's engine:
// the catalog with what fits this computer, and how the loaded model runs (CoralModels,
// CoralDashboard, both on services/CoralEngine), and Images (apps/CoralImages: CoralImagesPage
// on services/CoralImages, with its Workflows & models). Coral.appPage says which page shows.
AppWindow {
    id: root

    title: "Coral"
    // A tiling window like any app (hypr rules.lua no longer floats it).
    tiled: true
    designWidth: Tokens.coralAppWidth
    designHeight: Tokens.coralAppHeight
    minimumContentWidth: Tokens.coralAppColumn / 2
    searchPlaceholder: I18n.tr("Search conversations")
    actionText: I18n.tr("New conversation")
    actionIcon: "edit_square"
    closeLabel: I18n.tr("Close Coral")

    onClosed: Coral.appOpen = false
    onCloseRequested: Coral.appOpen = false
    onActionTriggered: {
        Coral.appPage = "chat";
        Coral.newChat();
        composer.focusField();
    }
    onPageRequested: index => {
        const chats = groups.flatMap(g => g.chats);
        if (index < chats.length) {
            Coral.appPage = "chat";
            Coral.openChat(chats[index].id);
        }
    }
    Component.onCompleted: {
        Coral.watching(true);
        if (Coral.models.length === 0)
            Coral.refreshModels();
        Qt.callLater(() => composer.focusField());
    }
    Component.onDestruction: Coral.watching(false)

    readonly property bool menuOpen: modelMenu.open

    // Conversations by when they were last used, filtered by the search.
    readonly property var groups: {
        const q = searchText.trim().toLowerCase();
        const day = 86400000;
        const today = new Date(Time.now.getFullYear(), Time.now.getMonth(), Time.now.getDate()).getTime();
        const spans = [[I18n.tr("Today"), today], [I18n.tr("Yesterday"), today - day], [I18n.tr("Previous 7 days"), today - 7 * day], [I18n.tr("Older"), -Infinity]];
        const out = [];
        for (const c of Coral.chats) {
            if (q !== "" && !c.title.toLowerCase().includes(q) && !(c.messages ?? []).some(m => (m.text ?? "").toLowerCase().includes(q)))
                continue;
            const g = spans.find(s => (c.updated ?? 0) >= s[1])[0];
            if (out.length === 0 || out[out.length - 1].header !== g)
                out.push({ header: g, chats: [] });
            out[out.length - 1].chats.push(c);
        }
        return out;
    }

    // Attachments come from the portal's picker (Nautilus).
    function attachFiles() {
        FilePicker.open({ title: I18n.tr("Attach to the conversation"), multiple: true }, paths => Coral.attach(paths));
    }

    Shortcut {
        sequence: "Ctrl+N"
        onActivated: root.actionTriggered()
    }
    Shortcut {
        sequence: "Escape"
        onActivated: {
            if (root.menuOpen)
                modelMenu.hide();
            else if (Coral.appPage === "workflows")
                Coral.appPage = "images";
            else if (root.searchText !== "")
                root.searchText = "";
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
    navItems: [
        Column {
            width: parent.width
            spacing: Tokens.spaceHalf
            bottomPadding: Tokens.space2
            Repeater {
                model: [{ page: "models", icon: "deployed_code", tint: "primary", text: I18n.tr("Models"),
                        trail: CoralEngine.installedCount > 0 ? String(CoralEngine.installedCount) : "" },
                    { page: "images", icon: "image", tint: "tertiary", text: I18n.tr("Images"),
                        trail: CoralImages.gallery.length > 0 ? String(CoralImages.gallery.length) : "" },
                    { page: "dashboard", icon: "monitoring", tint: "tertiary", text: I18n.tr("Dashboard"),
                        trail: CoralEngine.decode > 0 ? I18n.tr("%1 tok/s", Math.round(CoralEngine.decode)) : "" }].filter(r => r.page !== "images" || CoralImages.enabled)
                AppNavRow {
                    required property var modelData
                    required property int index
                    icon: modelData.icon
                    tint: modelData.tint
                    text: modelData.text
                    first: index === 0
                    last: index === (CoralImages.enabled ? 2 : 1)
                    current: Coral.appPage === modelData.page || (modelData.page === "images" && Coral.appPage === "workflows")
                    onClicked: Coral.appPage = modelData.page
                    StyledText {
                        anchors.verticalCenter: parent?.verticalCenter
                        visible: !root.folded && text !== ""
                        style: "labelLg"
                        color: Colors.on.surfaceVariant
                        text: modelData.trail
                    }
                }
            }
        },
        StyledText {
            visible: root.groups.length === 0
            leftPadding: Tokens.space3_5
            topPadding: Tokens.space2
            style: "bodyMd"
            color: Colors.on.surfaceVariant
            text: root.searchText !== "" ? I18n.tr("No conversations match") : I18n.tr("No conversations yet")
        },
        Repeater {
            model: root.groups

            Column {
                id: group
                required property var modelData
                required property int index
                width: parent.width
                spacing: Tokens.spaceHalf
                Accessible.role: Accessible.Grouping
                Accessible.name: modelData.header

                StyledText {
                    visible: !root.folded
                    topPadding: group.index > 0 ? Tokens.space3 : Tokens.space1
                    bottomPadding: Tokens.space1
                    leftPadding: Tokens.space3
                    style: "settingsSection"
                    color: Colors.on.surfaceVariant
                    text: group.modelData.header
                    Accessible.role: Accessible.Heading
                }

                Repeater {
                    model: group.modelData.chats

                    AppNavRow {
                        id: rowItem
                        required property var modelData
                        required property int index
                        readonly property var chat: modelData
                        property bool renaming: false
                        property bool confirming: false

                        icon: "chat_bubble"
                        tint: group.modelData.header === "Today" ? "primary" : "secondary"
                        text: chat.title
                        first: index === 0
                        last: index === group.modelData.chats.length - 1
                        current: Coral.appPage === "chat" && chat.id === Coral.chatId
                        showLabel: !root.folded && !renaming
                        onClicked: {
                            Coral.appPage = "chat";
                            Coral.openChat(chat.id);
                        }
                        onDoubleClicked: startRename()
                        Accessible.role: Accessible.ListItem
                        Keys.onDeletePressed: confirming ? Coral.deleteChat(chat.id) : (confirming = true)
                        Keys.onPressed: event => {
                            if (event.key === Qt.Key_F2) {
                                rowItem.startRename();
                                event.accepted = true;
                            }
                        }

                        function startRename() {
                            nameField.text = chat.title;
                            renaming = true;
                            nameField.forceActiveFocus();
                            nameField.selectAll();
                        }

                        Timer {
                            running: rowItem.confirming
                            interval: 3000
                            onTriggered: rowItem.confirming = false
                        }

                        // At the row's end, on hover: the bin, then "Delete for good".
                        CoralToolButton {
                            anchors.verticalCenter: parent?.verticalCenter
                            visible: (rowItem.hovered || rowItem.confirming) && !rowItem.renaming
                            icon: rowItem.confirming ? "delete_forever" : "delete"
                            label: rowItem.confirming ? I18n.tr("Delete for good") : I18n.tr("Delete the conversation")
                            color: rowItem.confirming ? Colors.error : Colors.on.surfaceVariant
                            onClicked: rowItem.confirming ? Coral.deleteChat(rowItem.chat.id) : (rowItem.confirming = true)
                        }

                        // Renaming: a field where the title was.
                        TextInput {
                            TypingSounds {}
                            id: nameField
                            parent: rowItem
                            visible: rowItem.renaming
                            x: (rowItem.height - Tokens.settingsNavIcon) / 2 + Tokens.settingsNavIcon + Tokens.space3
                            anchors.verticalCenter: parent.verticalCenter
                            width: rowItem.width - x - Tokens.space3_5
                            clip: true
                            font: Type.font("segmentLabel", undefined, root.textScale)
                            color: Colors.on.surface
                            selectionColor: Colors.primaryContainer
                            selectedTextColor: Colors.on.primaryContainer
                            Accessible.role: Accessible.EditableText
                            Accessible.name: I18n.tr("Rename the conversation")
                            onAccepted: {
                                Coral.renameChat(rowItem.chat.id, text);
                                rowItem.renaming = false;
                            }
                            onActiveFocusChanged: if (!activeFocus) rowItem.renaming = false
                            Keys.onEscapePressed: rowItem.renaming = false
                        }
                    }
                }
            }
        }
    ]

    // ── the conversation ────────────────────────────────────────
    Loader {
        anchors.fill: parent
        active: Coral.appPage === "models"
        visible: active
        sourceComponent: CoralModels {}
    }
    Loader {
        anchors.fill: parent
        active: Coral.appPage === "dashboard"
        visible: active
        sourceComponent: CoralDashboard {
            onModelsRequested: Coral.appPage = "models"
        }
    }

    // Images and Workflows & models (apps/CoralImages).
    Loader {
        anchors.fill: parent
        active: (Coral.appPage === "images" || Coral.appPage === "workflows") && CoralImages.enabled
        visible: active
        sourceComponent: CoralImagesPage {
            mode: Coral.appPage
        }
    }

    // A model's settings (the chat's model menu → Model settings…).
    Loader {
        anchors.fill: parent
        active: Coral.appPage === "modelSettings" && Coral.settingsModel !== ""
        visible: active
        sourceComponent: Flickable {
            id: settingsPage
            contentHeight: settingsCol.implicitHeight + Tokens.space8
            clip: true
            boundsBehavior: Flickable.StopAtBounds
            Component.onCompleted: CoralEngine.watch(true)
            Component.onDestruction: CoralEngine.watch(false)
            Column {
                id: settingsCol
                x: Tokens.appPagePadding
                y: Tokens.space4
                width: settingsPage.width - Tokens.appPagePadding * 2
                spacing: Tokens.space1
                StyledText {
                    style: "settingsTitle"
                    color: Colors.on.surface
                    text: I18n.tr("Model settings")
                    Accessible.role: Accessible.Heading
                }
                StyledText {
                    width: parent.width
                    elide: Text.ElideRight
                    style: "bodyMd"
                    color: Colors.on.surfaceVariant
                    readonly property var entry: CoralEngine.catalog.find(m => m.key === Coral.settingsModel)
                    text: Coral.settingsModel.includes("/") ? I18n.tr("%1 · a cloud model", Coral.settingsModel)
                        : I18n.tr("%1 · on this computer", entry?.name ?? Coral.settingsModel)
                }
                Item {
                    width: 1
                    height: Tokens.space3
                }
                CoralModelSettings {
                    width: parent.width
                    modelKey: Coral.settingsModel
                }
                StyledText {
                    width: parent.width
                    visible: Coral.settingsModel.includes("/")
                    topPadding: Tokens.space3
                    wrapMode: Text.Wrap
                    style: "bodyMd"
                    color: Colors.on.surfaceVariant
                    text: I18n.tr("Context and memory belong to the service; only models on this computer have them.")
                }
            }
        }
    }

    Item {
        id: main
        anchors.fill: parent
        visible: Coral.appPage === "chat"

        // Header: title, model, where it runs.
        Item {
            id: header
            width: parent.width
            height: Tokens.settingsNavRow + Tokens.space4 * 2

            StyledText {
                x: Tokens.appPagePadding
                anchors.verticalCenter: parent.verticalCenter
                width: modelButton.x - x - Tokens.space3
                elide: Text.ElideRight
                style: "settingsTitle"
                color: Colors.on.surface
                text: Coral.chat?.title ?? I18n.tr("New conversation")
                Accessible.role: Accessible.Heading
            }

            Item {
                id: modelButton
                // Clear of the window's close button.
                anchors.right: parent.right
                anchors.rightMargin: Tokens.settingsClose + Tokens.space3 * 2
                anchors.verticalCenter: parent.verticalCenter
                width: modelRow.implicitWidth + Tokens.space4 * 2
                height: Tokens.appTool
                activeFocusOnTab: true
                Accessible.role: Accessible.ButtonMenu
                Accessible.name: I18n.tr("Model: %1", Coral.model || I18n.tr("default"))
                Keys.onReturnPressed: root.toggleMenu()
                Keys.onSpacePressed: root.toggleMenu()
                Rectangle {
                    anchors.fill: parent
                    radius: Tokens.pill(height)
                    color: root.menuOpen ? Colors.secondaryContainer : Colors.surfaceContainerHigh
                    border.width: modelButton.activeFocus ? 2 : 0
                    border.color: Colors.primary
                    Rectangle {
                        anchors.fill: parent
                        radius: parent.radius
                        color: Colors.on.surface
                        opacity: modelMouse.pressed ? Tokens.statePressedOpacity : modelMouse.containsMouse ? Tokens.stateHoverOpacity : 0
                    }
                }
                Row {
                    id: modelRow
                    anchors.centerIn: parent
                    spacing: Tokens.space2
                    StyledText {
                        anchors.verticalCenter: parent.verticalCenter
                        width: Math.min(implicitWidth, Tokens.coralMenuWidth - Tokens.space8)
                        elide: Text.ElideMiddle
                        style: "monoSm"
                        color: Colors.on.surface
                        text: (Coral.model || I18n.tr("Default model")) + " · " + Coral.place
                    }
                    Icon {
                        anchors.verticalCenter: parent.verticalCenter
                        name: root.menuOpen ? "expand_less" : "expand_more"
                        size: Tokens.iconSm
                        color: Colors.on.surfaceVariant
                    }
                }
                MouseArea {
                    id: modelMouse
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: root.toggleMenu()
                }
            }
        }

        // Messages
        ListView {
            id: messages
            anchors.top: header.bottom
            anchors.bottom: composer.top
            anchors.bottomMargin: Tokens.space3
            width: parent.width
            visible: Coral.messages.length > 0
            clip: true
            spacing: Tokens.space5
            boundsBehavior: Flickable.StopAtBounds
            model: Coral.messages.length
            // Follow a reply as it streams, unless scrolled up to read.
            property bool atEnd: true
            onMovementEnded: atEnd = contentY + height >= contentHeight - Tokens.space8
            onContentHeightChanged: if (atEnd) positionViewAtEnd()
            onCountChanged: {
                atEnd = true;
                Qt.callLater(positionViewAtEnd);
            }
            header: Item {
                width: 1
                height: Tokens.space2
            }
            footer: Item {
                width: 1
                height: Tokens.space4
            }
            delegate: Loader {
                id: slot
                required property int index
                readonly property bool step: Coral.messages[index]?.role === "tool"
                width: messages.width
                height: item?.implicitHeight ?? 0
                sourceComponent: step ? stepRow : messageRow
            }
        }

        Component {
            id: messageRow
            Item {
                implicitHeight: message.implicitHeight
                CoralMessage {
                    id: message
                    index: parent.parent.index
                    anchors.horizontalCenter: parent.horizontalCenter
                    width: Math.min(messages.width - Tokens.space6 * 2, Tokens.coralAppColumn)
                }
            }
        }
        Component {
            id: stepRow
            Item {
                implicitHeight: stepItem.implicitHeight
                CoralStep {
                    id: stepItem
                    index: parent.parent.index
                    anchors.horizontalCenter: parent.horizontalCenter
                    width: Math.min(messages.width - Tokens.space6 * 2, Tokens.coralAppColumn)
                }
            }
        }

        // Empty: Coral's mark and a few starting points.
        Column {
            anchors.horizontalCenter: parent.horizontalCenter
            anchors.verticalCenter: parent.verticalCenter
            anchors.verticalCenterOffset: -composer.height / 2
            visible: Coral.messages.length === 0
            spacing: Tokens.space5
            width: Math.min(parent.width - Tokens.space6 * 2, Tokens.coralAppColumn)

            Rectangle {
                anchors.horizontalCenter: parent.horizontalCenter
                width: Tokens.coralOrbCore
                height: width
                radius: Tokens.pill(width)
                color: Colors.primaryContainer
                ShapeItem {
                    anchors.centerIn: parent
                    width: Tokens.coralOrbMark
                    height: width
                    radii: Shapes.sample("cookie6", width, height)
                    color: Colors.primary
                }
            }
            StyledText {
                anchors.horizontalCenter: parent.horizontalCenter
                style: "headlineSm"
                rond: 100
                color: Colors.on.surface
                text: I18n.tr("What can I help with?")
                Accessible.role: Accessible.Heading
            }
            Flow {
                width: parent.width
                spacing: Tokens.space2
                layoutDirection: Qt.LeftToRight
                Repeater {
                    model: [
                        { label: I18n.tr("What can you do in Reef?"), ask: I18n.tr("What can you do for me in Reef?") },
                        { label: I18n.tr("Plan my day"), ask: I18n.tr("Help me plan my day. Ask me what I have on first.") },
                        { label: I18n.tr("Write a shell script"), ask: I18n.tr("Write a bash script that ") },
                        { label: I18n.tr("Explain a file"), attach: true }
                    ]
                    PillButton {
                        required property var modelData
                        text: modelData.label
                        onClicked: {
                            if (modelData.attach)
                                root.attachFiles();
                            else if (modelData.ask.endsWith(" "))
                                composer.prefill(modelData.ask);
                            else
                                Coral.ask(modelData.ask);
                        }
                    }
                }
            }
        }

        CoralComposer {
            id: composer
            anchors.horizontalCenter: parent.horizontalCenter
            anchors.bottom: parent.bottom
            anchors.bottomMargin: Tokens.space5
            width: Math.min(parent.width - Tokens.space6 * 2, Tokens.coralAppColumn)
            onAttachRequested: root.attachFiles()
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
                    size: Tokens.iconLg
                    color: Colors.on.primaryContainer
                }
                StyledText {
                    style: "titleMd"
                    color: Colors.on.primaryContainer
                    text: I18n.tr("Drop to attach")
                }
            }
        }

        // The model menu: a context menu in choice mode under its button (the chosen model
        // checked), kept live while the list of models loads.
        ContextMenuPopup {
            id: modelMenu
            anchors.fill: parent
            z: 100
            Accessible.name: I18n.tr("Models")
            onDismissed: modelButton.forceActiveFocus()
        }
        Connections {
            target: Coral
            function onModelsChanged() {
                if (modelMenu.open)
                    modelMenu.model = root.modelChoices();
            }
        }
        Connections {
            target: CoralEngine
            function onModelSettingsChanged() {
                if (modelMenu.open)
                    modelMenu.model = root.modelChoices();
            }
            function onEngineChanged() {
                if (modelMenu.open)
                    modelMenu.model = root.modelChoices();
            }
        }
    }

    function modelChoices() {
        const chosen = Coral.chatModel || "";
        const rows = [{ text: I18n.tr("Default · %1", Coral.target?.model || I18n.tr("the endpoint's first model")), checked: chosen === "" ? true : undefined, run: () => Coral.setModel("") }]
            .concat(Coral.models.map(m => ({ text: m, checked: chosen === m ? true : undefined, run: () => Coral.setModel(m) })));
        if (Coral.models.length === 0)
            rows.push({ text: I18n.tr("Looking for models…"), enabled: false });
        // The model's own settings (Coral's daemon only).
        const key = Coral.currentModel;
        if (Coral.options?.chat !== "coral" || key === "")
            return [rows];
        const own = CoralEngine.modelSettings[key] ?? {};
        const extra = [];
        if (!key.includes("/"))
            extra.push({ icon: "psychology", text: I18n.tr("Thinking"), checked: own.think ?? true, run: () => CoralEngine.setModelSettings(key, { think: !(own.think ?? true) }) });
        extra.push({ icon: "tune", text: I18n.tr("Model settings…"), run: () => Coral.openModelSettings(key) });
        return [rows, extra];
    }
    function toggleMenu() {
        if (modelMenu.open) {
            modelMenu.hide();
            return;
        }
        Coral.refreshModels();
        CoralEngine.refresh();
        CoralEngine.refreshModelSettings();
        modelMenu.show(modelChoices(), { beside: modelButton, side: "below" });
    }
}
