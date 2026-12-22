import QtQuick
import Quickshell
import qs.theme
import qs.services
import qs.components

// The Coral app's sidebar (coral-side-width), quiet and in three parts:
//   the top       Coral's mark and name, New session, Search (a field once it's pressed), Images, Extensions, Scheduled
//   the middle    conversations by project: a folder's name (a press folds it; on hover, a new
//                 session there), its conversations under it, and Chats for the ones without a
//                 folder. A dot says one is working (primary, breathing), waits for you (tertiary) or
//                 has a reply you haven't seen (primary). Double-click or F2 renames, right-click for
//                 the rest, Delete twice deletes
//   the bottom    Models, with what's loaded, Dashboard and Settings
// In a narrow window it folds to a rail of icons.
Item {
    id: root

    property bool folded: false
    signal newRequested(string folder)
    signal menu(var model, var item, real x, real y)

    property string query: ""
    property bool searching: false
    readonly property var workspace: Config.options.coral.workspace
    function search() {
        searching = true;
        field.forceActiveFocus();
        field.selectAll();
    }
    function closeSearch() {
        searching = false;
        query = "";
        field.text = "";
    }
    // Projects with the conversations that match.
    readonly property var projects: {
        const q = query.trim().toLowerCase();
        if (q === "")
            return Coral.projects;
        return Coral.projects.map(p => Object.assign({}, p, { chats: p.chats.filter(c => c.title.toLowerCase().includes(q) || p.name.toLowerCase().includes(q)
            || (c.messages ?? []).some(m => (m.text ?? "").toLowerCase().includes(q))) })).filter(p => p.chats.length > 0);
    }
    readonly property var shownChats: projects.filter(p => !closed(p)).reduce((a, p) => a.concat(p.chats), [])
    function closed(p) {
        return query === "" && workspace.closed.includes(p.folder || "-");
    }
    function fold(p) {
        const key = p.folder || "-", had = workspace.closed;
        Config.options.coral.workspace.closed = had.includes(key) ? had.filter(k => k !== key) : had.concat([key]);
    }

    component PageRow: CoralRow {
        property string page: ""
        folded: root.folded
        current: Coral.appPage === page
        onClicked: Coral.appPage = page
    }

    Column {
        id: top
        x: Tokens.space2
        y: Tokens.space2
        width: parent.width - Tokens.space2 * 2
        spacing: Tokens.spaceHalf

        // Coral's mark and name; the mark alone on the rail.
        Item {
            width: parent.width
            height: Tokens.coralSideRow
            Accessible.role: Accessible.Heading
            Accessible.name: "Coral"
            CoralMark {
                id: mark
                // Its middle is over the icons'.
                x: root.folded ? (parent.width - width) / 2 : Tokens.space2 + (Tokens.iconXs - width) / 2
                anchors.verticalCenter: parent.verticalCenter
                size: Tokens.iconMd
                busy: CoralAgent.running
            }
            StyledText {
                visible: !root.folded
                x: Tokens.space2 * 2 + Tokens.iconXs
                anchors.verticalCenter: parent.verticalCenter
                style: "titleMdEmphasized"
                color: Colors.on.surface
                text: "Coral"
                Accessible.ignored: true
            }
        }
        CoralRow {
            folded: root.folded
            icon: "edit_square"
            text: I18n.tr("New session")
            onClicked: root.newRequested(Coral.folder)
        }
        CoralRow {
            id: searchRow
            folded: root.folded
            icon: "search"
            text: I18n.tr("Search")
            showLabel: !root.searching
            onClicked: root.search()
            TextInput {
                TypingSounds {}
                id: field
                parent: searchRow
                visible: root.searching && !root.folded
                x: Tokens.space2 * 2 + Tokens.iconXs
                anchors.verticalCenter: parent.verticalCenter
                width: parent.width - x - Tokens.space2
                clip: true
                font: Type.font("rowLabel")
                color: Colors.on.surface
                selectionColor: Colors.primaryContainer
                selectedTextColor: Colors.on.primaryContainer
                Accessible.role: Accessible.EditableText
                Accessible.name: I18n.tr("Search conversations")
                onTextEdited: root.query = text
                Keys.onEscapePressed: root.closeSearch()
                Keys.onReturnPressed: {
                    const c = root.shownChats[0];
                    if (c) {
                        Coral.appPage = "chat";
                        Coral.openChat(c.id);
                    }
                }
                onActiveFocusChanged: if (!activeFocus && text === "") root.searching = false
            }
        }
        PageRow {
            visible: CoralImages.enabled
            page: "images"
            icon: "image"
            text: I18n.tr("Images")
            current: Coral.appPage === "images" || Coral.appPage === "workflows"
        }
        PageRow {
            page: "extras"
            icon: "extension"
            text: I18n.tr("Extensions")
        }
        PageRow {
            page: "jobs"
            icon: "schedule"
            text: I18n.tr("Scheduled")
        }
    }

    Flickable {
        id: list
        visible: !root.folded
        anchors.top: top.bottom
        anchors.topMargin: Tokens.space2
        anchors.bottom: bottom.top
        anchors.bottomMargin: Tokens.space2
        width: parent.width
        contentHeight: sessions.implicitHeight
        boundsBehavior: Flickable.StopAtBounds
        clip: true

        Column {
            id: sessions
            x: Tokens.space2
            width: parent.width - Tokens.space2 * 2

            StyledText {
                visible: root.projects.length === 0
                x: Tokens.space2
                topPadding: Tokens.space3
                style: "bodySm"
                color: Colors.on.surfaceVariant
                text: root.query !== "" ? I18n.tr("No conversations match") : I18n.tr("No conversations yet")
            }
            Repeater {
                model: root.projects.length
                Column {
                    id: project
                    required property int index
                    readonly property var p: root.projects[index] ?? ({ folder: "", name: "", chats: [] })
                    readonly property bool closed: root.closed(p)
                    width: parent.width
                    topPadding: Tokens.space2
                    Accessible.role: Accessible.Grouping
                    Accessible.name: name
                    readonly property string name: p.folder === "" ? I18n.tr("Chats") : p.name

                    // The project's name.
                    Item {
                        id: head
                        width: parent.width
                        height: Tokens.coralSideRow - Tokens.space1
                        activeFocusOnTab: true
                        Accessible.role: Accessible.Button
                        Accessible.name: project.closed ? I18n.tr("Unfold %1", project.name) : I18n.tr("Fold %1", project.name)
                        Keys.onReturnPressed: root.fold(project.p)
                        Keys.onSpacePressed: root.fold(project.p)
                        HoverHandler {
                            id: headHover
                        }
                        Rectangle {
                            anchors.fill: parent
                            radius: Tokens.radiusSm
                            color: Qt.alpha(Colors.surfaceContainer, 0)
                            border.width: head.activeFocus ? 2 : 0
                            border.color: Colors.primary
                        }
                        MouseArea {
                            anchors.fill: parent
                            cursorShape: Qt.PointingHandCursor
                            onClicked: root.fold(project.p)
                        }
                        Row {
                            x: Tokens.space2
                            anchors.verticalCenter: parent.verticalCenter
                            spacing: Tokens.space1
                            StyledText {
                                anchors.verticalCenter: parent.verticalCenter
                                width: Math.min(implicitWidth, head.width - Tokens.space2 * 2 - Tokens.coralAppTool - Tokens.iconXs - Tokens.space1)
                                elide: Text.ElideRight
                                style: "labelMd"
                                color: Colors.on.surfaceVariant
                                text: project.name
                            }
                            Icon {
                                anchors.verticalCenter: parent.verticalCenter
                                visible: headHover.hovered || project.closed
                                name: project.closed ? "chevron_right" : "expand_more"
                                size: Tokens.iconXs
                            }
                        }
                        CoralToolButton {
                            anchors.right: parent.right
                            anchors.verticalCenter: parent.verticalCenter
                            visible: headHover.hovered || activeFocus
                            size: Tokens.coralAppTool - Tokens.spaceHalf
                            iconSize: Tokens.iconXs
                            icon: "add"
                            label: project.p.folder === "" ? I18n.tr("New session") : I18n.tr("New session in %1", project.name)
                            onClicked: root.newRequested(project.p.folder)
                        }
                    }

                    Repeater {
                        model: project.closed ? 0 : project.p.chats.length
                        CoralRow {
                            id: row
                            required property int index
                            readonly property var chat: project.p.chats[index] ?? ({ id: "", title: "" })
                            readonly property bool working: CoralAgent.runs[chat.id] !== undefined
                            readonly property bool waiting: working && CoralAgent.asksIn(chat.id)
                            property bool renaming: false
                            property bool confirming: false

                            text: chat.title
                            label: chat.title + (waiting ? ", " + I18n.tr("waiting for you") : working ? ", " + I18n.tr("working") : chat.unread ? ", " + I18n.tr("new reply") : "")
                            current: Coral.appPage === "chat" && chat.id === Coral.chatId
                            showLabel: !renaming
                            onClicked: {
                                Coral.appPage = "chat";
                                Coral.openChat(chat.id);
                            }
                            onDoubleClicked: rename()
                            onMenuRequested: (x, y) => root.menu([[{ icon: "edit", text: I18n.tr("Rename"), run: () => row.rename() }],
                                [{ icon: "delete", text: I18n.tr("Delete"), danger: true, run: () => Coral.deleteChat(row.chat.id) }]], row, x, y)
                            Keys.onDeletePressed: confirming ? Coral.deleteChat(chat.id) : (confirming = true)
                            Keys.onPressed: event => {
                                if (event.key === Qt.Key_F2) {
                                    row.rename();
                                    event.accepted = true;
                                }
                            }
                            function rename() {
                                nameField.text = chat.title;
                                renaming = true;
                                nameField.forceActiveFocus();
                                nameField.selectAll();
                            }
                            Timer {
                                running: row.confirming
                                interval: 3000
                                onTriggered: row.confirming = false
                            }

                            CoralToolButton {
                                visible: (row.hovered || hovered || row.confirming) && !row.renaming
                                size: Tokens.coralAppTool - Tokens.spaceHalf
                                iconSize: Tokens.iconXs
                                icon: row.confirming ? "delete_forever" : "delete"
                                label: row.confirming ? I18n.tr("Delete for good") : I18n.tr("Delete the conversation")
                                color: row.confirming ? Colors.error : Colors.on.surfaceVariant
                                onClicked: row.confirming ? Coral.deleteChat(row.chat.id) : (row.confirming = true)
                            }
                            Item {
                                visible: row.working || (row.chat.unread ?? false)
                                anchors.verticalCenter: parent?.verticalCenter
                                width: Tokens.coralDot + Tokens.space2
                                height: Tokens.coralDot
                                Rectangle {
                                    id: dot
                                    width: Tokens.coralDot
                                    height: width
                                    radius: Tokens.pill(width)
                                    color: row.waiting ? Colors.tertiary : Colors.primary
                                    SequentialAnimation on opacity {
                                        running: row.working && !row.waiting && !Motion.reduceMotion
                                        loops: Animation.Infinite
                                        onRunningChanged: if (!running) dot.opacity = 1
                                        NumberAnimation {
                                            to: 0.3
                                            duration: Tokens.coralBeat / Motion.speed
                                        }
                                        NumberAnimation {
                                            to: 1
                                            duration: Tokens.coralBeat / Motion.speed
                                        }
                                    }
                                }
                            }
                            TextInput {
                                TypingSounds {}
                                id: nameField
                                parent: row
                                visible: row.renaming
                                x: Tokens.space2
                                anchors.verticalCenter: parent.verticalCenter
                                width: row.width - Tokens.space2 * 2
                                clip: true
                                font: Type.font("rowLabel")
                                color: Colors.on.surface
                                selectionColor: Colors.primaryContainer
                                selectedTextColor: Colors.on.primaryContainer
                                Accessible.role: Accessible.EditableText
                                Accessible.name: I18n.tr("Rename the conversation")
                                onAccepted: {
                                    Coral.renameChat(row.chat.id, text);
                                    row.renaming = false;
                                }
                                onActiveFocusChanged: if (!activeFocus) row.renaming = false
                                Keys.onEscapePressed: row.renaming = false
                            }
                        }
                    }
                }
            }
        }
    }

    Column {
        id: bottom
        x: Tokens.space2
        anchors.bottom: parent.bottom
        anchors.bottomMargin: Tokens.space2
        width: parent.width - Tokens.space2 * 2
        spacing: Tokens.spaceHalf
        PageRow {
            page: "models"
            icon: "deployed_code"
            text: CoralEngine.ready ? CoralEngine.engine.name ?? "" : I18n.tr("Models")
            label: CoralEngine.ready ? I18n.tr("Models: %1 is loaded", CoralEngine.engine.name ?? "") : text
            Rectangle {
                visible: CoralEngine.ready
                anchors.verticalCenter: parent?.verticalCenter
                width: Tokens.coralDot
                height: width
                radius: Tokens.pill(width)
                color: Colors.primary
            }
            Item {
                visible: CoralEngine.ready
                width: Tokens.space1
                height: 1
            }
        }
        PageRow {
            page: "dashboard"
            icon: "monitoring"
            text: I18n.tr("Dashboard")
            StyledText {
                visible: CoralEngine.decode > 0
                rightPadding: Tokens.space1
                style: "labelMd"
                color: Colors.on.surfaceVariant
                text: I18n.tr("%1 tok/s", Math.round(CoralEngine.decode))
            }
        }
        CoralRow {
            folded: root.folded
            icon: "settings"
            text: I18n.tr("Settings")
            onClicked: Actions.openSettings("coral")
        }
    }
}
