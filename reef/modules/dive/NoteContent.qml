import QtQuick
import qs.theme
import qs.services
import qs.components

// Dive's Quick note card: a few lines of text, saved (in Config) a moment after typing stops.
Rectangle {
    id: root
    width: parent?.width ?? 0
    height: Math.max(Tokens.diveNoteHeight, edit.implicitHeight + Tokens.space3 * 2)
    radius: Tokens.radiusLg
    color: Colors.surfaceContainerLow
    border.width: edit.activeFocus ? 2 : 0
    border.color: Colors.primary

    TextEdit {
        TypingSounds {}
        id: edit
        x: Tokens.space3
        y: Tokens.space3
        width: parent.width - Tokens.space3 * 2
        wrapMode: TextEdit.Wrap
        color: Colors.on.surface
        selectionColor: Colors.primaryContainer
        selectedTextColor: Colors.on.primaryContainer
        font: Type.font("bodyMd")
        activeFocusOnTab: true
        Accessible.role: Accessible.EditableText
        Accessible.name: I18n.tr("Quick note")
        Component.onCompleted: text = Dive.options.note
        onTextChanged: save.restart()
        Keys.onEscapePressed: event => { focus = false; event.accepted = true; }

        StyledText {
            visible: edit.text === ""
            style: "bodyMd"
            color: Colors.on.surfaceVariant
            text: I18n.tr("Jot something down")
        }
    }
    Timer {
        id: save
        interval: Tokens.notesSaveDelay
        onTriggered: if (edit.text !== Dive.options.note) Dive.setNote(edit.text)
    }
    Component.onDestruction: if (edit.text !== Dive.options.note) Dive.setNote(edit.text)
}
