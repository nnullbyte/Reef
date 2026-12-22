import QtQuick
import Quickshell.Widgets
import qs.theme
import qs.services
import qs.components

// One thing Coral's agent did, as a quiet line (coral-step): a small icon, what it did ("Read",
// "Edited", "Ran"), what on in mono, an edit's +/- and, unless it simply went well, how it went (a
// spinner, a block, an error). A press opens it: an edit's diff, or what the tool gave back. A
// command shows the end of its output while it runs, a subagent what it's doing.
// Asking: a card (surface-container-low, an outline in primary-container): what it wants and why,
// the diff or the command, and Allow, Always (saying what that covers), Don't, and a field to say
// what to do instead.
// Pictures (make_image, apps/CoralImages): while one is made, its live preview and steps under
// the line; then the picture (coral-image-chat, radius-lg) with Set as wallpaper and Open in Photos.
// Clicking it shows it fullscreen.
Item {
    id: root

    required property int index
    readonly property var msg: Coral.messages[index] ?? ({})
    readonly property bool asking: msg.state === "asking" && (msg.ask?.answered ?? "") === ""
    property bool open: false
    signal view(var paths, int at)

    readonly property var pictures: msg.images ?? []
    readonly property var progress: msg.state === "running" ? (msg.progress ?? null) : null
    readonly property bool showPicture: !asking && (pictures.length > 0 || (progress?.preview ?? "") !== "")
    implicitHeight: asking ? card.implicitHeight : col.implicitHeight

    readonly property var a: msg.args ?? {}
    readonly property string tool: msg.tool ?? ""
    readonly property bool mcp: tool.startsWith("mcp__")
    readonly property string workflowName: CoralImages.workflows.find(w => w.id === a.workflow)?.name ?? a.workflow ?? ""

    // icon, what it did, what on
    readonly property var look: {
        const short = p => String(p ?? "").replace(Coral.folder + "/", "");
        switch (tool) {
        case "read": case "read_file": return ["description", I18n.tr("Read"), short(a.path)];
        case "search": return ["search", a.pattern ? I18n.tr("Searched") : I18n.tr("Looked for"), a.pattern ? a.pattern + (a.files ? "  " + a.files : "") : a.files ?? ""];
        case "edit": case "edit_file": case "write_file": return ["edit", msg.state === "done" ? I18n.tr("Edited") : I18n.tr("Edit"), short(a.path)];
        case "shell": case "bash": return ["terminal", msg.state === "done" ? I18n.tr("Ran") : I18n.tr("Run"), String(a.command ?? "").split("\n")[0]];
        case "verify": return ["fact_check", I18n.tr("Checked with"), a.command ?? ""];
        case "agent": return ["smart_toy", a.role ?? "", String(a.task ?? "").split("\n")[0]];
        case "skill": return ["school", I18n.tr("Loaded the skill"), a.name ?? ""];
        case "remember": return ["bookmark_added", I18n.tr("Remembered"), a.fact ?? ""];
        case "web_search": return ["travel_explore", I18n.tr("Searched the web"), a.query ?? ""];
        case "fetch": case "web_fetch": return ["public", root.asking || msg.state === "denied" ? I18n.tr("Open") : I18n.tr("Read"), String(a.url ?? "").replace(/^https?:\/\/(www\.)?/, "")];
        case "todo": case "todo_write": return ["checklist", I18n.tr("Updated the plan"), ""];
        // From before: saved conversations still have them.
        case "list_dir": return ["folder_open", I18n.tr("Listed"), short(a.path || ".")];
        case "glob": return ["search", I18n.tr("Found"), a.pattern ?? ""];
        case "grep": return ["search", I18n.tr("Searched"), a.pattern ?? ""];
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
            const parts = tool.split("__");
            return ["extension", parts[1] ?? "", parts.slice(2).join("__")];
        }
        return ["build", tool, ""];
    }
    readonly property var stateLook: ({
        running: ["progress_activity", Colors.on.surfaceVariant, I18n.tr("running")],
        asking: ["help", Colors.primary, I18n.tr("waiting for you")],
        done: ["check", Colors.primary, I18n.tr("done")],
        denied: ["block", Colors.on.surfaceVariant, I18n.tr("not allowed")],
        error: ["error", Colors.error, I18n.tr("failed")]
    })
    readonly property string diff: msg.diff ?? ""
    readonly property string output: msg.state === "running" ? "" : (msg.result ?? "")
    readonly property bool canOpen: tool !== "info" && (diff !== "" || output !== "" || (a.command ?? "").includes("\n"))
    // The end of what a command writes as it runs, or a subagent's last steps.
    readonly property string live: msg.state !== "running" ? "" : (msg.subs ?? []).length > 0
        ? msg.subs.slice(-4).map(s => s.tool + "  " + String(s.args?.pattern ?? s.args?.path ?? s.args?.command ?? s.args?.files ?? s.args?.query ?? s.args?.url ?? "").split("\n")[0]).join("\n")
        : String(msg.output ?? "").replace(/\s+$/, "").split("\n").slice(-5).join("\n")

    Column {
        id: col
        visible: !root.asking
        width: parent.width
        spacing: Tokens.space1

        // ── the line ────────────────────────────────────────────
        Item {
            id: line
            width: parent.width
            height: Tokens.coralStep
            activeFocusOnTab: root.canOpen
            Accessible.role: Accessible.Button
            Accessible.name: root.look[1] + " " + root.look[2] + ", " + (root.stateLook[root.msg.state]?.[2] ?? "")
            Keys.onReturnPressed: if (root.canOpen) root.open = !root.open
            Keys.onSpacePressed: if (root.canOpen) root.open = !root.open
            Rectangle {
                anchors.fill: parent
                anchors.leftMargin: -Tokens.space1
                radius: Tokens.radiusSm
                color: Qt.alpha(Colors.on.surface, lineMouse.containsMouse && root.canOpen ? Tokens.stateHoverOpacity : 0)
                border.width: line.activeFocus ? 2 : 0
                border.color: Colors.primary
            }
            Row {
                id: content
                anchors.verticalCenter: parent.verticalCenter
                width: parent.width
                spacing: Tokens.space2
                Icon {
                    id: toolIcon
                    anchors.verticalCenter: parent.verticalCenter
                    name: root.look[0]
                    size: Tokens.iconXs
                    color: root.msg.state === "error" ? Colors.error : Colors.on.surfaceVariant
                }
                StyledText {
                    id: verb
                    anchors.verticalCenter: parent.verticalCenter
                    width: Math.min(implicitWidth, content.width - toolIcon.width - content.spacing)
                    elide: Text.ElideRight
                    style: "rowLabel"
                    color: Colors.on.surfaceVariant
                    text: root.look[1]
                }
                StyledText {
                    id: target
                    anchors.verticalCenter: parent.verticalCenter
                    visible: text !== ""
                    width: Math.min(implicitWidth, Math.max(0, content.width - toolIcon.width - verb.width - (counts.visible ? counts.implicitWidth + content.spacing : 0) - (state.visible ? state.width + content.spacing : 0) - content.spacing * 2))
                    elide: Text.ElideMiddle
                    style: "monoSm"
                    textFormat: Text.PlainText
                    color: Colors.on.surface
                    text: root.look[2]
                }
                StyledText {
                    id: counts
                    anchors.verticalCenter: parent.verticalCenter
                    visible: (root.msg.added ?? 0) + (root.msg.removed ?? 0) > 0
                    style: "monoSm"
                    color: Colors.on.surfaceVariant
                    text: "+" + (root.msg.added ?? 0) + " −" + (root.msg.removed ?? 0)
                }
                Icon {
                    id: state
                    anchors.verticalCenter: parent.verticalCenter
                    visible: root.tool !== "info" && (root.msg.state !== "done" || root.tool === "verify")
                    name: root.stateLook[root.msg.state]?.[0] ?? ""
                    size: Tokens.iconXs
                    color: root.stateLook[root.msg.state]?.[1] ?? Colors.on.surfaceVariant
                    RotationAnimator on rotation {
                        running: root.msg.state === "running" && !Motion.reduceMotion
                        from: 0
                        to: 360
                        loops: Animation.Infinite
                        duration: Tokens.coralBeat * 2 / Motion.speed
                    }
                }
            }
            MouseArea {
                id: lineMouse
                anchors.fill: parent
                hoverEnabled: true
                enabled: root.canOpen
                cursorShape: enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
                onClicked: root.open = !root.open
            }
        }

        // While it runs.
        Rectangle {
            visible: root.live !== ""
            x: Tokens.iconXs + Tokens.space2
            width: parent.width - x
            height: liveText.implicitHeight + Tokens.space2 * 2
            radius: Tokens.radiusSm
            color: Colors.surfaceContainerLow
            clip: true
            StyledText {
                id: liveText
                x: Tokens.space3
                y: Tokens.space2
                width: parent.width - Tokens.space3 * 2
                elide: Text.ElideRight
                style: "monoSm"
                textFormat: Text.PlainText
                color: Colors.on.surfaceVariant
                text: root.live
            }
        }

        // Opened.
        CoralDiff {
            visible: root.open && root.diff !== ""
            x: Tokens.iconXs + Tokens.space2
            width: parent.width - x
            text: visible ? root.diff : ""
            lines: 18
        }
        Rectangle {
            visible: root.open && root.diff === ""
            x: Tokens.iconXs + Tokens.space2
            width: parent.width - x
            height: Math.min(outText.implicitHeight, Tokens.coralComposerMax) + Tokens.space2 * 2
            radius: Tokens.radiusSm
            color: Colors.surfaceContainerLow
            clip: true
            Flickable {
                anchors.fill: parent
                anchors.margins: Tokens.space2
                contentHeight: outText.implicitHeight
                interactive: contentHeight > height + 1
                boundsBehavior: Flickable.StopAtBounds
                TextEdit {
                    id: outText
                    width: parent.width
                    readOnly: true
                    selectByMouse: true
                    wrapMode: TextEdit.WrapAnywhere
                    textFormat: TextEdit.PlainText
                    font: Type.font("monoSm")
                    color: Colors.on.surfaceVariant
                    selectionColor: Colors.primaryContainer
                    selectedTextColor: Colors.on.primaryContainer
                    text: !root.open ? "" : ((root.a.command ?? "").includes("\n") ? "$ " + root.a.command + "\n" : "") + root.output
                }
            }
        }

        // The picture it made (or the one being made), and what to do with it.
        Row {
            visible: root.showPicture
            height: Tokens.coralImageChat
            spacing: Tokens.space3
            Repeater {
                model: root.pictures.length > 0 ? root.pictures.slice(0, 4) : [root.progress?.preview ?? ""]
                Item {
                    id: pic
                    required property string modelData
                    required property int index
                    width: Math.min(Tokens.coralImageChat, img.implicitWidth > 0 ? Tokens.coralImageChat * img.implicitWidth / Math.max(1, img.implicitHeight) : Tokens.coralImageChat)
                    height: Tokens.coralImageChat
                    activeFocusOnTab: root.pictures.length > 0
                    Keys.onReturnPressed: root.view(root.pictures, index)
                    ClippingRectangle {
                        anchors.fill: parent
                        radius: Tokens.radiusLg
                        color: Colors.surfaceContainerHigh
                        border.width: pic.activeFocus ? 2 : 0
                        border.color: Colors.primary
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
                        onClicked: root.view(root.pictures, pic.index)
                    }
                    Accessible.role: Accessible.Graphic
                    Accessible.name: root.pictures.length > 0 ? I18n.tr("A picture Coral made") : I18n.tr("The picture being made")
                }
            }
            Column {
                visible: root.pictures.length > 0
                anchors.bottom: parent.bottom
                spacing: Tokens.space1
                CoralQuiet {
                    icon: "wallpaper"
                    text: I18n.tr("Set as wallpaper")
                    onClicked: Photos.setWallpaper(root.pictures[0])
                }
                CoralQuiet {
                    icon: "photo_library"
                    text: I18n.tr("Open in Photos")
                    onClicked: Photos.open(root.pictures[0])
                }
            }
        }
    }

    // ── asking ──────────────────────────────────────────────────
    Rectangle {
        id: card
        visible: root.asking
        width: parent.width
        implicitHeight: cardCol.implicitHeight + Tokens.space3 * 2
        radius: Tokens.radiusLg
        color: Colors.surfaceContainerLow
        border.width: 1
        border.color: Colors.primaryContainer
        Accessible.role: Accessible.Dialog
        Accessible.name: I18n.tr("Coral asks: %1 %2", root.look[1], root.look[2])

        Column {
            id: cardCol
            x: Tokens.space3
            y: Tokens.space3
            width: parent.width - Tokens.space3 * 2
            spacing: Tokens.space2

            Row {
                width: parent.width
                spacing: Tokens.space2
                Icon {
                    id: askIcon
                    anchors.verticalCenter: parent.verticalCenter
                    name: root.look[0]
                    size: Tokens.iconXs
                    color: Colors.primary
                }
                StyledText {
                    id: askVerb
                    anchors.verticalCenter: parent.verticalCenter
                    style: "tileLabel"
                    color: Colors.on.surface
                    text: root.look[1]
                }
                StyledText {
                    anchors.verticalCenter: parent.verticalCenter
                    width: parent.width - askVerb.width - askIcon.width - parent.spacing * 2
                    elide: Text.ElideMiddle
                    style: "monoSm"
                    textFormat: Text.PlainText
                    color: Colors.on.surface
                    text: root.look[2]
                }
            }
            StyledText {
                visible: text !== ""
                width: parent.width
                wrapMode: Text.Wrap
                style: "bodySm"
                color: Colors.on.surfaceVariant
                text: root.why(root.msg.ask?.why ?? "")
            }
            CoralDiff {
                width: parent.width
                text: root.asking ? root.msg.ask?.preview ?? "" : ""
            }

            Flow {
                width: parent.width
                spacing: Tokens.space2
                CoralPill {
                    icon: "check"
                    size: Tokens.coralControl
                    text: I18n.tr("Allow")
                    tone: "primary"
                    onClicked: CoralAgent.answer(root.index, "yes")
                }
                CoralPill {
                    size: Tokens.coralControl
                    text: root.always
                    tone: "tonal"
                    onClicked: CoralAgent.answer(root.index, "always")
                }
                CoralPill {
                    size: Tokens.coralControl
                    text: I18n.tr("Don't")
                    onClicked: CoralAgent.answer(root.index, "no")
                }
                CoralPill {
                    visible: (root.msg.ask?.rule ?? "") !== "" && !CoralAgent.computerTools.includes(root.tool)
                    size: Tokens.coralControl
                    text: I18n.tr("Always, everywhere")
                    label: I18n.tr("Always allow %1 in every folder", root.msg.ask?.rule ?? "")
                    onClicked: CoralAgent.answer(root.index, "save")
                }
            }
            Rectangle {
                width: parent.width
                height: Tokens.coralControl
                radius: Tokens.radiusSm
                color: Colors.surfaceContainer
                border.width: instead.activeFocus ? 2 : 0
                border.color: Colors.primary
                TextInput {
                    TypingSounds {}
                    id: instead
                    anchors.fill: parent
                    anchors.leftMargin: Tokens.space3
                    anchors.rightMargin: Tokens.space3
                    verticalAlignment: TextInput.AlignVCenter
                    clip: true
                    activeFocusOnTab: true
                    font: Type.font("rowLabel")
                    color: Colors.on.surface
                    selectionColor: Colors.primaryContainer
                    selectedTextColor: Colors.on.primaryContainer
                    Accessible.role: Accessible.EditableText
                    Accessible.name: I18n.tr("Say what to do instead")
                    onAccepted: if (text.trim() !== "") CoralAgent.answer(root.index, "no: " + text.trim())  // i18n: keep
                    StyledText {
                        anchors.verticalCenter: parent.verticalCenter
                        visible: instead.text === ""
                        style: "rowLabel"
                        color: Colors.on.surfaceVariant
                        text: I18n.tr("Say what to do instead")
                    }
                }
            }
        }
    }
    // What "always" covers, from the rule the daemon would keep.
    readonly property string always: {
        const m = String(msg.ask?.rule ?? "").match(/^(\w+)\(([\s\S]*)\)$/);
        if (CoralAgent.computerTools.includes(tool))
            return I18n.tr("Allow this for the conversation");
        if (!m)
            return I18n.tr("Always allow this tool");
        if (m[1] === "edit")
            return m[2] === "**" ? I18n.tr("Allow edits here") : I18n.tr("Always allow %1", m[2]);
        const what = m[2].replace(/ ?\*$/, "").split("\n")[0];
        return I18n.tr("Always allow %1", what.length > 28 ? what.slice(0, 27) + "…" : what);
    }
    function why(text) {
        const mine = text.match(/^Your rule (.*)$/);
        return mine ? I18n.tr("Your rule %1", mine[1]) : ({ "It's outside the folder": I18n.tr("It's outside the folder"), "It decides what may run here": I18n.tr("It decides what may run here"),
            "It's on this computer or its network": I18n.tr("It's on this computer or its network"),
            "Coral wrote this address itself, and the site gets to see all of it": I18n.tr("Coral wrote this address itself, and the site gets to see all of it"),
            "It runs outside the sandbox": I18n.tr("It runs outside the sandbox: with the network, and it can change anything"),
            "There's no sandbox on this computer": I18n.tr("There's no sandbox on this computer (bubblewrap isn't installed)"),
            "To check the changes": I18n.tr("To check the changes") })[text] ?? text;
    }
}
