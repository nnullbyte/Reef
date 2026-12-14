import QtQuick
import qs.theme
import qs.services
import qs.components

// Note home widget: a sticky note on a radius-xl card in the chosen container color. Type
// straight into it. It keeps its own text in the widget's options, or (source "notes")
// shows a note from Notes: one of the pinned notes (the first by default), whose file it
// edits (NoteFile: saved atomically a moment after typing stops; an outside change is
// loaded when nothing's unsaved, and otherwise the other version goes to the trash). It
// can't be typed in while editing home.
Rectangle {
    id: root

    property var options: ({})
    property string size: "medium"
    property bool interactive: true
    readonly property real outlineRadius: radius
    // Saves one of this widget's options (HomeWidget writes it to the layout).
    signal saveOption(string key, var value)

    readonly property string tone: options.color ?? "tertiary"
    // A note from Notes: its path inside the notes folder ("" when there's none to show).
    readonly property bool fromNotes: (options.source ?? "own") === "notes"
    readonly property string notePath: !fromNotes || !Notes.hasFolder ? "" : (options.note || Notes.pins[0] || "")
    readonly property string own: options.text ?? ""
    readonly property color ink: tone === "primary" ? Colors.on.primaryContainer
        : tone === "secondary" ? Colors.on.secondaryContainer : Colors.on.tertiaryContainer

    implicitWidth: Tokens.widgetNotesWidth
    implicitHeight: Tokens.widgetNotesHeight
    radius: Tokens.radiusXl
    color: tone === "primary" ? Colors.primaryContainer : tone === "secondary" ? Colors.secondaryContainer : Colors.tertiaryContainer

    // Keeps what's typed when the saved text comes back from Config.
    onOwnChanged: if (!root.fromNotes && !edit.activeFocus && edit.text !== own) edit.text = own
    onFromNotesChanged: if (!fromNotes) edit.text = own
    onNotePathChanged: if (fromNotes && notePath === "") edit.text = ""
    Component.onCompleted: if (!fromNotes) edit.text = own

    NoteFile {
        id: file
        path: root.notePath !== "" ? Notes.abs(root.notePath) : ""
        onOpened: edit.text = text
        onOutsideChange: t => {
            if (edit.text === file.text) {
                file.text = t;
                edit.text = t;
            } else {
                file.keepMine(edit.text, t);
            }
        }
    }

    function save() {
        saveTimer.stop();
        if (fromNotes) {
            if (notePath !== "" && file.ready && edit.text !== file.text)
                file.write(edit.text);
        } else if (edit.text !== own) {
            saveOption("text", edit.text);
        }
    }
    Timer {
        id: saveTimer
        interval: Tokens.notesSaveDelay
        onTriggered: root.save()
    }

    Icon {
        id: glyph
        x: Tokens.tilePadding
        y: Tokens.tilePadding
        name: "sticky_note_2"
        filled: true
        size: Tokens.iconSm
        color: root.ink
    }
    // The note's name, and a way into Notes.
    StyledText {
        visible: root.fromNotes
        anchors.left: glyph.right
        anchors.leftMargin: Tokens.space2
        anchors.right: openButton.left
        anchors.verticalCenter: glyph.verticalCenter
        elide: Text.ElideRight
        style: "labelLg"
        color: root.ink
        text: root.notePath !== "" ? Notes.nameOf(root.notePath) : !Notes.hasFolder ? I18n.tr("Choose a notes folder") : I18n.tr("Pin a note in Notes")
    }
    CayButton {
        id: openButton
        visible: root.fromNotes && root.interactive
        anchors.right: parent.right
        anchors.rightMargin: Tokens.tilePadding - Tokens.space1
        anchors.verticalCenter: glyph.verticalCenter
        size: Tokens.iconSm + Tokens.space3
        iconSize: Tokens.iconSm
        icon: "open_in_new"
        label: I18n.tr("Open in Notes")
        contentColor: root.ink
        onClicked: {
            root.save();
            Notes.open(root.notePath);
        }
    }

    Flickable {
        id: flick
        x: Tokens.tilePadding
        y: glyph.y + glyph.height + Tokens.space2
        width: parent.width - Tokens.tilePadding * 2
        height: parent.height - y - Tokens.tilePadding
        contentHeight: edit.implicitHeight
        clip: true
        boundsBehavior: Flickable.StopAtBounds
        interactive: root.interactive

        TextEdit {
            TypingSounds {}
            id: edit
            width: flick.width
            enabled: root.interactive && (!root.fromNotes || (root.notePath !== "" && file.ready))
            wrapMode: TextEdit.Wrap
            font: Type.font("bodyMd")
            color: root.ink
            selectionColor: Qt.alpha(root.ink, Tokens.widgetTrackOpacity)
            selectedTextColor: root.ink
            selectByMouse: true
            activeFocusOnTab: root.interactive
            Accessible.role: Accessible.EditableText
            Accessible.name: I18n.tr("Note")
            onTextChanged: if (activeFocus) saveTimer.restart()
            onActiveFocusChanged: {
                Home.typingNote = activeFocus;
                if (!activeFocus)
                    root.save();
            }
            // Escape stops typing; the desktop then gives the keyboard back to the windows.
            Keys.onEscapePressed: edit.focus = false
            Component.onDestruction: if (activeFocus) Home.typingNote = false
            onCursorRectangleChanged: {
                if (cursorRectangle.y < flick.contentY)
                    flick.contentY = cursorRectangle.y;
                else if (cursorRectangle.y + cursorRectangle.height > flick.contentY + flick.height)
                    flick.contentY = cursorRectangle.y + cursorRectangle.height - flick.height;
            }
        }
        StyledText {
            visible: edit.text === "" && !edit.activeFocus && (!root.fromNotes || root.notePath !== "")
            style: "bodyMd"
            color: root.ink
            opacity: Tokens.widgetSecondaryOpacity
            text: I18n.tr("Note")
        }
    }
}
