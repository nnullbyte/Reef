import QtQuick
import qs.theme
import qs.services
import qs.components

// Note home widget: a sticky note on a radius-xl card in the chosen container color. Type
// straight into it; the text is kept in the widget's options (saved a moment after typing
// stops, and when it loses the keyboard). It can't be typed in while editing home.
Rectangle {
    id: root

    property var options: ({})
    property string size: "medium"
    property bool interactive: true
    readonly property real outlineRadius: radius
    // Saves one of this widget's options (HomeWidget writes it to the layout).
    signal saveOption(string key, var value)

    readonly property string tone: options.color ?? "tertiary"
    readonly property color ink: tone === "primary" ? Colors.on.primaryContainer
        : tone === "secondary" ? Colors.on.secondaryContainer : Colors.on.tertiaryContainer

    implicitWidth: Tokens.widgetNotesWidth
    implicitHeight: Tokens.widgetNotesHeight
    radius: Tokens.radiusXl
    color: tone === "primary" ? Colors.primaryContainer : tone === "secondary" ? Colors.secondaryContainer : Colors.tertiaryContainer

    // Keeps what's typed when the saved text comes back from Config.
    onOptionsChanged: if (!edit.activeFocus && edit.text !== (options.text ?? "")) edit.text = options.text ?? ""
    Component.onCompleted: edit.text = options.text ?? ""

    function save() {
        saveTimer.stop();
        if (edit.text !== (options.text ?? ""))
            saveOption("text", edit.text);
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
            id: edit
            width: flick.width
            enabled: root.interactive
            wrapMode: TextEdit.Wrap
            font: Type.font("bodyMd")
            color: root.ink
            selectionColor: Qt.alpha(root.ink, Tokens.widgetTrackOpacity)
            selectedTextColor: root.ink
            selectByMouse: true
            activeFocusOnTab: root.interactive
            Accessible.role: Accessible.EditableText
            Accessible.name: "Note"
            onTextChanged: if (activeFocus) saveTimer.restart()
            onActiveFocusChanged: if (!activeFocus) root.save()
            onCursorRectangleChanged: {
                if (cursorRectangle.y < flick.contentY)
                    flick.contentY = cursorRectangle.y;
                else if (cursorRectangle.y + cursorRectangle.height > flick.contentY + flick.height)
                    flick.contentY = cursorRectangle.y + cursorRectangle.height - flick.height;
            }
        }
        StyledText {
            visible: edit.text === "" && !edit.activeFocus
            style: "bodyMd"
            color: root.ink
            opacity: Tokens.widgetSecondaryOpacity
            text: "Note"
        }
    }
}
