import QtQuick
import Quickshell
import qs.theme
import qs.services
import qs.components

// One message in the Coral app's conversation.
//   A question: on the right in a surface-container bubble (radius-lg, the corner by the edge
//   coral-bubble-tail), its images as squircle thumbnails and its files as chips above it.
//   Hovering shows Copy and Edit; Edit swaps the bubble for a field (Enter asks again from
//   there, Escape leaves it).
//   A reply: on the surface, Markdown (selectable), its code in blocks (CoralCode), with what the model thought folded
//   above it, the actions Coral offers, and on hover Copy, Regenerate (the last reply) and
//   the model it came from. Errors read in `error`.
Item {
    id: root

    required property int index
    readonly property var msg: Coral.messages[index] ?? ({})
    readonly property bool mine: msg.role === "user"
    readonly property bool last: index === Coral.messages.length - 1
    readonly property bool streaming: last && !mine && Coral.busy
    // The model shows only where it isn't the one of the reply before.
    readonly property bool newModel: {
        for (let i = index - 1; i >= 0; i--)
            if (Coral.messages[i]?.role === "assistant" && Coral.messages[i]?.model)
                return Coral.messages[i].model !== msg.model;
        return true;
    }
    // The answer cut at its fenced code: [{ code, text, language }].
    readonly property var blocks: {
        if (mine || (msg.text ?? "") === "")
            return [];
        if (msg.error)
            return [{ code: false, text: msg.text, language: "" }];
        const out = [];
        let words = [], code = null, fence = "";
        const flush = () => {
            if (words.join("").trim() !== "")
                out.push({ code: false, text: words.join("\n").replace(/^\n+|\s+$/g, ""), language: "" });
            words = [];
        };
        for (const line of msg.text.split("\n")) {
            const m = line.match(/^\s*(`{3,}|~{3,})\s*([\w+#.-]*)/);
            if (code === null && m) {
                flush();
                fence = m[1];
                code = { code: true, text: [], language: m[2].toLowerCase() };
            } else if (code !== null && m && m[1].startsWith(fence) && m[2] === "") {
                out.push(Object.assign(code, { text: code.text.join("\n") }));
                code = null;
            } else {
                (code !== null ? code.text : words).push(line);
            }
        }
        // Still being written.
        if (code !== null)
            out.push(Object.assign(code, { text: code.text.join("\n") }));
        flush();
        return out;
    }
    property bool editing: false
    property bool showThought: false

    implicitHeight: column.implicitHeight

    HoverHandler {
        id: hover
    }

    Column {
        id: column
        width: parent.width
        spacing: Tokens.space2

        // ── attachments (questions) ──
        Flow {
            width: parent.width
            visible: root.mine && (root.msg.files ?? []).length > 0
            layoutDirection: Qt.RightToLeft
            spacing: Tokens.space2
            Repeater {
                model: root.mine ? root.msg.files ?? [] : []
                AttachmentChip {
                    required property var modelData
                    file: modelData
                }
            }
        }

        // ── the question ──
        Item {
            width: parent.width
            height: root.editing ? editBox.height : bubble.height
            visible: root.mine && ((root.msg.text ?? "") !== "" || root.editing)

            // Beside the bubble, on hover.
            Row {
                visible: !root.editing
                anchors.right: bubble.left
                anchors.rightMargin: Tokens.space1
                anchors.verticalCenter: bubble.verticalCenter
                opacity: hover.hovered || copyButton.activeFocus || editButton.activeFocus ? 1 : 0
                CoralToolButton {
                    id: copyButton
                    iconSize: Tokens.iconXs
                    icon: "content_copy"
                    label: I18n.tr("Copy")
                    onClicked: Quickshell.clipboardText = root.msg.text ?? ""
                }
                CoralToolButton {
                    id: editButton
                    visible: !root.msg.steered && !Coral.busy
                    iconSize: Tokens.iconXs
                    icon: "edit"
                    label: I18n.tr("Edit and ask again")
                    onClicked: {
                        editor.text = root.msg.text ?? "";
                        root.editing = true;
                        editor.forceActiveFocus();
                        editor.cursorPosition = editor.length;
                    }
                }
            }
            Rectangle {
                id: bubble
                visible: !root.editing
                anchors.right: parent.right
                width: Math.min(parent.width - Tokens.coralAppTool * 2 - Tokens.space1, Tokens.coralAppBubbleWidth, question.implicitWidth + Tokens.space3 * 2)
                height: question.implicitHeight + Tokens.space2 * 2
                color: Colors.surfaceContainer
                topLeftRadius: Tokens.radiusLg
                topRightRadius: Tokens.radiusLg
                bottomLeftRadius: Tokens.radiusLg
                bottomRightRadius: Tokens.coralBubbleTail

                TextEdit {
                    TypingSounds {}
                    id: question
                    x: Tokens.space3
                    y: Tokens.space2
                    width: Math.min(implicitWidth, Math.min(root.width - Tokens.coralAppTool * 2 - Tokens.space1, Tokens.coralAppBubbleWidth) - Tokens.space3 * 2)
                    readOnly: true
                    selectByMouse: true
                    wrapMode: TextEdit.Wrap
                    textFormat: TextEdit.PlainText
                    font: Type.font("bodyMd")
                    color: Colors.on.surface
                    selectionColor: Colors.primaryContainer
                    selectedTextColor: Colors.on.primaryContainer
                    text: root.mine ? root.msg.text ?? "" : ""
                }
            }

            Rectangle {
                id: editBox
                visible: root.editing
                width: parent.width
                height: editor.implicitHeight + Tokens.space3 * 2 + editButtons.height + Tokens.space2
                radius: Tokens.radiusLg
                color: Colors.surfaceContainerHigh
                border.width: 2
                border.color: Colors.primary

                TextEdit {
                    TypingSounds {}
                    id: editor
                    x: Tokens.space4
                    y: Tokens.space3
                    width: parent.width - Tokens.space4 * 2
                    wrapMode: TextEdit.Wrap
                    font: Type.font("bodyMd")
                    color: Colors.on.surface
                    selectionColor: Colors.primaryContainer
                    selectedTextColor: Colors.on.primaryContainer
                    Accessible.role: Accessible.EditableText
                    Accessible.name: I18n.tr("Edit the question")
                    Keys.onPressed: event => {
                        if ((event.key === Qt.Key_Return || event.key === Qt.Key_Enter) && !(event.modifiers & Qt.ShiftModifier)) {
                            root.save();
                            event.accepted = true;
                        } else if (event.key === Qt.Key_Escape) {
                            root.editing = false;
                            event.accepted = true;
                        }
                    }
                }
                Row {
                    id: editButtons
                    anchors.right: parent.right
                    anchors.rightMargin: Tokens.space3
                    anchors.bottom: parent.bottom
                    anchors.bottomMargin: Tokens.space3
                    spacing: Tokens.space2
                    PillButton {
                        text: I18n.tr("Cancel")
                        onClicked: root.editing = false
                    }
                    PillButton {
                        accent: true
                        text: I18n.tr("Ask")
                        onClicked: root.save()
                    }
                }
            }
        }

        // ── the reply ──
        // What the model thought, folded.
        Item {
            width: thoughtRow.implicitWidth
            height: thoughtRow.implicitHeight
            visible: !root.mine && (root.msg.reasoning ?? "") !== ""
            activeFocusOnTab: visible
            Accessible.role: Accessible.Button
            Accessible.name: root.showThought ? I18n.tr("Hide the thinking") : I18n.tr("Show the thinking")
            Keys.onReturnPressed: root.showThought = !root.showThought
            Keys.onSpacePressed: root.showThought = !root.showThought
            Row {
                id: thoughtRow
                spacing: Tokens.space1
                Icon {
                    anchors.verticalCenter: parent.verticalCenter
                    name: root.showThought ? "expand_more" : "chevron_right"
                    size: Tokens.iconXs
                    color: Colors.on.surfaceVariant
                }
                StyledText {
                    anchors.verticalCenter: parent.verticalCenter
                    style: "rowLabel"
                    color: Colors.on.surfaceVariant
                    text: root.streaming && (root.msg.text ?? "") === "" ? I18n.tr("Thinking…") : I18n.tr("Thought it through")
                }
            }
            MouseArea {
                anchors.fill: parent
                cursorShape: Qt.PointingHandCursor
                onClicked: root.showThought = !root.showThought
            }
        }
        Rectangle {
            width: parent.width
            height: thought.implicitHeight + Tokens.space3 * 2
            visible: !root.mine && root.showThought && (root.msg.reasoning ?? "") !== ""
            radius: Tokens.radiusSm
            color: Colors.surfaceContainerLow
            TextEdit {
                TypingSounds {}
                id: thought
                x: Tokens.space4
                y: Tokens.space3
                width: parent.width - Tokens.space4 * 2
                readOnly: true
                selectByMouse: true
                wrapMode: TextEdit.Wrap
                font: Type.font("bodySm")
                color: Colors.on.surfaceVariant
                text: root.msg.reasoning ?? ""
            }
        }

        // Before the first word: three dots that rise in turn.
        Row {
            visible: root.streaming && (root.msg.text ?? "") === "" && (root.msg.reasoning ?? "") === ""
            spacing: Tokens.space1
            Accessible.role: Accessible.StaticText
            Accessible.name: I18n.tr("Coral is thinking")
            Repeater {
                model: 3
                Rectangle {
                    required property int index
                    width: Tokens.space2
                    height: width
                    radius: Tokens.pill(width)
                    color: Colors.on.surfaceVariant
                    transform: Translate {
                        y: dot.value
                    }
                    Spring {
                        id: dot
                        spec: Motion.spatialBouncy
                        target: 0
                    }
                    Timer {
                        interval: Tokens.coralBeat / Motion.speed
                        repeat: true
                        running: parent.visible && !Motion.reduceMotion
                        triggeredOnStart: true
                        onTriggered: lift.restart()
                    }
                    Timer {
                        id: lift
                        interval: Math.max(1, Motion.stagger(index * 4))
                        onTriggered: dot.kick(-Tokens.space1)
                    }
                }
            }
        }

        // The words, and the code between them.
        Repeater {
            model: root.mine ? 0 : root.blocks.length
            Loader {
                id: block
                required property int index
                readonly property var b: root.blocks[index] ?? ({ code: false, text: "", language: "" })
                width: column.width
                sourceComponent: b.code ? codeBlock : words
                Component {
                    id: codeBlock
                    CoralCode {
                        width: block.width
                        text: block.b.text
                        language: block.b.language
                    }
                }
                Component {
                    id: words
                    TextEdit {
                        width: block.width
                        readOnly: true
                        selectByMouse: true
                        wrapMode: TextEdit.Wrap
                        textFormat: root.msg.error ? TextEdit.PlainText : TextEdit.MarkdownText
                        font: Type.font("bodyMd")
                        color: root.msg.error ? Colors.error : Colors.on.surface
                        selectionColor: Colors.primaryContainer
                        selectedTextColor: Colors.on.primaryContainer
                        text: block.b.text
                        onLinkActivated: link => Qt.openUrlExternally(link)
                        Accessible.role: Accessible.StaticText
                        Accessible.name: text
                    }
                }
            }
        }

        Flow {
            width: parent.width
            visible: !root.mine && (root.msg.actions ?? []).length > 0
            spacing: Tokens.space2
            Repeater {
                model: root.mine ? [] : root.msg.actions ?? []
                CoralPill {
                    required property var modelData
                    required property int index
                    size: Tokens.coralControl
                    tone: index === 0 ? "tonal" : "neutral"
                    text: modelData.label
                    onClicked: Coral.runAction(modelData)
                }
            }
        }

        // ── tools, on hover (always for the last reply) ──
        Row {
            // What Coral says between two steps has none.
            visible: !root.mine && (root.last || root.msg.error || Coral.messages[root.index + 1]?.role === "user") && !root.streaming
            spacing: Tokens.spaceHalf
            opacity: hover.hovered || root.last ? 1 : 0

            CoralToolButton {
                iconSize: Tokens.iconXs
                icon: "content_copy"
                label: I18n.tr("Copy")
                onClicked: Quickshell.clipboardText = root.msg.text ?? ""
            }
            CoralToolButton {
                visible: root.last
                iconSize: Tokens.iconXs
                icon: "refresh"
                label: I18n.tr("Ask again")
                onClicked: Coral.regenerate()
            }
            StyledText {
                anchors.verticalCenter: parent.verticalCenter
                visible: (root.msg.model ?? "") !== "" && root.newModel && root.msg.model !== "default"
                leftPadding: Tokens.space1
                style: "monoSm"
                color: Colors.on.surfaceVariant
                text: (root.msg.model ?? "").split("/").pop()
            }
        }
    }

    function save() {
        if (editor.text.trim() === "")
            return;
        editing = false;
        Coral.edit(index, editor.text);
    }

    // An attachment: an image as a thumbnail, a file as a chip with its name.
    component AttachmentChip: Item {
        id: chip
        property var file: ({})
        width: file.kind === "image" ? Tokens.coralAppThumb : fileRow.implicitWidth + Tokens.space3 * 2
        height: file.kind === "image" ? Tokens.coralAppThumb : Tokens.chipHeight
        Accessible.role: Accessible.StaticText
        Accessible.name: (file.kind === "image" ? "Image " : "File ") + (file.name ?? "")

        ShapeImage {
            anchors.fill: parent
            visible: chip.file.kind === "image"
            shape: "squircle"
            source: visible ? "file://" + chip.file.path : ""
            color: Colors.surfaceContainerHigh
            icon: "image"
            iconColor: Colors.on.surfaceVariant
        }
        Rectangle {
            anchors.fill: parent
            visible: chip.file.kind !== "image"
            radius: Tokens.pill(height)
            color: Colors.surfaceContainerHigh
            Row {
                id: fileRow
                anchors.centerIn: parent
                spacing: Tokens.space1
                Icon {
                    anchors.verticalCenter: parent.verticalCenter
                    name: "description"
                    size: Tokens.iconSm
                    color: Colors.on.surfaceVariant
                }
                StyledText {
                    anchors.verticalCenter: parent.verticalCenter
                    width: Math.min(implicitWidth, Tokens.coralMenuWidth)
                    elide: Text.ElideMiddle
                    style: "chipLabel"
                    color: Colors.on.surface
                    text: chip.file.name ?? ""
                }
            }
        }
    }
}
