import QtQuick
import qs.theme
import qs.components

// The Notes editor's right-click menu (SURFACES.md → Notes → Editor): the inline marks
// (Bold, Italic, Strikethrough, Code, Link) as icon buttons, the current one selected;
// the line's style (Text, H1, H2, H3) as a segmented row; then Bulleted list, Numbered
// list, Checklist, Quote and Code block (the current one secondary-container); then Cut,
// Copy, Paste and Select all. Everything changes the Markdown as typed (markdown.js).
Rectangle {
    id: root

    required property var editor       // the NoteEditor: mark(), block(), linkIt(), fence(), edit
    property var marks: ({})
    property string block: "p"
    readonly property bool hasSelection: editor.edit.selectionStart !== editor.edit.selectionEnd
    signal closeRequested

    width: Tokens.appMenuWidth
    height: column.implicitHeight + Tokens.space2 * 2
    radius: Tokens.radiusLg
    color: Colors.surfaceContainerHigh
    Accessible.role: Accessible.PopupMenu
    Accessible.name: "Format"
    Keys.onEscapePressed: closeRequested()

    function run(f) {
        closeRequested();
        f();
    }
    function focusFirst() {
        marksRepeater.itemAt(0)?.forceActiveFocus();
    }

    Column {
        id: column
        x: Tokens.space2
        y: Tokens.space2
        width: parent.width - Tokens.space2 * 2
        spacing: Tokens.spaceHalf

        // ── inline ──
        Row {
            width: parent.width
            spacing: (width - Tokens.appTool * 5) / 4
            Repeater {
                id: marksRepeater
                model: [
                    { icon: "format_bold", label: "Bold", mark: "**" },
                    { icon: "format_italic", label: "Italic", mark: "*" },
                    { icon: "format_strikethrough", label: "Strikethrough", mark: "~~" },
                    { icon: "code", label: "Code", mark: "`" },
                    { icon: "link", label: "Link", mark: "" }
                ]
                CayButton {
                    required property var modelData
                    size: Tokens.appTool
                    icon: modelData.icon
                    label: modelData.label
                    selected: modelData.mark !== "" && !!root.marks[modelData.mark]
                    onClicked: root.run(() => modelData.mark !== "" ? root.editor.mark(modelData.mark) : root.editor.linkIt())
                }
            }
        }

        // ── the line's style ──
        Row {
            width: parent.width
            spacing: Tokens.spaceHalf
            bottomPadding: Tokens.space1
            Accessible.role: Accessible.Grouping
            Accessible.name: "Line style"
            Repeater {
                model: [
                    { kind: "p", text: "Text", label: "Body text" },
                    { kind: "h1", text: "H1", label: "Heading 1" },
                    { kind: "h2", text: "H2", label: "Heading 2" },
                    { kind: "h3", text: "H3", label: "Heading 3" }
                ]
                ToneButton {
                    required property var modelData
                    width: (column.width - Tokens.spaceHalf * 3) / 4
                    height: Tokens.appMenuRow
                    radius: root.block === modelData.kind ? height / 2 : Tokens.radiusMd
                    text: modelData.text
                    label: modelData.label
                    textStyle: "labelLg"
                    tone: root.block === modelData.kind ? "secondary" : "neutral"
                    neutralColor: Colors.surfaceContainerHighest
                    onClicked: root.run(() => root.editor.block(modelData.kind))
                }
            }
        }

        // ── blocks ──
        Repeater {
            model: [
                { icon: "format_list_bulleted", text: "Bulleted list", kind: "bullet" },
                { icon: "format_list_numbered", text: "Numbered list", kind: "number" },
                { icon: "checklist", text: "Checklist", kind: "task" },
                { icon: "format_quote", text: "Quote", kind: "quote" },
                { icon: "code_blocks", text: "Code block", kind: "" }
            ]
            MenuRow {
                required property var modelData
                icon: modelData.icon
                text: modelData.text
                current: modelData.kind !== "" && root.block === modelData.kind
                onTriggered: root.run(() => modelData.kind !== "" ? root.editor.block(modelData.kind) : root.editor.fence())
            }
        }

        Item {
            width: 1
            height: Tokens.space1
        }

        // ── clipboard ──
        Repeater {
            model: [
                { icon: "content_cut", text: "Cut", run: "cut", needs: "selection" },
                { icon: "content_copy", text: "Copy", run: "copy", needs: "selection" },
                { icon: "content_paste", text: "Paste", run: "paste", needs: "paste" },
                { icon: "select_all", text: "Select all", run: "selectAll", needs: "" }
            ]
            MenuRow {
                required property var modelData
                icon: modelData.icon
                text: modelData.text
                enabled: modelData.needs === "selection" ? root.hasSelection : modelData.needs === "paste" ? root.editor.edit.canPaste : true
                onTriggered: root.run(() => {
                    root.editor.edit[modelData.run]();
                    root.editor.edit.forceActiveFocus();
                })
            }
        }
    }

    component MenuRow: Item {
        id: row
        property string icon
        property string text
        property bool current: false
        signal triggered
        width: column.width
        height: Tokens.appMenuRow
        opacity: enabled ? 1 : Tokens.disabledOpacity
        activeFocusOnTab: enabled
        Accessible.role: Accessible.MenuItem
        Accessible.name: text
        Accessible.checkable: current
        Accessible.checked: current
        Keys.onReturnPressed: triggered()
        Keys.onSpacePressed: triggered()
        Rectangle {
            anchors.fill: parent
            radius: Tokens.radiusMd
            color: row.current ? Colors.secondaryContainer : "transparent"
            Rectangle {
                anchors.fill: parent
                radius: parent.radius
                color: Colors.on.surface
                opacity: rowMouse.containsMouse || row.activeFocus ? Tokens.stateHoverOpacity : 0
            }
        }
        Row {
            x: Tokens.space3
            anchors.verticalCenter: parent.verticalCenter
            spacing: Tokens.space3
            Icon {
                anchors.verticalCenter: parent.verticalCenter
                name: row.icon
                size: Tokens.appMenuIcon
                filled: row.current
                color: row.current ? Colors.on.secondaryContainer : Colors.on.surfaceVariant
            }
            StyledText {
                anchors.verticalCenter: parent.verticalCenter
                style: "bodyLg"
                color: row.current ? Colors.on.secondaryContainer : Colors.on.surface
                text: row.text
            }
        }
        MouseArea {
            id: rowMouse
            anchors.fill: parent
            enabled: row.enabled
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: row.triggered()
        }
    }
}
