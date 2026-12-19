import QtQuick
import Quickshell.Widgets
import qs.theme
import qs.services
import qs.components

// One thing Coral's agent did (apps/CoralFramework, agent mode): a row on surface-container
// (radius-lg) with the tool's icon, what it did ("Searched", "Read", "Ran"), what on (in
// mono) and how it went (a spinner while it runs, a check, a block when denied, an error).
// Clicking a finished row shows what the tool gave back.
// Asking: a card on surface-container-high with a primary-container outline: the edit or the
// command, its preview (a diff's lines tinted, coral-diff-line each), and Allow, Allow edits
// here (or commands, or this tool) and Don't.
// Pictures (make_image, apps/CoralImages): while one is made, its live preview and steps under
// the row; then the picture (coral-image-chat, radius-xl) with Set as wallpaper and Open in
// Photos beside it. Clicking the picture opens it in Photos.
Item {
    id: root

    required property int index
    readonly property var msg: Coral.messages[index] ?? ({})
    readonly property bool asking: msg.state === "asking" && (msg.ask?.answered ?? "") === ""
    property bool open: false

    readonly property var pictures: msg.images ?? []
    readonly property var progress: msg.state === "running" ? (msg.progress ?? null) : null
    readonly property bool showPicture: !asking && (pictures.length > 0 || (progress?.preview ?? "") !== "")
    implicitHeight: asking ? card.implicitHeight : rowBox.height + (open ? output.height + Tokens.space2 : 0)
        + (showPicture ? picBox.height + Tokens.space2 : 0)

    readonly property var a: msg.args ?? {}
    readonly property bool mcp: (msg.tool ?? "").startsWith("mcp__")
    readonly property bool computer: CoralAgent.computerTools.includes(msg.tool ?? "")
    readonly property string kindOf: msg.tool === "edit_file" || msg.tool === "write_file" ? "edit" : msg.tool === "bash" ? "exec" : mcp ? "mcp" : computer ? "computer" : "read"

    readonly property string workflowName: CoralImages.workflows.find(w => w.id === a.workflow)?.name ?? a.workflow ?? ""

    // icon, what it did, what on
    readonly property var look: {
        const t = msg.tool ?? "";
        const short = p => String(p ?? "").replace(Coral.folder + "/", "");
        switch (t) {
        case "read_file": return ["description", I18n.tr("Read"), short(a.path)];
        case "write_file": return ["edit_document", I18n.tr("Write"), short(a.path)];
        case "edit_file": return ["edit_document", I18n.tr("Edit"), short(a.path)];
        case "list_dir": return ["folder_open", I18n.tr("Listed"), short(a.path || ".")];
        case "glob": return ["search", I18n.tr("Found"), a.pattern ?? ""];
        case "grep": return ["search", I18n.tr("Searched"), "\"" + (a.pattern ?? "") + "\""];
        case "bash": return ["terminal", I18n.tr("Ran"), a.command ?? ""];
        case "web_fetch": return ["public", I18n.tr("Fetched"), a.url ?? ""];
        case "todo_write": return ["checklist", I18n.tr("Updated the plan"), ""];
        case "info": return ["info", msg.result ?? "", ""];
        case "make_image": {
            const p = root.progress;
            const what = (a.workflow ? a.workflow + " · " : "") + (a.width && a.height ? a.width + "×" + a.height : "");
            return ["brush", p && p.total > 0 ? I18n.tr("Making an image · step %1 of %2", p.step, p.total)
                : msg.state === "running" ? I18n.tr("Making an image") : I18n.tr("Made an image"), what];
        }
        case "image_workflows": return ["account_tree", I18n.tr("Looked at the image workflows"), ""];
        case "change_workflow": return ["account_tree", I18n.tr("Change the workflow"), workflowName];
        case "use_workflow": return ["account_tree", I18n.tr("Use the workflow"), workflowName];
        case "screenshot": return ["screenshot_monitor", I18n.tr("Looked at the screen"), a.monitor ?? ""];
        case "watch": return ["videocam", I18n.tr("Watched the screen"), I18n.tr("%1 s", a.seconds ?? 2)];
        case "windows": return ["select_window", I18n.tr("Listed the windows"), ""];
        case "focus_window": return ["select_window", I18n.tr("Focused a window"), a.address ?? ""];
        case "keyboard": return ["keyboard", a.text ? I18n.tr("Typed") : I18n.tr("Pressed"), a.text ?? a.keys ?? ""];
        case "pointer": return ["mouse", ({ move: I18n.tr("Moved the pointer"), click: I18n.tr("Clicked"), double_click: I18n.tr("Double-clicked"),
                right_click: I18n.tr("Right-clicked"), middle_click: I18n.tr("Middle-clicked"), drag: I18n.tr("Dragged"),
                scroll: I18n.tr("Scrolled") })[a.action] ?? a.action ?? "",
            a.action === "scroll" ? (a.direction ?? "") : a.action === "drag" ? a.x + ", " + a.y + " → " + a.to_x + ", " + a.to_y : (a.x ?? "") + ", " + (a.y ?? "")];
        }
        if (mcp) {
            const parts = t.split("__");
            return ["extension", parts[1] ?? "", parts.slice(2).join("__")];
        }
        return ["build", t, ""];
    }
    readonly property var stateLook: ({
        running: ["progress_activity", Colors.on.surfaceVariant, I18n.tr("running")],
        asking: ["help", Colors.primary, I18n.tr("waiting for you")],
        done: ["check", Colors.primary, I18n.tr("done")],
        denied: ["block", Colors.on.surfaceVariant, I18n.tr("not allowed")],
        error: ["error", Colors.error, I18n.tr("failed")]
    })

    // ── the row ─────────────────────────────────────────────────
    Rectangle {
        id: rowBox
        visible: !root.asking
        width: parent.width
        height: Math.max(Tokens.appTool, rowContent.implicitHeight + Tokens.space2 * 2)
        radius: Tokens.radiusLg
        color: Colors.surfaceContainer
        activeFocusOnTab: root.msg.tool !== "info"
        Accessible.role: Accessible.Button
        Accessible.name: root.look[1] + " " + root.look[2] + ", " + (root.stateLook[root.msg.state]?.[2] ?? "")
        Keys.onReturnPressed: root.open = !root.open
        Keys.onSpacePressed: root.open = !root.open
        border.width: activeFocus ? 2 : 0
        border.color: Colors.primary

        Row {
            id: rowContent
            x: Tokens.space3_5
            anchors.verticalCenter: parent.verticalCenter
            width: parent.width - Tokens.space3_5 * 2
            spacing: Tokens.space2_5
            Icon {
                id: toolIcon
                anchors.verticalCenter: parent.verticalCenter
                name: root.look[0]
                size: Tokens.iconSm
                color: Colors.on.surfaceVariant
            }
            StyledText {
                id: verb
                anchors.verticalCenter: parent.verticalCenter
                width: Math.min(implicitWidth, parent.width - toolIcon.width - stateIcon.width - parent.spacing * 3)
                elide: Text.ElideRight
                style: "bodyMd"
                color: Colors.on.surface
                text: root.look[1]
            }
            StyledText {
                anchors.verticalCenter: parent.verticalCenter
                width: Math.max(0, parent.width - toolIcon.width - verb.width - stateIcon.width - parent.spacing * 3)
                elide: Text.ElideMiddle
                style: "monoMd"
                color: Colors.on.surfaceVariant
                text: root.look[2]
            }
        }
        Icon {
            id: stateIcon
            anchors.right: parent.right
            anchors.rightMargin: Tokens.space3_5
            anchors.verticalCenter: parent.verticalCenter
            visible: root.msg.tool !== "info"
            name: root.stateLook[root.msg.state]?.[0] ?? ""
            size: Tokens.iconSm
            color: root.stateLook[root.msg.state]?.[1] ?? Colors.on.surfaceVariant
            RotationAnimator on rotation {
                running: root.msg.state === "running" && !Motion.reduceMotion
                from: 0
                to: 360
                loops: Animation.Infinite
                duration: Tokens.coralBeat * 2 / Motion.speed
            }
        }
        MouseArea {
            anchors.fill: parent
            enabled: (root.msg.result ?? "") !== "" && root.msg.tool !== "info"
            cursorShape: enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
            onClicked: root.open = !root.open
        }
    }

    // What the tool gave back.
    Rectangle {
        id: output
        visible: root.open && !root.asking
        y: rowBox.height + Tokens.space2
        width: parent.width
        height: Math.min(outText.implicitHeight, Tokens.coralComposerMax) + Tokens.space3 * 2
        radius: Tokens.radiusMd
        color: Colors.surfaceContainerLowest
        clip: true
        Flickable {
            anchors.fill: parent
            anchors.margins: Tokens.space3
            contentHeight: outText.implicitHeight
            boundsBehavior: Flickable.StopAtBounds
            TextEdit {
                id: outText
                width: parent.width
                readOnly: true
                selectByMouse: true
                wrapMode: TextEdit.WrapAnywhere
                textFormat: TextEdit.PlainText
                font: Type.font("monoMd")
                color: Colors.on.surfaceVariant
                text: root.open ? (root.msg.result ?? "") : ""
            }
        }
    }

    // The picture it made (or the one being made), and what to do with it.
    Row {
        id: picBox
        visible: root.showPicture
        y: rowBox.height + Tokens.space2 + (root.open ? output.height + Tokens.space2 : 0)
        height: Tokens.coralImageChat
        spacing: Tokens.space3
        Repeater {
            model: root.pictures.length > 0 ? root.pictures.slice(0, 4) : [root.progress?.preview ?? ""]
            Item {
                id: pic
                required property string modelData
                width: Math.min(Tokens.coralImageChat, img.implicitWidth > 0 ? Tokens.coralImageChat * img.implicitWidth / Math.max(1, img.implicitHeight) : Tokens.coralImageChat)
                height: Tokens.coralImageChat
                ClippingRectangle {
                    anchors.fill: parent
                    radius: Tokens.radiusXl
                    color: Colors.surfaceContainerHigh
                    Image {
                        id: img
                        anchors.fill: parent
                        source: pic.modelData !== "" ? "file://" + pic.modelData + (root.pictures.length > 0 ? "" : "?" + (root.progress?.tick ?? 0)) : ""
                        fillMode: Image.PreserveAspectCrop
                        sourceSize.height: Tokens.coralImageChat * 2
                        asynchronous: root.pictures.length > 0
                        cache: root.pictures.length > 0
                    }
                }
                MouseArea {
                    anchors.fill: parent
                    enabled: root.pictures.length > 0
                    cursorShape: Qt.PointingHandCursor
                    onClicked: Photos.open(pic.modelData)
                }
                Accessible.role: Accessible.Graphic
                Accessible.name: root.pictures.length > 0 ? I18n.tr("A picture Coral made") : I18n.tr("The picture being made")
            }
        }
        Column {
            visible: root.pictures.length > 0
            anchors.bottom: parent.bottom
            spacing: Tokens.space2
            CoralPill {
                icon: "wallpaper"
                text: I18n.tr("Set as wallpaper")
                tone: "tonal"
                onClicked: Photos.setWallpaper(root.pictures[0])
            }
            CoralPill {
                icon: "photo_library"
                text: I18n.tr("Open in Photos")
                onClicked: Photos.open(root.pictures[0])
            }
        }
    }

    // ── asking ──────────────────────────────────────────────────
    Rectangle {
        id: card
        visible: root.asking
        width: parent.width
        implicitHeight: cardCol.implicitHeight + Tokens.space5 * 2
        radius: Tokens.radiusXl
        color: Colors.surfaceContainerHigh
        border.width: 2
        border.color: Colors.primaryContainer
        Accessible.role: Accessible.Dialog
        Accessible.name: I18n.tr("Coral asks: %1 %2", root.look[1], root.look[2])

        Column {
            id: cardCol
            x: Tokens.space5
            y: Tokens.space5
            width: parent.width - Tokens.space5 * 2
            spacing: Tokens.space3

            Row {
                width: parent.width
                spacing: Tokens.space2_5
                Icon {
                    anchors.verticalCenter: parent.verticalCenter
                    name: root.look[0]
                    filled: true
                    size: Tokens.iconMd
                    color: Colors.primary
                }
                StyledText {
                    id: askVerb
                    anchors.verticalCenter: parent.verticalCenter
                    style: "titleMdEmphasized"
                    color: Colors.on.surface
                    text: root.look[1]
                }
                StyledText {
                    anchors.verticalCenter: parent.verticalCenter
                    width: parent.width - askVerb.width - Tokens.iconMd - parent.spacing * 2
                    elide: Text.ElideMiddle
                    style: "monoLg"
                    color: Colors.on.surface
                    text: root.look[2]
                }
            }

            // The preview: a diff for edits, the command for bash.
            Rectangle {
                width: parent.width
                height: Math.min(lines.contentHeight, Tokens.coralDiffLine * 14) + Tokens.space2 * 2
                radius: Tokens.radiusMd
                color: Colors.surfaceContainerLowest
                clip: true
                ListView {
                    id: lines
                    anchors.fill: parent
                    anchors.topMargin: Tokens.space2
                    anchors.bottomMargin: Tokens.space2
                    boundsBehavior: Flickable.StopAtBounds
                    model: root.asking ? (root.msg.ask?.preview ?? "").split("\n").filter(l => !l.startsWith("---") && !l.startsWith("+++")) : []
                    delegate: Rectangle {
                        required property string modelData
                        readonly property string mark: modelData.charAt(0)
                        width: lines.width
                        height: Tokens.coralDiffLine
                        color: mark === "-" ? Qt.alpha(Colors.error, Tokens.coralDiffTintOpacity)
                            : mark === "+" ? Qt.alpha(Colors.primary, Tokens.coralDiffTintOpacity) : "transparent"
                        StyledText {
                            x: Tokens.space3_5
                            anchors.verticalCenter: parent.verticalCenter
                            width: parent.width - Tokens.space3_5 * 2
                            elide: Text.ElideRight
                            style: "monoMd"
                            color: parent.mark === "-" ? Colors.error : parent.mark === "+" ? Colors.on.surface
                                : parent.mark === "@" ? Colors.tertiary : Colors.on.surfaceVariant
                            text: parent.modelData
                        }
                    }
                }
            }

            Flow {
                width: parent.width
                spacing: Tokens.space2
                CoralPill {
                    icon: "check"
                    text: I18n.tr("Allow")
                    tone: "primary"
                    onClicked: CoralAgent.answer(root.index, "yes")
                }
                CoralPill {
                    text: root.kindOf === "edit" ? I18n.tr("Allow edits here") : root.kindOf === "exec" ? I18n.tr("Allow commands here")
                        : root.kindOf === "computer" ? I18n.tr("Allow this for the conversation") : I18n.tr("Always allow this tool")
                    tone: "tonal"
                    onClicked: CoralAgent.answer(root.index, "always")
                }
                CoralPill {
                    text: I18n.tr("Don't")
                    onClicked: CoralAgent.answer(root.index, "no")
                }
            }
        }
    }
}
