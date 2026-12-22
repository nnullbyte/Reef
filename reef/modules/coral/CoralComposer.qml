import QtQuick
import QtQuick.Shapes
import Quickshell
import qs.theme
import qs.services
import qs.components

// The Coral app's prompt box: a tray (surface-container-low, radius-xl) with the project on its top
// edge, and in it the box itself (surface-container) with only what every message needs: the
// question (it grows to coral-composer-max, then scrolls; Enter asks, Shift+Enter starts a new
// line), + (files, a folder, commands, pictures), Speak, and Send (a round primary button; Stop
// while Coral works and nothing is typed: what's typed then reaches it at its next step). Waiting
// attachments sit over the question. Under the tray, quiet: the mode (Plan, Build, Auto, Allow
// everything) on the left; the model and a ring that shows how full the context is on the right.
// "/" lists commands and "@" files (CoralSuggest).
Item {
    id: root

    signal attachRequested
    signal menu(var model, var item, string side)
    signal modelMenu(var item)

    function focusField() {
        input.forceActiveFocus();
    }
    // Start the question for the user to finish.
    function prefill(text) {
        input.text = text;
        input.forceActiveFocus();
        input.cursorPosition = input.length;
    }
    // Put something in where the cursor is (a file from the side pane).
    function insert(text) {
        const p = input.cursorPosition, gap = p > 0 && !/\s/.test(input.text[p - 1]) ? " " : "";
        input.insert(p, gap + text + " ");
        input.forceActiveFocus();
    }
    // Escape: whether there was a list to close.
    function closeSuggestions() {
        if (!suggest.open)
            return false;
        _closed = true;
        return true;
    }
    function pickFolder() {
        FilePicker.open({ title: I18n.tr("Coral works in"), directory: true, folder: Coral.folder || Quickshell.env("HOME") }, paths => {
            if (paths.length > 0)
                setFolder(paths[0]);
        });
    }
    // A conversation keeps its folder: another one starts a new conversation.
    function setFolder(path) {
        path = String(path).replace(/^file:\/\//, "");
        if (Coral.messages.length > 0 && path !== Coral.folder)
            Coral.newChat(path);
        else
            Coral.setFolder(path);
        focusField();
    }

    readonly property bool typed: input.text.trim() !== "" || Coral.pending.some(a => a.ready)
    readonly property bool reading: Coral.pending.some(a => !a.ready && a.error === "")
    readonly property bool canSend: !reading && typed
    // Plain replies (another server, the cloud) can't be talked to while they come.
    readonly property bool stops: Coral.busy && !(canSend && CoralAgent.running)

    function send() {
        if (stops)
            return Coral.stop();
        if (!canSend)
            return;
        const text = input.text.trim();
        if (_own(text)) {
            input.text = "";
            return;
        }
        Coral.ask(input.text);
        input.text = "";
    }

    // ── modes ───────────────────────────────────────────────────
    readonly property var modes: ({
        plan: { icon: "visibility", text: I18n.tr("Plan"), about: I18n.tr("Looks and plans, changes nothing") },
        build: { icon: "construction", text: I18n.tr("Build"), about: I18n.tr("Works in the folder, asks where it matters") },
        auto: { icon: "bolt", text: I18n.tr("Auto"), about: I18n.tr("Goes on by itself inside the sandbox") },
        all: { icon: "lock_open", text: I18n.tr("Allow everything"), about: I18n.tr("Never asks, not even for the computer") }
    })
    function modeMenu() {
        const row = m => ({ icon: modes[m].icon, text: modes[m].text + " · " + modes[m].about, checked: Coral.agentMode === m ? true : undefined, run: () => Coral.setAgentMode(m) });
        return [["plan", "build", "auto"].map(row), [row("all")]];
    }

    // ── the project ─────────────────────────────────────────────
    readonly property string folderName: Coral.folder === "" ? "" : Coral.folder.replace(/\/+$/, "").split("/").pop() || Coral.folder
    function folderMenu() {
        const known = Coral.projects.filter(p => p.folder !== "").slice(0, 8);
        const out = [];
        if (known.length > 0)
            out.push(known.map(p => ({ icon: "folder", text: p.name, checked: p.folder === Coral.folder ? true : undefined, run: () => setFolder(p.folder) })));
        out.push([{ icon: "folder_open", text: I18n.tr("Another folder…"), run: () => pickFolder() }]
            .concat(Coral.folder !== "" ? [{ icon: "chat_bubble", text: I18n.tr("No project"), run: () => setFolder("") }] : []));
        return out;
    }

    // ── + ───────────────────────────────────────────────────────
    function plusMenu() {
        const out = [[{ icon: "attach_file", text: I18n.tr("Attach files…"), run: () => attachRequested() }]
            .concat(Coral.folder !== "" ? [{ icon: "alternate_email", text: I18n.tr("Mention a file"), run: () => { insert("@"); input.remove(input.cursorPosition - 1, input.cursorPosition); } }] : [])];
        if (Coral.agentAvailable)
            out.push([{ icon: "terminal", text: I18n.tr("Commands"), run: () => prefill("/") },
                { icon: "extension", text: I18n.tr("Skills and extensions"), run: () => Coral.appPage = "extras" }]);
        if (CoralImages.enabled && Coral.agentAvailable)
            out.push([{ icon: "brush", text: I18n.tr("Make an image"), run: () => prefill(I18n.tr("Make an image of ")) }]);
        return out;
    }

    // ── commands and files ──────────────────────────────────────
    // The app's own commands; the rest (/review…, and yours) go to the agent.
    readonly property var own: [
        { name: "plan", about: modes.plan.about, run: () => Coral.setAgentMode("plan") },
        { name: "build", about: modes.build.about, run: () => Coral.setAgentMode("build") },
        { name: "auto", about: modes.auto.about, run: () => Coral.setAgentMode("auto") },
        { name: "undo", about: I18n.tr("Take back what the last turn changed"), run: () => CoralWork.undo() },
        { name: "redo", about: I18n.tr("Put back what was undone"), run: () => CoralWork.redo() },
        { name: "compact", about: I18n.tr("Sum up the earlier part to make room"), run: () => CoralWork.compact() },
        { name: "remember", about: I18n.tr("Keep a fact for later conversations"), args: true, run: a => CoralWork.remember(a, Coral.folder !== "") },
        { name: "clear", about: I18n.tr("Start a new session here"), run: () => Coral.newChat(Coral.folder) },
        { name: "model", about: I18n.tr("Choose the model"), run: () => modelMenu(modelButton) }
    ]
    function _own(text) {
        const m = Coral.agentAvailable ? text.match(/^\/([\w-]+)(?:\s+([\s\S]*))?$/) : null;
        const c = m ? own.find(c => c.name === m[1]) : null;
        if (!c || (c.args && !m[2]) || (!c.args && m[2]) || (CoralWork.extras.commands ?? []).some(x => x.name === c.name))
            return false;
        c.run((m[2] ?? "").trim());
        return true;
    }
    property var fileHits: []
    property string _asked: ""
    // The word the cursor is at the end of.
    readonly property string word: input.text.slice(0, input.cursorPosition).match(/(?:^|\s)(\S*)$/)?.[1] ?? ""
    readonly property bool atCommand: Coral.agentAvailable && /^\/[\w:.-]*$/.test(input.text) && input.cursorPosition === input.length
    readonly property bool atFile: Coral.folder !== "" && word.startsWith("@")
    property bool _closed: false            // Escape, until the word changes
    onWordChanged: {
        _closed = false;
        if (atFile)
            findSoon.restart();
        else
            fileHits = [];
    }
    Timer {
        id: findSoon
        interval: Tokens.coralBeat / 4
        onTriggered: {
            const q = root.word.slice(1);
            root._asked = q;
            CoralWork.find(q, paths => {
                if (root.atFile && root._asked === q)
                    root.fileHits = paths;
            });
        }
    }
    readonly property var suggestions: {
        if (_closed || !input.activeFocus)
            return [];
        if (atCommand) {
            const q = input.text.slice(1).toLowerCase();
            const all = (CoralWork.extras.commands ?? []).map(c => ({ icon: "terminal", text: "/" + c.name, detail: c.description, value: c.name, name: c.name }))
                .concat(own.map(c => ({ icon: "prompt_suggestion", text: "/" + c.name, detail: c.about, value: c.name, name: c.name, now: !c.args })))
                .concat((CoralWork.extras.skills ?? []).filter(s => s.on).map(s => ({ icon: "school", text: "/" + s.name, detail: s.description, value: s.name, name: s.name })));
            return all.filter(c => c.name.toLowerCase().includes(q)).sort((a, b) => b.name.toLowerCase().startsWith(q) - a.name.toLowerCase().startsWith(q));
        }
        if (atFile)
            return fileHits.map(p => ({ icon: "description", text: p.split("/").pop(), detail: p.includes("/") ? p.slice(0, p.lastIndexOf("/")) : "", value: p, file: true }));
        return [];
    }
    function _pick(r) {
        if (r.file) {
            const end = input.cursorPosition, start = end - word.length;
            input.remove(start, end);
            input.insert(start, (/\s/.test(r.value) ? "@\"" + r.value + "\"" : "@" + r.value) + " ");
        } else {
            input.text = "/" + r.value + (r.now ? "" : " ");
            input.cursorPosition = input.length;
            if (r.now)
                send();
        }
    }

    implicitHeight: tray.height + Tokens.space1 + caption.height

    CoralSuggest {
        id: suggest
        z: 10
        anchors.bottom: tray.top
        anchors.bottomMargin: Tokens.space2
        rows: root.suggestions
        onPicked: r => root._pick(r)
    }

    Rectangle {
        id: tray
        width: parent.width
        height: (tab.visible ? tab.height + Tokens.space1 : 0) + box.height + Tokens.space1 * 2
        radius: Tokens.radiusCard
        color: Colors.surfaceContainerLow

        Item {
            id: tab
            visible: Coral.agentAvailable
            x: Tokens.space2
            y: Tokens.space1
            width: parent.width - Tokens.space2 * 2
            height: Tokens.coralControl
            CoralQuiet {
                id: folderButton
                icon: Coral.folder === "" ? "chat_bubble" : "folder"
                text: Coral.folder === "" ? I18n.tr("No project") : root.folderName
                label: Coral.folder === "" ? I18n.tr("No project. Work in a folder") : I18n.tr("Working in %1. Change the folder", Coral.folder)
                menu: true
                onClicked: root.menu(root.folderMenu(), folderButton, "above")
            }
            CoralQuiet {
                anchors.right: parent.right
                visible: (CoralAgent.changes?.files ?? 0) > 0
                icon: "difference"
                text: "+" + (CoralAgent.changes?.added ?? 0) + " −" + (CoralAgent.changes?.removed ?? 0)
                label: I18n.trn("%1 file changed", "%1 files changed", CoralAgent.changes?.files ?? 0)
                onClicked: {
                    Config.options.coral.workspace.tab = "changes";
                    Config.options.coral.workspace.pane = true;
                }
            }
        }

        Rectangle {
            id: box
            x: Tokens.space1
            anchors.bottom: parent.bottom
            anchors.bottomMargin: Tokens.space1
            width: parent.width - Tokens.space1 * 2
            height: column.implicitHeight + Tokens.space2 * 2
            radius: Tokens.radiusCard - Tokens.space1
            color: Colors.surfaceContainer
            border.width: 1
            border.color: input.activeFocus ? Colors.outline : Colors.outlineVariant

            MouseArea {
                anchors.fill: parent
                cursorShape: Qt.IBeamCursor
                onClicked: root.focusField()
            }

            Column {
                id: column
                x: Tokens.space2
                y: Tokens.space2
                width: parent.width - Tokens.space2 * 2
                spacing: Tokens.space2

                Flow {
                    x: Tokens.space1
                    width: parent.width - Tokens.space1 * 2
                    visible: Coral.pending.length > 0
                    spacing: Tokens.space2
                    Repeater {
                        model: Coral.pending
                        Item {
                            id: att
                            required property var modelData
                            readonly property bool image: modelData.kind === "image"
                            width: image ? Tokens.coralAppThumb : chipRow.implicitWidth + Tokens.space2 * 2
                            height: image ? Tokens.coralAppThumb : Tokens.coralControl
                            opacity: modelData.ready || modelData.error !== "" ? 1 : Tokens.disabledOpacity
                            Accessible.role: Accessible.StaticText
                            Accessible.name: modelData.name + (modelData.error ? ": " + modelData.error : modelData.ready ? "" : ", " + I18n.tr("reading"))

                            ShapeImage {
                                anchors.fill: parent
                                visible: att.image
                                shape: "squircle"
                                source: visible ? "file://" + att.modelData.path : ""
                                color: Colors.surfaceContainerHighest
                                icon: "image"
                                iconColor: Colors.on.surfaceVariant
                            }
                            Rectangle {
                                anchors.fill: parent
                                visible: !att.image
                                radius: Tokens.radiusSm
                                color: att.modelData.error ? Colors.errorContainer : Colors.surfaceContainerHigh
                                Row {
                                    id: chipRow
                                    anchors.verticalCenter: parent.verticalCenter
                                    x: Tokens.space2
                                    spacing: Tokens.space1
                                    Icon {
                                        anchors.verticalCenter: parent.verticalCenter
                                        name: att.modelData.error ? "error" : "description"
                                        size: Tokens.iconXs
                                        color: att.modelData.error ? Colors.on.errorContainer : Colors.on.surfaceVariant
                                    }
                                    StyledText {
                                        anchors.verticalCenter: parent.verticalCenter
                                        width: Math.min(implicitWidth, Tokens.coralMenuWidth)
                                        elide: Text.ElideMiddle
                                        style: "chipLabel"
                                        color: att.modelData.error ? Colors.on.errorContainer : Colors.on.surface
                                        text: att.modelData.error ? att.modelData.name + " · " + att.modelData.error : att.modelData.name
                                    }
                                    Item {
                                        width: Tokens.coralAppTool - Tokens.space2
                                        height: 1
                                    }
                                }
                            }
                            CoralToolButton {
                                anchors.right: parent.right
                                anchors.top: att.image ? parent.top : undefined
                                anchors.verticalCenter: att.image ? undefined : parent.verticalCenter
                                size: Tokens.coralAppTool - Tokens.space1
                                iconSize: Tokens.iconXs
                                icon: "close"
                                label: I18n.tr("Remove %1", att.modelData.name)
                                fill: att.image ? Colors.surfaceContainerHighest : Qt.alpha(Colors.surfaceContainerHighest, 0)
                                color: Colors.on.surface
                                onClicked: Coral.unattach(att.modelData.id)
                            }
                        }
                    }
                }

                Flickable {
                    id: scroller
                    x: Tokens.space2
                    width: parent.width - Tokens.space2 * 2
                    height: Math.min(input.implicitHeight, Tokens.coralComposerMax)
                    contentHeight: input.implicitHeight
                    clip: true
                    boundsBehavior: Flickable.StopAtBounds
                    function follow() {
                        const r = input.cursorRectangle;
                        if (r.y < contentY)
                            contentY = r.y;
                        else if (r.y + r.height > contentY + height)
                            contentY = r.y + r.height - height;
                    }

                    TextEdit {
                        TypingSounds {}
                        id: input
                        width: scroller.width
                        wrapMode: TextEdit.Wrap
                        font: Type.font("bodyMd")
                        color: Colors.on.surface
                        selectionColor: Colors.primaryContainer
                        selectedTextColor: Colors.on.primaryContainer
                        focus: true
                        Accessible.role: Accessible.EditableText
                        Accessible.name: I18n.tr("Ask Coral")
                        onCursorRectangleChanged: scroller.follow()
                        Keys.onPressed: event => {
                            const enter = (event.key === Qt.Key_Return || event.key === Qt.Key_Enter) && !(event.modifiers & Qt.ShiftModifier);
                            event.accepted = true;
                            if (suggest.open && (event.key === Qt.Key_Up || event.key === Qt.Key_Down))
                                suggest.move(event.key === Qt.Key_Up ? -1 : 1);
                            else if (suggest.open && (enter || event.key === Qt.Key_Tab))
                                suggest.take();
                            else if (enter)
                                root.send();
                            else
                                event.accepted = false;
                        }

                        StyledText {
                            visible: input.text === ""
                            style: "bodyMd"
                            color: Colors.on.surfaceVariant
                            text: CoralAgent.running ? I18n.tr("Add something while it works…") : Coral.messages.length > 0 ? I18n.tr("Ask a follow-up…")
                                : Coral.folder !== "" ? I18n.tr("Describe a task, / for commands, @ for files") : I18n.tr("Ask Coral…")
                        }
                    }
                }

                Item {
                    width: parent.width
                    height: Tokens.coralControl
                    CoralToolButton {
                        id: plus
                        size: Tokens.coralControl
                        icon: "add"
                        label: I18n.tr("Add files and more")
                        onClicked: root.menu(root.plusMenu(), plus, "above")
                    }
                    Row {
                        anchors.right: parent.right
                        spacing: Tokens.space1
                        CoralToolButton {
                            visible: CoralVoice.available
                            size: Tokens.coralControl
                            icon: "mic"
                            label: I18n.tr("Speak")
                            onClicked: CoralVoice.start()
                        }
                        CoralToolButton {
                            size: Tokens.coralControl
                            icon: root.stops ? "stop" : "arrow_upward"
                            filled: true
                            label: root.stops ? I18n.tr("Stop") : I18n.tr("Send")
                            enabledState: root.stops || root.canSend
                            fill: Colors.primary
                            color: Colors.on.primary
                            onClicked: root.send()
                        }
                    }
                }
            }
        }
    }

    // ── under it ────────────────────────────────────────────────
    Item {
        id: caption
        anchors.top: tray.bottom
        anchors.topMargin: Tokens.space1
        x: Tokens.space2
        width: parent.width - Tokens.space2 * 2
        height: Tokens.coralControl

        CoralQuiet {
            id: modeButton
            visible: Coral.agentOn
            icon: root.modes[Coral.agentMode]?.icon ?? ""
            text: root.modes[Coral.agentMode]?.text ?? ""
            label: I18n.tr("Mode: %1", text)
            menu: true
            style: "labelMd"
            ink: Coral.agentMode === "all" ? Colors.error : Colors.on.surfaceVariant
            onClicked: root.menu(root.modeMenu(), modeButton, "above")
        }
        Row {
            anchors.right: parent.right
            CoralQuiet {
                id: modelButton
                text: root.modelName
                label: I18n.tr("Model: %1", Coral.model || I18n.tr("default"))
                menu: true
                style: "labelMd"
                maxText: Math.max(Tokens.coralControl, caption.width - modeButton.width - ring.width - Tokens.space8)
                onClicked: root.modelMenu(modelButton)
            }
            Item {
                id: ring
                visible: CoralAgent.context !== null
                width: visible ? Tokens.coralControl : 0
                height: Tokens.coralControl
                readonly property real share: Math.min(1, (CoralAgent.context?.used ?? 0) / Math.max(1, CoralAgent.context?.ctx ?? 1))
                Spring {
                    id: fill
                    spec: Motion.spatialDefault
                    target: ring.share
                }
                activeFocusOnTab: visible
                Accessible.role: Accessible.ButtonMenu
                Accessible.name: I18n.tr("Context: %1% full", Math.round(share * 100))
                Keys.onReturnPressed: open()
                Keys.onSpacePressed: open()
                function open() {
                    const c = CoralAgent.context;
                    const k = n => n >= 1000 ? Math.round(n / 1000) + "K" : n;
                    root.menu([[{ icon: "data_usage", text: I18n.tr("%1 of %2 tokens · %3% full", k(c.used), k(c.ctx), Math.round(share * 100)), enabled: false }]
                        .concat(c.cached + c.read > 0 ? [{ icon: "cached", text: I18n.tr("%1% of the last prompt was already read", Math.round(c.cached / (c.cached + c.read) * 100)), enabled: false }] : []),
                        [{ icon: "compress", text: I18n.tr("Sum up the earlier part"), enabled: !Coral.busy, run: () => CoralWork.compact() }]], ring, "above");
                }
                Rectangle {
                    anchors.fill: parent
                    radius: Tokens.radiusSm
                    color: Qt.alpha(Colors.on.surface, ringMouse.containsMouse ? Tokens.stateHoverOpacity : 0)
                    border.width: ring.activeFocus ? 2 : 0
                    border.color: Colors.primary
                }
                Shape {
                    anchors.centerIn: parent
                    width: Tokens.coralContextRing
                    height: width
                    preferredRendererType: Shape.CurveRenderer
                    ShapePath {
                        strokeColor: Colors.surfaceContainerHighest
                        strokeWidth: Tokens.coralContextStroke
                        fillColor: "transparent"
                        PathAngleArc {
                            centerX: Tokens.coralContextRing / 2
                            centerY: centerX
                            radiusX: (Tokens.coralContextRing - Tokens.coralContextStroke) / 2
                            radiusY: radiusX
                            sweepAngle: 360
                        }
                    }
                    ShapePath {
                        strokeColor: ring.share > 0.75 ? Colors.error : Colors.primary
                        strokeWidth: Tokens.coralContextStroke
                        capStyle: ShapePath.RoundCap
                        fillColor: "transparent"
                        PathAngleArc {
                            centerX: Tokens.coralContextRing / 2
                            centerY: centerX
                            radiusX: (Tokens.coralContextRing - Tokens.coralContextStroke) / 2
                            radiusY: radiusX
                            startAngle: -90
                            sweepAngle: 360 * fill.value
                        }
                    }
                }
                MouseArea {
                    id: ringMouse
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: ring.open()
                }
            }
        }
    }
    // The model by its short name: the catalog's, or the last part of a provider's.
    readonly property string modelName: {
        const key = Coral.options?.chat === "coral" ? Coral.currentModel : Coral.model;
        if (key === "" || key === "default")
            return I18n.tr("Default model");
        return CoralEngine.catalog.find(m => m.key === key)?.name ?? key.split("/").pop();
    }
}
