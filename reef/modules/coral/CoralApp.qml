import QtQuick
import Quickshell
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
// search or stops a reply. It shares its conversations with the Island's Coral tab and
// voice mode.
AppWindow {
    id: root

    title: "Coral"
    designWidth: Tokens.coralAppWidth
    designHeight: Tokens.coralAppHeight
    minimumContentWidth: Tokens.coralAppColumn / 2
    searchPlaceholder: "Search conversations"
    actionText: "New conversation"
    actionIcon: "edit_square"
    closeLabel: "Close Coral"

    onClosed: Coral.appOpen = false
    onCloseRequested: Coral.appOpen = false
    onActionTriggered: {
        Coral.newChat();
        composer.focusField();
    }
    onPageRequested: index => {
        const chats = groups.flatMap(g => g.chats);
        if (index < chats.length)
            Coral.openChat(chats[index].id);
    }
    Component.onCompleted: {
        Coral.watching(true);
        if (Coral.models.length === 0)
            Coral.refreshModels();
        Qt.callLater(() => composer.focusField());
    }
    Component.onDestruction: Coral.watching(false)

    property bool menuOpen: false

    // Conversations by when they were last used, filtered by the search.
    readonly property var groups: {
        const q = searchText.trim().toLowerCase();
        const day = 86400000;
        const today = new Date(Time.now.getFullYear(), Time.now.getMonth(), Time.now.getDate()).getTime();
        const spans = [["Today", today], ["Yesterday", today - day], ["Previous 7 days", today - 7 * day], ["Older", -Infinity]];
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
        FilePicker.open({ title: "Attach to the conversation", multiple: true }, paths => Coral.attach(paths));
    }

    Shortcut {
        sequence: "Ctrl+N"
        onActivated: root.actionTriggered()
    }
    Shortcut {
        sequence: "Escape"
        onActivated: {
            if (root.menuOpen)
                root.menuOpen = false;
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
        StyledText {
            visible: root.groups.length === 0
            leftPadding: Tokens.space3_5
            topPadding: Tokens.space2
            style: "bodyMd"
            color: Colors.on.surfaceVariant
            text: root.searchText !== "" ? "No conversations match" : "No conversations yet"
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
                        current: chat.id === Coral.chatId
                        showLabel: !root.folded && !renaming
                        onClicked: Coral.openChat(chat.id)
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
                            label: rowItem.confirming ? "Delete for good" : "Delete the conversation"
                            color: rowItem.confirming ? Colors.error : Colors.on.surfaceVariant
                            onClicked: rowItem.confirming ? Coral.deleteChat(rowItem.chat.id) : (rowItem.confirming = true)
                        }

                        // Renaming: a field where the title was.
                        TextInput {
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
                            Accessible.name: "Rename the conversation"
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
    Item {
        id: main
        anchors.fill: parent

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
                text: Coral.chat?.title ?? "New conversation"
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
                Accessible.name: "Model: " + (Coral.model || "default")
                Keys.onReturnPressed: root.toggleMenu()
                Keys.onSpacePressed: root.toggleMenu()
                Rectangle {
                    anchors.fill: parent
                    radius: height / 2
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
                        text: (Coral.model || "Default model") + " · " + Coral.place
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
            delegate: Item {
                required property int index
                width: messages.width
                height: message.implicitHeight
                CoralMessage {
                    id: message
                    index: parent.index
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
                radius: width / 2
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
                text: "What can I help with?"
                Accessible.role: Accessible.Heading
            }
            Flow {
                width: parent.width
                spacing: Tokens.space2
                layoutDirection: Qt.LeftToRight
                Repeater {
                    model: [
                        { label: "What can you do in Reef?", ask: "What can you do for me in Reef?" },
                        { label: "Plan my day", ask: "Help me plan my day. Ask me what I have on first." },
                        { label: "Write a shell script", ask: "Write a bash script that " },
                        { label: "Explain a file", attach: true }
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
                    text: "Drop to attach"
                }
            }
        }

        // The model menu
        MouseArea {
            anchors.fill: parent
            visible: root.menuOpen
            onClicked: root.menuOpen = false
        }
        Rectangle {
            id: menu
            visible: root.menuOpen
            anchors.right: parent.right
            anchors.rightMargin: Tokens.settingsClose + Tokens.space3 * 2
            y: header.height - Tokens.space2
            width: Tokens.coralMenuWidth
            height: Math.min(menuColumn.implicitHeight + Tokens.space2 * 2, main.height - y - Tokens.space6)
            radius: Tokens.radiusLg
            color: Colors.surfaceContainerHigh
            Accessible.role: Accessible.PopupMenu
            Accessible.name: "Models"

            Flickable {
                anchors.fill: parent
                anchors.margins: Tokens.space2
                contentHeight: menuColumn.implicitHeight
                clip: true
                boundsBehavior: Flickable.StopAtBounds
                Column {
                    id: menuColumn
                    width: parent.width
                    spacing: Tokens.spaceHalf
                    Repeater {
                        model: [""].concat(Coral.models)
                        ListRow {
                            required property var modelData
                            width: menuColumn.width
                            icon: (Coral.chatModel || "") === modelData ? "check" : ""
                            title: modelData === "" ? "Default" : modelData
                            subtitle: modelData === "" ? (Coral.target?.model || "The endpoint's first model") : ""
                            onClicked: {
                                Coral.setModel(modelData);
                                root.menuOpen = false;
                            }
                        }
                    }
                    StyledText {
                        visible: Coral.models.length === 0
                        leftPadding: Tokens.space3
                        style: "bodySm"
                        color: Colors.on.surfaceVariant
                        text: "Looking for models…"
                    }
                }
            }
        }
    }

    function toggleMenu() {
        menuOpen = !menuOpen;
        if (menuOpen)
            Coral.refreshModels();
    }
}
