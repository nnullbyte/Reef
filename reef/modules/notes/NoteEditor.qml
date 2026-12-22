import QtQuick
import Quickshell
import qs.theme
import qs.services
import qs.components
import "markdown.js" as MD

// The note being edited (SURFACES.md → Notes → Editor; apps/Notes): a surface-container
// pane with a header (where the note is, when it was edited, Pin, Summarize with Coral, a
// menu), Coral's summary when there is one, the "Changed outside Reef" bar when needed,
// and the text, styled as Markdown as you type but kept exactly as typed (markdown.js).
//
// It saves notes-save-delay after typing stops (atomically, NoteFile), and when it closes.
// An outside change loads in place when nothing is unsaved; otherwise the bar asks. Undo
// is its own (restyling the text clears Qt's): Ctrl+Z, Ctrl+Shift+Z or Ctrl+Y.
Item {
    id: root

    required property string path       // inside the notes folder
    readonly property string name: Notes.nameOf(path)

    // The text as in the file (what's typed), and what's on disk.
    property string plain: ""
    readonly property bool dirty: file.ready && plain !== file.text
    property string conflict: ""        // the outside version, while the bar asks
    // The ⋮ menu or the format menu is open (one ContextMenuPopup over the window).
    readonly property bool menuOpen: popup.open && popupKind === "more"
    property string popupKind: ""
    readonly property alias edit: edit
    property bool renaming: false
    // Preview: the note read with its Markdown hidden (read-only; tasks and links still click).
    // Settings → Apps → Notes → Open notes in.
    property bool preview: Config.options.notes.openIn === "preview" || (Config.options.notes.openIn === "last" && Config.options.notes.lastPreview)
    function togglePreview() {
        save();
        preview = !preview;
        Config.options.notes.lastPreview = preview;
        (preview ? previewText : edit).forceActiveFocus();
    }
    readonly property string previewHtml: preview && file.ready ? MD.render(plain, Object.assign({ preview: true }, look)) : ""

    NoteFile {
        id: file
        path: Notes.abs(root.path)
        onOpened: {
            root.plain = text;
            root._undo = [];
            root._redo = [];
            root.render();
            Qt.callLater(() => edit.forceActiveFocus());
        }
        // An untitled note takes its first line as its name, once it's safely written.
        onWritten: if (!root.dirty) Notes.autoName(root.path, text)
        onOutsideChange: t => {
            if (!root.dirty) {
                file.text = t;
                root.plain = t;
                root.render();
            } else {
                root.conflict = t;
            }
        }
    }

    function save() {
        saveTimer.stop();
        if (!dirty || conflict !== "")
            return;
        file.write(plain);
    }
    Timer {
        id: saveTimer
        interval: Tokens.notesSaveDelay
        onTriggered: root.save()
    }
    // Leaving the note: what's typed is written before the editor goes. An untitled note
    // left empty goes to the trash (it was made by New note).
    Component.onDestruction: {
        if (dirty && conflict === "")
            file.flush(plain);
        else if (file.ready && plain.trim() === "" && Notes.isUntitled(path))
            Notes.discard(path);
    }

    // ── styling ──
    readonly property real scale: QsWindow.window?.textScale ?? 1
    readonly property string bodyStyle: Config.options.notes.size === "small" ? "bodyMd" : "bodyLg"
    readonly property real bodySize: Type.size(bodyStyle) * scale * (Config.options.notes.size === "large" ? Tokens.notesLargeScale : 1)
    readonly property bool mono: Config.options.notes.font === "mono"
    readonly property var look: ({
            text: String(Colors.on.surface),
            dim: String(Qt.alpha(Colors.on.surfaceVariant, 0.75)),
            accent: String(Colors.primary),
            codeBack: String(Colors.surfaceContainerHighest),
            mono: Type.family("monoMd"),
            strong: 700,
            sizes: { h1: Math.round(Type.size("headlineSm") * scale * (bodySize / (Type.size("bodyLg") * scale))), h2: Math.round(Type.size("titleMdEmphasized") * scale * 1.15 * (bodySize / (Type.size("bodyLg") * scale))), h3: Math.round(bodySize * 1.05) }
        })
    onLookChanged: if (file.ready) render()

    property bool _rendering: false
    function render() {
        const pos = edit.cursorPosition, a = edit.selectionStart, b = edit.selectionEnd;
        _rendering = true;
        edit.text = MD.render(plain, look);
        const n = edit.length;
        if (a !== b)
            edit.select(Math.min(a, n), Math.min(b, n));
        else
            edit.cursorPosition = Math.min(pos, n);
        _rendering = false;
    }
    // The editor's text as the file's: paragraphs as newlines, no objects (pasted images).
    function readEdit() {
        return edit.getText(0, edit.length).replace(/\u2029/g, "\n").replace(/\u00a0/g, " ").replace(/\ufffc/g, "");
    }
    // A change made here (a task ticked, the summary inserted, undo): kept like typing.
    function apply(t, cursor) {
        _remember();
        plain = t;
        render();
        if (cursor !== undefined)
            edit.cursorPosition = Math.min(cursor, edit.length);
        saveTimer.restart();
    }

    // ── formatting (the right-click menu, Ctrl+B / I / E / K) ──
    // A change from markdown.js ({ text, a, b }), kept like typing, its selection kept.
    function format(r) {
        _remember();
        _lastSnap = 0;      // its own undo step
        plain = r.text;
        render();
        edit.select(Math.min(r.a, edit.length), Math.min(r.b, edit.length));
        edit.forceActiveFocus();
        saveTimer.restart();
    }
    function mark(m) {
        format(MD.wrap(plain, edit.selectionStart, edit.selectionEnd, m));
    }
    function linkIt() {
        format(MD.link(plain, edit.selectionStart, edit.selectionEnd));
    }
    function block(kind) {
        format(MD.setBlock(plain, edit.selectionStart, edit.selectionEnd, kind));
    }
    function fence() {
        format(MD.codeBlock(plain, edit.selectionStart, edit.selectionEnd));
    }
    // Opens the format menu at `at` (in this pane), showing what's set where the cursor is:
    // the inline marks as icon buttons (the current ones selected), the line's style as a
    // segmented row, the list and block styles (the current one checked), then Cut, Copy,
    // Paste and Select all. Everything changes the Markdown as typed (markdown.js).
    function openFormat(at) {
        const marks = MD.marksAt(plain, edit.selectionStart, edit.selectionEnd);
        const block = MD.blockAt(plain, edit.selectionStart);
        const sel = edit.selectionStart !== edit.selectionEnd;
        const clip = f => () => {
            edit[f]();
            edit.forceActiveFocus();
        };
        const model = [
            [
                { label: I18n.tr("Text style"), buttons: [
                        { icon: "format_bold", label: I18n.tr("Bold"), selected: !!marks["**"], run: () => mark("**") },
                        { icon: "format_italic", label: I18n.tr("Italic"), selected: !!marks["*"], run: () => mark("*") },
                        { icon: "format_strikethrough", label: I18n.tr("Strikethrough"), selected: !!marks["~~"], run: () => mark("~~") },
                        { icon: "code", label: I18n.tr("Code"), selected: !!marks["`"], run: () => mark("`") },
                        { icon: "link", label: I18n.tr("Link"), run: () => linkIt() }
                    ] },
                { segmented: { label: I18n.tr("Line style"), current: ["p", "h1", "h2", "h3"].includes(block) ? block : "", closes: true,
                        options: [{ value: "p", label: I18n.tr("Text") }, { value: "h1", label: I18n.tr("H1") }, { value: "h2", label: I18n.tr("H2") }, { value: "h3", label: I18n.tr("H3") }],
                        select: v => root.block(v) } }
            ],
            [
                { icon: "format_list_bulleted", text: I18n.tr("Bulleted list"), checked: block === "bullet" ? true : undefined, run: () => root.block("bullet") },
                { icon: "format_list_numbered", text: I18n.tr("Numbered list"), checked: block === "number" ? true : undefined, run: () => root.block("number") },
                { icon: "checklist", text: I18n.tr("Checklist"), checked: block === "task" ? true : undefined, run: () => root.block("task") },
                { icon: "format_quote", text: I18n.tr("Quote"), checked: block === "quote" ? true : undefined, run: () => root.block("quote") },
                { icon: "code_blocks", text: I18n.tr("Code block"), run: () => fence() }
            ],
            [
                { icon: "content_cut", text: I18n.tr("Cut"), enabled: sel, run: clip("cut") },
                { icon: "content_copy", text: I18n.tr("Copy"), enabled: sel, run: clip("copy") },
                { icon: "content_paste", text: I18n.tr("Paste"), enabled: edit.canPaste, run: clip("paste") },
                { icon: "select_all", text: I18n.tr("Select all"), run: clip("selectAll") }
            ]
        ];
        popupKind = "format";
        const p = root.mapToItem(popup, at.x, at.y);
        popup.show(model, { at: p });
    }
    // The ⋮ menu under its button: Rename, Show in Files, Copy as text · Move to trash.
    function openMore() {
        popupKind = "more";
        popup.show([
            [
                { icon: "edit", text: I18n.tr("Rename"), run: () => root.startRename() },
                { icon: "folder_open", text: I18n.tr("Show in Files"), run: () => Notes.showInFiles(root.path) },
                { icon: "content_copy", text: I18n.tr("Copy as text"), run: () => Notes.copyText(root.plain) }
            ],
            [
                { icon: "delete", text: I18n.tr("Move to trash"), danger: true, run: () => {
                        file.flush(root.plain);
                        Notes.trash(root.path);
                    } }
            ]
        ], { beside: menuButton, side: "below" });
    }

    // ── undo ──
    property var _undo: []
    property var _redo: []
    property real _lastSnap: 0
    // Called before a change, while `plain` is still the old text: a burst of typing (no
    // pause longer than notes-undo-pause) is one step.
    function _remember() {
        const now = Date.now();
        if (now - _lastSnap > Tokens.notesUndoPause) {
            _undo = _undo.concat([{ text: plain, cursor: edit.cursorPosition }]).slice(-200);
            _redo = [];
        }
        _lastSnap = now;
    }
    function undo() {
        if (_undo.length === 0)
            return;
        const s = _undo[_undo.length - 1];
        _undo = _undo.slice(0, -1);
        _redo = _redo.concat([{ text: plain, cursor: edit.cursorPosition }]);
        _restore(s);
    }
    function redo() {
        if (_redo.length === 0)
            return;
        const s = _redo[_redo.length - 1];
        _redo = _redo.slice(0, -1);
        _undo = _undo.concat([{ text: plain, cursor: edit.cursorPosition }]);
        _restore(s);
    }
    function _restore(s) {
        plain = s.text;
        _lastSnap = 0;
        render();
        edit.cursorPosition = Math.min(s.cursor, edit.length);
        saveTimer.restart();
    }

    // ── outside changes ──
    function reloadTheirs() {
        file.text = conflict;
        plain = conflict;
        conflict = "";
        render();
    }
    function keepMine() {
        file.keepMine(plain, conflict);
        conflict = "";
    }

    // ── pane ──
    Rectangle {
        anchors.fill: parent
        color: Colors.surfaceContainer
        topLeftRadius: Tokens.radiusXl
    }

    // Header: where it is (click to rename), when it was edited, the tools.
    Item {
        id: header
        x: Tokens.space8
        y: Tokens.space5
        width: parent.width - x - Tokens.settingsClose - Tokens.space3 * 2
        height: Tokens.appTool

        Row {
            id: place
            anchors.verticalCenter: parent.verticalCenter
            width: Math.max(0, tools.x - Tokens.space3)
            spacing: Tokens.space2
            clip: true
            StyledText {
                id: crumb
                visible: !root.renaming
                anchors.verticalCenter: parent.verticalCenter
                width: Math.min(implicitWidth, place.width * 0.6)
                elide: Text.ElideMiddle
                style: "bodyMd"
                color: Colors.on.surfaceVariant
                // The folder it's in (its title is in the text), else its name.
                text: Notes.dirOf(root.path) || root.name
                MouseArea {
                    anchors.fill: parent
                    cursorShape: Qt.IBeamCursor
                    onClicked: root.startRename()
                }
            }
            TextInput {
                TypingSounds {}
                id: renameInput
                visible: root.renaming
                anchors.verticalCenter: parent.verticalCenter
                width: place.width * 0.6
                font: Type.font("bodyMd", undefined, root.scale)
                color: Colors.on.surface
                selectionColor: Colors.primary
                selectedTextColor: Colors.on.primary
                clip: true
                Accessible.role: Accessible.EditableText
                Accessible.name: I18n.tr("Rename the note")
                onAccepted: {
                    // Written first and waited for, so nothing lands at the old name after the move.
                    saveTimer.stop();
                    if (root.dirty)
                        file.flush(root.plain);
                    Notes.rename(root.path, text, () => {});
                    root.renaming = false;
                }
                onActiveFocusChanged: if (!activeFocus) root.renaming = false
                Keys.onEscapePressed: root.renaming = false
                Rectangle {
                    anchors.fill: parent
                    anchors.margins: -Tokens.space1
                    z: -1
                    radius: Tokens.radiusSm
                    color: Colors.surfaceContainerHighest
                    border.width: 2
                    border.color: Colors.primary
                }
            }
            StyledText {
                anchors.verticalCenter: parent.verticalCenter
                width: Math.max(0, place.width - crumb.width - parent.spacing)
                elide: Text.ElideRight
                style: "bodyMd"
                color: Colors.on.surfaceVariant
                text: {
                    Time.now;
                    const n = Notes.note(root.path);
                    const when = Math.max(n?.mtime ?? 0, file.savedAt);
                    const state = file.failed ? I18n.tr("Not saved") : file.saving || root.dirty ? I18n.tr("Saving…") : I18n.tr("Saved");
                    return "· " + (when > 0 ? I18n.tr("Edited %1", Notes.ago(when)) + " · " : "") + state;
                }
            }
        }

        Row {
            id: tools
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            spacing: Tokens.space2
            CayButton {
                anchors.verticalCenter: parent.verticalCenter
                size: Tokens.appTool
                icon: "push_pin"
                label: Notes.isPinned(root.path) ? I18n.tr("Unpin %1", root.name) : I18n.tr("Pin %1", root.name)
                selected: Notes.isPinned(root.path)
                onClicked: Notes.togglePin(root.path)
            }
            ToneButton {
                icon: "auto_awesome"
                // Icon only when the pane is narrow.
                text: header.width > Tokens.notesListWidth * 1.5 ? I18n.tr("Summarize with Coral") : ""
                label: I18n.tr("Summarize with Coral")
                tone: "neutral"
                fill: Colors.tertiaryContainer
                content: Colors.on.tertiaryContainer
                onClicked: Notes.summarize(root.path, root.plain)
            }
            CayButton {
                anchors.verticalCenter: parent.verticalCenter
                size: Tokens.appTool
                icon: root.preview ? "edit" : "visibility"
                label: root.preview ? I18n.tr("Edit %1", root.name) : I18n.tr("Preview %1", root.name)
                selected: root.preview
                onClicked: root.togglePreview()
            }
            CayButton {
                id: menuButton
                anchors.verticalCenter: parent.verticalCenter
                size: Tokens.appTool
                icon: "more_vert"
                label: I18n.tr("More for %1", root.name)
                selected: root.menuOpen
                onClicked: root.menuOpen ? popup.hide() : root.openMore()
            }
        }
    }
    function startRename() {
        renameInput.text = name;
        renaming = true;
        renameInput.forceActiveFocus();
        renameInput.selectAll();
    }

    // ── the text ──
    Flickable {
        id: flick
        anchors.top: header.bottom
        anchors.topMargin: Tokens.space3
        anchors.bottom: parent.bottom
        x: Tokens.space8
        width: parent.width - x - Tokens.space5
        contentHeight: column.height + Tokens.space8
        clip: true
        boundsBehavior: Flickable.StopAtBounds

        Column {
            id: column
            width: Math.min(flick.width - Tokens.space3, Tokens.notesColumn)
            spacing: Tokens.space4

            // Coral's summary.
            SummaryCard {
                width: parent.width
                visible: Notes.summary !== null && Notes.summary.path === root.path
                onInsertRequested: text => {
                    const lines = root.plain.split("\n");
                    const afterTitle = /^#\s/.test(lines[0] ?? "") ? 1 : 0;
                    const head = lines.slice(0, afterTitle).join("\n");
                    const rest = lines.slice(afterTitle).join("\n");
                    root.apply((head ? head + "\n\n" : "") + text.trim() + "\n\n" + rest.replace(/^\n+/, ""));
                    Notes.closeSummary();
                }
            }

            // Changed outside Reef while typing.
            Rectangle {
                visible: root.conflict !== ""
                width: parent.width
                height: Tokens.appTool + Tokens.space2 * 2
                radius: Tokens.radiusLg
                color: Colors.secondaryContainer
                Row {
                    x: Tokens.space4
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: Tokens.space2_5
                    Icon {
                        anchors.verticalCenter: parent.verticalCenter
                        name: "sync_problem"
                        size: Tokens.iconMd
                        color: Colors.on.secondaryContainer
                    }
                    StyledText {
                        anchors.verticalCenter: parent.verticalCenter
                        style: "labelLg"
                        color: Colors.on.secondaryContainer
                        text: I18n.tr("Changed outside Reef")
                    }
                }
                Row {
                    anchors.right: parent.right
                    anchors.rightMargin: Tokens.space2
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: Tokens.space2
                    ToneButton {
                        text: I18n.tr("Reload")
                        label: I18n.tr("Reload the version from outside Reef")
                        fill: Colors.surface
                        content: Colors.on.surface
                        onClicked: root.reloadTheirs()
                    }
                    ToneButton {
                        text: I18n.tr("Keep mine")
                        label: I18n.tr("Keep my version; the other goes to the trash")
                        tone: "accent"
                        onClicked: root.keepMine()
                    }
                }
            }

            // The preview (read-only): a task's box ticks it, a link opens.
            TextEdit {
                id: previewText
                visible: root.preview
                width: parent.width
                readOnly: true
                textFormat: TextEdit.RichText
                wrapMode: TextEdit.Wrap
                font: edit.font
                color: Colors.on.surface
                selectionColor: Qt.alpha(Colors.primary, 0.35)
                selectedTextColor: Colors.on.surface
                selectByMouse: true
                activeFocusOnTab: true
                text: root.previewHtml
                Accessible.role: Accessible.StaticText
                Accessible.name: root.name
                onLinkActivated: link => {
                    if (link.startsWith("task:")) {
                        const n = +link.slice(5);
                        const lines = root.plain.split("\n");
                        lines[n] = lines[n].replace(/^(\s*[-*+]\s+\[)([ xX])\]/, (m, a, c) => a + (c === " " ? "x" : " ") + "]");
                        root.apply(lines.join("\n"), edit.cursorPosition);
                    } else if (link.startsWith("note:")) {
                        Notes.openNamed(link.slice(5));
                    } else {
                        Qt.openUrlExternally(link);
                    }
                }
                Keys.onPressed: event => {
                    if ((event.modifiers & Qt.ControlModifier) && (event.modifiers & Qt.ShiftModifier) && event.key === Qt.Key_E) {
                        root.togglePreview();
                        event.accepted = true;
                    }
                }
                HoverHandler {
                    cursorShape: previewText.hoveredLink !== "" ? Qt.PointingHandCursor : Qt.ArrowCursor
                }
            }

            TextEdit {
                TypingSounds {}
                id: edit
                visible: !root.preview
                width: parent.width
                // Down to the end of the page, so a click below the text lands on its last line.
                height: Math.max(implicitHeight, flick.height - Tokens.space8 - y)
                textFormat: TextEdit.RichText
                wrapMode: TextEdit.Wrap
                font.family: root.mono ? Type.family("monoMd") : Type.family("bodyLg")
                font.pixelSize: root.bodySize
                color: Colors.on.surface
                selectionColor: Qt.alpha(Colors.primary, 0.35)
                selectedTextColor: Colors.on.surface
                selectByMouse: true
                persistentSelection: true
                activeFocusOnTab: true
                Accessible.role: Accessible.EditableText
                Accessible.name: root.name
                onTextChanged: {
                    if (root._rendering)
                        return;
                    const t = root.readEdit();
                    if (t === root.plain)
                        return;
                    root._remember();
                    root.plain = t;
                    saveTimer.restart();
                    // Restyle once the keystroke is done (not while an input method composes).
                    if (!inputMethodComposing)
                        Qt.callLater(root.render);
                }
                onInputMethodComposingChanged: if (!inputMethodComposing) Qt.callLater(root.render)
                onActiveFocusChanged: if (!activeFocus) root.save()
                onCursorRectangleChanged: {
                    const top = cursorRectangle.y + column.y + edit.y;
                    if (top < flick.contentY)
                        flick.contentY = top;
                    else if (top + cursorRectangle.height > flick.contentY + flick.height)
                        flick.contentY = top + cursorRectangle.height - flick.height;
                }
                Keys.onPressed: event => {
                    if ((event.modifiers & Qt.ControlModifier) && (event.modifiers & Qt.ShiftModifier) && event.key === Qt.Key_E) {
                        root.togglePreview();
                        event.accepted = true;
                    } else if (event.matches(StandardKey.Undo)) {
                        root.undo();
                        event.accepted = true;
                    } else if (event.matches(StandardKey.Redo) || (event.key === Qt.Key_Y && (event.modifiers & Qt.ControlModifier))) {
                        root.redo();
                        event.accepted = true;
                    } else if (event.matches(StandardKey.Save)) {
                        root.save();
                        event.accepted = true;
                    } else if (event.matches(StandardKey.Bold)) {
                        root.mark("**");
                        event.accepted = true;
                    } else if (event.matches(StandardKey.Italic)) {
                        root.mark("*");
                        event.accepted = true;
                    } else if ((event.modifiers & Qt.ControlModifier) && event.key === Qt.Key_E) {
                        root.mark("`");
                        event.accepted = true;
                    } else if ((event.modifiers & Qt.ControlModifier) && event.key === Qt.Key_K) {
                        root.linkIt();
                        event.accepted = true;
                    } else if (event.key === Qt.Key_Menu || (event.key === Qt.Key_F10 && (event.modifiers & Qt.ShiftModifier))) {
                        const r = edit.cursorRectangle;
                        root.openFormat(edit.mapToItem(root, r.x, r.y + r.height));
                        event.accepted = true;
                    }
                }

                // A click on a task's box ticks it; Ctrl+click opens a link or a wikilink.
                TapHandler {
                    acceptedButtons: Qt.LeftButton
                    gesturePolicy: TapHandler.DragThreshold
                    onTapped: (point, button) => {
                        const pos = edit.positionAt(point.position.x, point.position.y);
                        if (point.modifiers & Qt.ControlModifier) {
                            const link = MD.linkAt(root.plain, pos);
                            if (link?.url)
                                Qt.openUrlExternally(link.url);
                            else if (link?.note)
                                Notes.openNamed(link.note);
                            return;
                        }
                        const task = MD.taskAt(root.plain, pos);
                        if (task)
                            root.apply(root.plain.slice(0, task.at) + (task.done ? " " : "x") + root.plain.slice(task.at + 1), edit.cursorPosition);
                    }
                }
                // A right click opens the format menu (on the selection, or where it's clicked).
                TapHandler {
                    acceptedButtons: Qt.RightButton
                    onTapped: (point, button) => {
                        const pos = edit.positionAt(point.position.x, point.position.y);
                        if (edit.selectionStart === edit.selectionEnd || pos < edit.selectionStart || pos > edit.selectionEnd)
                            edit.cursorPosition = pos;
                        edit.forceActiveFocus();
                        root.openFormat(edit.mapToItem(root, point.position.x, point.position.y));
                    }
                }
                HoverHandler {
                    cursorShape: Qt.IBeamCursor
                }
            }
        }
    }

    // ── menus ──
    ContextMenuPopup {
        id: popup
        parent: root.QsWindow.window?.contentItem ?? root
        anchors.fill: parent
        z: 100
        Accessible.name: root.popupKind === "format" ? I18n.tr("Format") : I18n.tr("More for %1", root.name)
        onDismissed: if (root.popupKind === "format") edit.forceActiveFocus()
    }
}
