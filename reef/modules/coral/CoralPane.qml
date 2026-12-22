import QtQuick
import Quickshell
import qs.theme
import qs.services
import qs.components

// The Coral app's side pane (coral-pane-width, dragged by its edge), beside the conversation:
//   Changes    what's different since the conversation began, file by file (a press shows the diff);
//              Undo the last turn, Redo, back to an earlier turn, and one file back as it was
//   Files      the folder's files; a press shows one, @ puts it in the prompt box
//   Terminal   the commands Coral ran and yours, with a line to type one
//   Plan       Coral's plan, when it keeps one, and what it reads and checks here
Rectangle {
    id: root

    signal closeRequested
    signal mention(string path)
    signal menu(var model, var item, string side)

    property bool closable: false         // over the conversation, which has the pane's button
    readonly property var workspace: Config.options.coral.workspace
    readonly property string tab: workspace.tab
    readonly property bool hasFolder: Coral.folder !== ""

    color: Colors.surfaceContainerLow

    // Only while it shows.
    onVisibleChanged: load()
    onTabChanged: load()
    Binding {
        target: CoralWork
        property: "watchingChanges"
        value: root.visible && root.tab === "changes"
    }
    Connections {
        target: Coral
        function onChatIdChanged() {
            root.shown = "";
            root.load();
        }
        function onFolderChanged() {
            root.viewing = null;
            root.load();
        }
    }
    function load() {
        if (!visible)
            return;
        if (tab === "changes")
            CoralWork.refreshChanges();
        else if (tab === "files" && hasFolder && CoralWork.files[""] === undefined)
            CoralWork.list("");
    }

    component Empty: Column {
        property string icon: ""
        property string text: ""
        anchors.centerIn: parent
        width: parent.width - Tokens.space8 * 2
        spacing: Tokens.space2
        Icon {
            anchors.horizontalCenter: parent.horizontalCenter
            name: parent.icon
            size: Tokens.iconMd
        }
        StyledText {
            width: parent.width
            horizontalAlignment: Text.AlignHCenter
            wrapMode: Text.Wrap
            style: "bodySm"
            color: Colors.on.surfaceVariant
            text: parent.text
        }
    }

    // ── tabs ────────────────────────────────────────────────────
    Item {
        id: head
        width: parent.width
        height: Tokens.coralHead
        Row {
            x: Tokens.space2
            anchors.verticalCenter: parent.verticalCenter
            CoralToolButton {
                visible: root.closable
                size: Tokens.coralControl
                icon: "right_panel_close"
                label: I18n.tr("Hide the side pane")
                onClicked: root.closeRequested()
            }
            Accessible.role: Accessible.PageTabList
            Accessible.name: I18n.tr("Side pane")
            Repeater {
                model: [{ tab: "changes", icon: "difference", text: I18n.tr("Changes") }, { tab: "files", icon: "folder_open", text: I18n.tr("Files") },
                    { tab: "terminal", icon: "terminal", text: I18n.tr("Terminal") }, { tab: "plan", icon: "checklist", text: I18n.tr("Plan") }]
                CoralQuiet {
                    required property var modelData
                    icon: modelData.icon
                    // Narrow: only the chosen one keeps its name.
                    text: active || root.width > Tokens.coralPaneWidth * 0.9 && !root.closable ? modelData.text : ""
                    label: modelData.text
                    active: root.tab === modelData.tab
                    style: "labelMd"
                    Accessible.role: Accessible.PageTab
                    Accessible.selected: active
                    onClicked: Config.options.coral.workspace.tab = modelData.tab
                }
            }
        }
    }

    Item {
        id: body
        anchors.top: head.bottom
        anchors.bottom: parent.bottom
        width: parent.width
        clip: true

        // ── changes ─────────────────────────────────────────────
        Item {
            anchors.fill: parent
            visible: root.tab === "changes"
            Empty {
                visible: CoralWork.changes.files.length === 0
                icon: "difference"
                text: !root.hasFolder ? I18n.tr("Choose a project to see what changes in it") : I18n.tr("Nothing has changed yet")
            }
            Item {
                id: changeBar
                visible: CoralWork.changes.files.length > 0 || CoralWork.changes.redo
                x: Tokens.space2
                width: parent.width - Tokens.space2 * 2
                height: visible ? Tokens.coralControl + Tokens.space1 : 0
                CoralQuiet {
                    id: undoButton
                    icon: "undo"
                    text: I18n.tr("Undo the last turn")
                    enabledState: CoralWork.canUndo
                    style: "labelMd"
                    onClicked: CoralWork.undo()
                }
                Row {
                    anchors.right: parent.right
                    CoralToolButton {
                        visible: CoralWork.changes.redo
                        size: Tokens.coralControl
                        iconSize: Tokens.iconXs
                        icon: "redo"
                        label: I18n.tr("Put back what was undone")
                        onClicked: CoralWork.redo()
                    }
                    CoralToolButton {
                        id: historyButton
                        visible: CoralWork.changes.checkpoints.length > 1
                        size: Tokens.coralControl
                        iconSize: Tokens.iconXs
                        icon: "history"
                        label: I18n.tr("Back to an earlier turn")
                        enabledState: !Coral.busy
                        onClicked: root.menu([CoralWork.changes.checkpoints.slice().reverse().slice(0, 12).map(c => ({ icon: "history", text: I18n.tr("Before “%1”", c.label.length > 40 ? c.label.slice(0, 39) + "…" : c.label),
                            run: () => CoralWork.undo(c.n) }))], historyButton, "below")
                    }
                }
            }
            ListView {
                id: fileList
                anchors.top: changeBar.bottom
                anchors.bottom: partial.top
                width: parent.width
                clip: true
                boundsBehavior: Flickable.StopAtBounds
                model: CoralWork.changes.files.length
                delegate: Column {
                    id: change
                    required property int index
                    readonly property var f: CoralWork.changes.files[index] ?? ({ path: "", status: "", added: 0, removed: 0 })
                    readonly property bool open: root.shown === f.path && f.path !== ""
                    x: Tokens.space2
                    width: fileList.width - Tokens.space2 * 2
                    bottomPadding: open ? Tokens.space2 : 0
                    CoralRow {
                        icon: change.f.status === "added" ? "add_box" : change.f.status === "deleted" ? "indeterminate_check_box" : "edit"
                        text: change.f.path.split("/").pop()
                        label: change.f.path + ", " + (change.f.status === "added" ? I18n.tr("new") : change.f.status === "deleted" ? I18n.tr("deleted") : I18n.tr("changed"))
                        current: change.open
                        Accessible.role: Accessible.Button
                        onClicked: root.show(change.f.path)
                        CoralToolButton {
                            anchors.verticalCenter: parent?.verticalCenter
                            visible: (parent?.parent?.hovered ?? false) || hovered || activeFocus
                            size: Tokens.coralAppTool - Tokens.spaceHalf
                            iconSize: Tokens.iconXs
                            icon: "settings_backup_restore"
                            label: I18n.tr("Put %1 back as it was", change.f.path)
                            enabledState: !Coral.busy
                            onClicked: CoralWork.revert(change.f.path)
                        }
                        StyledText {
                            anchors.verticalCenter: parent?.verticalCenter
                            rightPadding: Tokens.space1
                            style: "monoSm"
                            color: Colors.on.surfaceVariant
                            text: "+" + change.f.added + " −" + change.f.removed
                        }
                    }
                    CoralDiff {
                        visible: change.open
                        width: parent.width
                        text: change.open ? root.shownDiff : ""
                        lines: 24
                        color: Colors.surfaceContainer
                    }
                }
            }
            StyledText {
                id: partial
                visible: CoralWork.changes.partial && CoralWork.changes.files.length > 0
                x: Tokens.space3
                anchors.bottom: parent.bottom
                width: parent.width - Tokens.space3 * 2
                height: visible ? implicitHeight + Tokens.space3 : 0
                wrapMode: Text.Wrap
                style: "bodySm"
                color: Colors.on.surfaceVariant
                text: I18n.tr("This folder is too big to record whole: only the files Coral edits can be put back.")
            }
        }

        // ── files ───────────────────────────────────────────────
        Item {
            anchors.fill: parent
            visible: root.tab === "files"
            Empty {
                visible: !root.hasFolder
                icon: "folder_open"
                text: I18n.tr("Choose a project to see its files")
            }
            ListView {
                id: treeList
                visible: root.hasFolder && root.viewing === null
                anchors.fill: parent
                clip: true
                boundsBehavior: Flickable.StopAtBounds
                model: root.tree.length
                delegate: CoralRow {
                    id: entry
                    required property int index
                    readonly property var e: root.tree[index] ?? ({ name: "", path: "", dir: false, depth: 0 })
                    x: Tokens.space2
                    width: treeList.width - Tokens.space2 * 2
                    indent: e.depth * Tokens.space3
                    icon: e.dir ? (root.unfolded.includes(e.path) ? "folder_open" : "folder") : "description"
                    text: e.name
                    faint: !e.dir
                    Accessible.role: Accessible.TreeItem
                    onClicked: e.dir ? root.unfold(e.path) : root.see(e.path)
                    CoralToolButton {
                        visible: !entry.e.dir && (entry.hovered || hovered || activeFocus)
                        size: Tokens.coralAppTool - Tokens.spaceHalf
                        iconSize: Tokens.iconXs
                        icon: "alternate_email"
                        label: I18n.tr("Mention %1", entry.e.path)
                        onClicked: root.mention(entry.e.path)
                    }
                }
            }
            // One file.
            Item {
                anchors.fill: parent
                visible: root.viewing !== null
                Item {
                    id: fileHead
                    x: Tokens.space2
                    width: parent.width - Tokens.space2 * 2
                    height: Tokens.coralControl + Tokens.space1
                    CoralToolButton {
                        id: backButton
                        size: Tokens.coralControl
                        iconSize: Tokens.iconXs
                        icon: "arrow_back"
                        label: I18n.tr("Back to the files")
                        onClicked: root.viewing = null
                    }
                    StyledText {
                        anchors.left: backButton.right
                        anchors.leftMargin: Tokens.space1
                        anchors.right: fileTools.left
                        anchors.verticalCenter: backButton.verticalCenter
                        elide: Text.ElideLeft
                        style: "monoSm"
                        color: Colors.on.surface
                        text: root.viewing?.path ?? ""
                    }
                    Row {
                        id: fileTools
                        anchors.right: parent.right
                        CoralToolButton {
                            size: Tokens.coralControl
                            iconSize: Tokens.iconXs
                            icon: "alternate_email"
                            label: I18n.tr("Mention %1", root.viewing?.path ?? "")
                            onClicked: root.mention(root.viewing.path)
                        }
                        CoralToolButton {
                            size: Tokens.coralControl
                            iconSize: Tokens.iconXs
                            icon: "open_in_new"
                            label: I18n.tr("Open in its app")
                            onClicked: Qt.openUrlExternally("file://" + Coral.folder + "/" + root.viewing.path)
                        }
                    }
                }
                Flickable {
                    anchors.top: fileHead.bottom
                    anchors.bottom: parent.bottom
                    x: Tokens.space3
                    width: parent.width - Tokens.space3
                    contentWidth: Math.max(width, fileText.implicitWidth + Tokens.space3)
                    contentHeight: fileText.implicitHeight + Tokens.space3
                    boundsBehavior: Flickable.StopAtBounds
                    clip: true
                    TextEdit {
                        id: fileText
                        readOnly: true
                        selectByMouse: true
                        textFormat: TextEdit.PlainText
                        font: Type.font("monoSm")
                        color: root.viewing?.error ? Colors.error : Colors.on.surface
                        selectionColor: Colors.primaryContainer
                        selectedTextColor: Colors.on.primaryContainer
                        text: root.viewing?.error || (root.viewing?.binary ? I18n.tr("This file isn't text") : (root.viewing?.text ?? "") + (root.viewing?.cut ? "\n…" : ""))
                    }
                }
            }
        }

        // ── terminal ────────────────────────────────────────────
        Item {
            anchors.fill: parent
            visible: root.tab === "terminal"
            Empty {
                visible: root.commands.length === 0
                icon: "terminal"
                text: I18n.tr("Commands show here as they run")
            }
            ListView {
                id: termList
                anchors.top: parent.top
                anchors.bottom: prompt.top
                anchors.bottomMargin: Tokens.space2
                x: Tokens.space3
                width: parent.width - Tokens.space3 * 2
                clip: true
                spacing: Tokens.space3
                boundsBehavior: Flickable.StopAtBounds
                model: root.commands.length
                property bool atEnd: true
                onMovementEnded: atEnd = contentY + height >= contentHeight - Tokens.space8
                onContentHeightChanged: if (atEnd) positionViewAtEnd()
                onCountChanged: {
                    atEnd = true;
                    Qt.callLater(positionViewAtEnd);
                }
                delegate: Column {
                    id: cmd
                    required property int index
                    readonly property var c: root.commands[index] ?? ({ command: "", output: "" })
                    width: termList.width
                    spacing: Tokens.spaceHalf
                    Row {
                        width: parent.width
                        spacing: Tokens.space2
                        Icon {
                            id: who
                            anchors.verticalCenter: parent.verticalCenter
                            name: cmd.c.mine ? "person" : "smart_toy"
                            size: Tokens.iconXs
                            color: Colors.primary
                        }
                        TextEdit {
                            width: parent.width - who.width - how.width - parent.spacing * 2
                            readOnly: true
                            selectByMouse: true
                            wrapMode: TextEdit.WrapAnywhere
                            textFormat: TextEdit.PlainText
                            font: Type.font("monoSm")
                            color: Colors.on.surface
                            selectionColor: Colors.primaryContainer
                            selectedTextColor: Colors.on.primaryContainer
                            text: cmd.c.command
                            Accessible.role: Accessible.StaticText
                            Accessible.name: (cmd.c.mine ? I18n.tr("You ran %1", text) : I18n.tr("Coral ran %1", text))
                        }
                        StyledText {
                            id: how
                            anchors.verticalCenter: parent.verticalCenter
                            style: "monoSm"
                            color: cmd.c.failed ? Colors.error : Colors.on.surfaceVariant
                            text: cmd.c.how
                        }
                    }
                    TextEdit {
                        visible: text !== ""
                        width: parent.width
                        readOnly: true
                        selectByMouse: true
                        wrapMode: TextEdit.WrapAnywhere
                        textFormat: TextEdit.PlainText
                        font: Type.font("monoSm")
                        color: Colors.on.surfaceVariant
                        selectionColor: Colors.primaryContainer
                        selectedTextColor: Colors.on.primaryContainer
                        text: cmd.c.output
                    }
                }
            }
            Rectangle {
                id: prompt
                x: Tokens.space2
                anchors.bottom: parent.bottom
                anchors.bottomMargin: Tokens.space2
                width: parent.width - Tokens.space2 * 2
                height: Tokens.coralControl + Tokens.space1
                radius: Tokens.radiusSm
                color: Colors.surfaceContainer
                border.width: termInput.activeFocus ? 2 : 0
                border.color: Colors.primary
                StyledText {
                    id: dollar
                    x: Tokens.space3
                    anchors.verticalCenter: parent.verticalCenter
                    style: "monoSm"
                    color: Colors.primary
                    text: "$"  // i18n: keep
                }
                TextInput {
                    TypingSounds {}
                    id: termInput
                    anchors.left: dollar.right
                    anchors.leftMargin: Tokens.space2
                    anchors.right: stopButton.left
                    anchors.verticalCenter: parent.verticalCenter
                    clip: true
                    activeFocusOnTab: true
                    font: Type.font("monoSm")
                    color: Colors.on.surface
                    selectionColor: Colors.primaryContainer
                    selectedTextColor: Colors.on.primaryContainer
                    Accessible.role: Accessible.EditableText
                    Accessible.name: I18n.tr("Run a command yourself")
                    property int back: 0
                    readonly property var mine: CoralWork.terminal.map(t => t.command)
                    onAccepted: {
                        if (text.trim() === "" || CoralWork.executing)
                            return;
                        CoralWork.exec(text.trim());
                        text = "";
                        back = 0;
                    }
                    Keys.onUpPressed: if (back < mine.length) text = mine[mine.length - ++back]
                    Keys.onDownPressed: text = back > 1 ? mine[mine.length - --back] : (back = 0, "")
                    StyledText {
                        anchors.verticalCenter: parent.verticalCenter
                        visible: termInput.text === ""
                        style: "rowLabel"
                        color: Colors.on.surfaceVariant
                        text: I18n.tr("Run a command yourself")
                    }
                }
                CoralToolButton {
                    id: stopButton
                    anchors.right: parent.right
                    anchors.rightMargin: Tokens.spaceHalf
                    anchors.verticalCenter: parent.verticalCenter
                    visible: CoralWork.executing
                    width: visible ? size : 0
                    size: Tokens.coralControl
                    iconSize: Tokens.iconXs
                    icon: "stop"
                    label: I18n.tr("Stop the command")
                    onClicked: CoralWork.interrupt()
                }
            }
        }

        // ── plan ────────────────────────────────────────────────
        Flickable {
            anchors.fill: parent
            visible: root.tab === "plan"
            contentHeight: planCol.implicitHeight + Tokens.space4
            boundsBehavior: Flickable.StopAtBounds
            clip: true
            Column {
                id: planCol
                x: Tokens.space3
                width: parent.width - Tokens.space3 * 2
                spacing: Tokens.space2
                Repeater {
                    model: root.todos
                    Row {
                        id: todo
                        required property var modelData
                        width: planCol.width
                        spacing: Tokens.space2
                        Icon {
                            name: todo.modelData.status === "completed" ? "check_circle" : todo.modelData.status === "in_progress" ? "pending" : "radio_button_unchecked"
                            size: Tokens.iconXs
                            color: todo.modelData.status === "pending" ? Colors.on.surfaceVariant : Colors.primary
                        }
                        StyledText {
                            width: parent.width - Tokens.iconXs - parent.spacing
                            wrapMode: Text.Wrap
                            style: "rowLabel"
                            color: todo.modelData.status === "completed" ? Colors.on.surfaceVariant : Colors.on.surface
                            text: todo.modelData.content ?? ""
                        }
                    }
                }
                StyledText {
                    visible: root.todos.length === 0
                    width: parent.width
                    wrapMode: Text.Wrap
                    style: "bodySm"
                    color: Colors.on.surfaceVariant
                    text: (CoralWork.settings.extra_tools ?? []).includes("todo") ? I18n.tr("Coral's plan shows here when it makes one") : I18n.tr("Coral keeps a plan here when Settings → Coral → Agent lets it")
                }
                Item {
                    width: 1
                    height: Tokens.space2
                }
                StyledText {
                    visible: root.hasFolder
                    style: "labelMd"
                    color: Colors.on.surfaceVariant
                    text: I18n.tr("In this project")
                }
                Repeater {
                    model: !root.hasFolder || CoralWork.extras.cwd === undefined ? [] : [
                        { icon: "menu_book", text: CoralWork.extras.instructions || I18n.tr("No AGENTS.md: /init writes one") },
                        { icon: "fact_check", text: CoralWork.settings.verify === "off" ? I18n.tr("Changes aren't checked") : CoralWork.extras.verify !== "" ? I18n.tr("Changes are checked with %1", CoralWork.extras.verify) : I18n.tr("No tests or build found to check with") },
                        { icon: "shield", text: CoralWork.settings.sandbox && CoralWork.settings.sandbox_works ? I18n.tr("Commands run in a sandbox") : I18n.tr("Commands don't run in a sandbox") },
                        { icon: "rule", text: I18n.trn("%1 rule", "%1 rules", CoralWork.extras.rules.length) },
                        { icon: "bookmark", text: I18n.trn("%1 thing remembered", "%1 things remembered", CoralWork.extras.memory.here.length + CoralWork.extras.memory.everywhere.length) }]
                    Row {
                        required property var modelData
                        width: planCol.width
                        spacing: Tokens.space2
                        Icon {
                            name: parent.modelData.icon
                            size: Tokens.iconXs
                        }
                        StyledText {
                            width: parent.width - Tokens.iconXs - parent.spacing
                            wrapMode: Text.Wrap
                            style: "rowLabel"
                            text: parent.modelData.text
                        }
                    }
                }
            }
        }
    }

    // ── changes: the file whose diff shows ──────────────────────
    property string shown: ""
    property string shownDiff: ""
    function show(path) {
        shown = shown === path ? "" : path;
        shownDiff = "";
        if (shown !== "")
            CoralWork.diff(path, d => {
                if (shown === path)
                    shownDiff = d !== "" ? d : I18n.tr("(not text)");
            });
    }
    Connections {
        target: CoralWork
        function onChangesChanged() {
            const path = root.shown;
            root.shown = "";
            if (path !== "" && CoralWork.changes.files.some(f => f.path === path))
                root.show(path);
        }
    }

    // ── files: the tree as rows ─────────────────────────────────
    property var unfolded: []
    property var viewing: null
    readonly property var tree: {
        const out = [];
        const add = (path, depth) => {
            for (const e of CoralWork.files[path] ?? []) {
                out.push(Object.assign({ depth: depth }, e));
                if (e.dir && unfolded.includes(e.path))
                    add(e.path, depth + 1);
            }
        };
        add("", 0);
        return out;
    }
    function unfold(path) {
        if (unfolded.includes(path)) {
            unfolded = unfolded.filter(p => p !== path);
            return;
        }
        unfolded = unfolded.concat([path]);
        CoralWork.list(path);
    }
    function see(path) {
        viewing = { path: path, text: "" };
        CoralWork.open(path, f => {
            if (viewing?.path === path)
                viewing = f;
        });
    }

    // ── terminal: Coral's commands and yours, in the order they ran ──
    readonly property var commands: {
        const out = [];
        for (const m of Coral.messages) {
            if (m.role !== "tool" || !["shell", "bash", "verify"].includes(m.tool) || m.state === "asking")
                continue;
            const r = String(m.state === "running" ? m.output ?? "" : m.result ?? "");
            const code = r.match(/\n?\[exit (-?\d+)(?:, no output)?\]/);
            out.push({ command: m.args?.command ?? "", output: r.replace(/\n?\[exit -?\d+(?:, no output)?\]\s*$/, "").replace(/\s+$/, ""), mine: false, time: m.time ?? 0,
                failed: m.state === "error" || (code !== null && code[1] !== "0"), how: m.state === "running" ? "…" : m.state === "denied" ? "–" : code && code[1] !== "0" ? code[1] : "" });
        }
        for (const t of CoralWork.terminal)
            out.push({ command: t.command, output: t.output.replace(/\s+$/, ""), mine: true, time: t.time, failed: t.code !== null && t.code !== 0,
                how: t.code === null ? "…" : t.code !== 0 ? String(t.code) : "" });
        return out.sort((a, b) => a.time - b.time);
    }

    // ── the plan ────────────────────────────────────────────────
    readonly property var todos: {
        for (let i = Coral.messages.length - 1; i >= 0; i--) {
            const m = Coral.messages[i];
            if (m.role === "tool" && (m.tool === "todo" || m.tool === "todo_write") && Array.isArray(m.args?.todos))
                return m.args.todos;
        }
        return [];
    }
}
