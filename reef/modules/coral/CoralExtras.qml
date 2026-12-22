import QtQuick
import Quickshell
import qs.theme
import qs.services
import qs.components

// The Coral app's Extensions page: what Coral can use, for the shown session's project (its own files
// come with it) and everywhere. One part at a time: Skills, Commands, Subagents, Rules, Hooks, MCP
// servers, Plugins, Memory and Permissions. They're plain files (coral/coral/extras.py), so a press
// opens one; MCP servers, plugins, memory and permission rules are added and removed here.
Flickable {
    id: root

    contentHeight: col.implicitHeight + Tokens.space8
    clip: true
    boundsBehavior: Flickable.StopAtBounds
    Component.onCompleted: CoralWork.refresh()

    readonly property var have: CoralWork.extras
    property string part: "skills"
    readonly property var parts: [
        { id: "skills", icon: "school", text: I18n.tr("Skills"), about: I18n.tr("Instructions for one kind of task, loaded only when a task fits"), n: have.skills?.length },
        { id: "commands", icon: "terminal", text: I18n.tr("Commands"), about: I18n.tr("Saved prompts you run with / in the prompt box"), n: have.commands?.length },
        { id: "agents", icon: "smart_toy", text: I18n.tr("Subagents"), about: I18n.tr("Roles with a context, tools and a model of their own, that Coral hands work to"), n: have.agents?.length },
        { id: "rules", icon: "rule", text: I18n.tr("Rules"), about: I18n.tr("Instructions for certain files, given when Coral touches one"), n: have.rules?.length },
        { id: "hooks", icon: "webhook", text: I18n.tr("Hooks"), about: I18n.tr("Your scripts, run before a tool, after an edit, when a session ends…"), n: have.hooks?.length },
        { id: "mcp", icon: "hub", text: I18n.tr("MCP servers"), about: I18n.tr("Tools from outside: GitHub, a browser, a database"), n: have.mcp?.length },
        { id: "plugins", icon: "extension", text: I18n.tr("Plugins"), about: I18n.tr("Skills, commands, hooks and servers in one folder, installed at once"), n: have.plugins?.length },
        { id: "memory", icon: "bookmark", text: I18n.tr("Memory"), about: I18n.tr("Facts and preferences Coral keeps between sessions"), n: (have.memory?.everywhere?.length ?? 0) + (have.memory?.here?.length ?? 0) },
        { id: "permissions", icon: "shield", text: I18n.tr("Permissions"), about: I18n.tr("What Coral may do, per command or path. Never comes before Ask, and Ask before Allow"), n: ["allow", "ask", "deny"].reduce((a, k) => a + (have.permissions?.[k]?.length ?? 0), 0) }
    ]
    readonly property var shown: parts.find(p => p.id === part)
    readonly property string configDir: (Quickshell.env("XDG_CONFIG_HOME") || Quickshell.env("HOME") + "/.config") + "/coral"
    function source(s) {
        return s === "coral" ? "Coral" : s === "you" ? I18n.tr("yours") : s === "project" ? I18n.tr("this project") : s;
    }
    function open(path) {
        Qt.openUrlExternally("file://" + path);
    }
    function short(path) {
        return String(path).replace(Quickshell.env("HOME"), "~");
    }

    component Rows: Column {
        width: parent?.width ?? 0
        spacing: Tokens.spaceHalf
    }
    component Head: StyledText {
        style: "labelMd"
        color: Colors.on.surfaceVariant
        Accessible.role: Accessible.Heading
    }
    component Files: Rows {
        id: list
        property var items: []
        property string icon: ""
        Repeater {
            model: list.items
            CoralEntry {
                required property var modelData
                required property int index
                icon: list.icon
                name: (root.part === "commands" ? "/" : "") + modelData.name
                tag: root.source(modelData.source)
                detail: (modelData.paths ?? []).length > 0 ? modelData.paths.join(", ") : root.part === "rules" ? I18n.tr("Every file") : modelData.description
                first: index === 0
                last: index === list.items.length - 1
                dimmed: modelData.on === false
                pressable: true
                onClicked: root.open(modelData.path)
                CoralSwitch {
                    visible: root.part === "skills"
                    anchors.verticalCenter: parent?.verticalCenter
                    checked: parent?.parent?.modelData?.on ?? true
                    label: I18n.tr("Use %1", parent?.parent?.modelData?.name ?? "")
                    onToggled: CoralWork.setSkill(parent.parent.modelData.name, !checked)
                }
            }
        }
    }

    Column {
        id: col
        width: Math.min(root.width - Tokens.space4 * 2, Tokens.coralAppColumn)
        x: (root.width - width) / 2
        y: Tokens.space2
        spacing: Tokens.space3

        Flow {
            width: parent.width
            spacing: Tokens.spaceHalf
            Accessible.role: Accessible.PageTabList
            Accessible.name: I18n.tr("Extensions")
            Repeater {
                model: root.parts.length
                CoralQuiet {
                    required property int index
                    readonly property var p: root.parts[index]
                    icon: p.icon
                    text: p.text + (p.n > 0 ? "  " + p.n : "")
                    label: p.text
                    active: root.part === p.id
                    style: "labelMd"
                    Accessible.role: Accessible.PageTab
                    Accessible.selected: active
                    onClicked: root.part = p.id
                }
            }
        }
        StyledText {
            width: parent.width
            wrapMode: Text.Wrap
            style: "bodySm"
            color: Colors.on.surfaceVariant
            text: root.shown.about
        }
        StyledText {
            width: parent.width
            visible: text !== ""
            wrapMode: Text.Wrap
            style: "bodySm"
            color: Colors.error
            text: CoralWork.error
        }
        // The project's own hooks and servers.
        CoralEntry {
            visible: (root.part === "hooks" || root.part === "mcp" || root.part === "permissions") && (CoralWork.trust?.files ?? []).length > 0
            icon: "shield_question"
            name: CoralWork.trust?.trusted ? I18n.tr("This project's own are on") : I18n.tr("This project's own are off")
            detail: (CoralWork.trust?.files ?? []).join(", ")
            CoralPill {
                size: Tokens.coralControl
                text: CoralWork.trust?.trusted ? I18n.tr("Stop trusting") : I18n.tr("Trust it")
                onClicked: CoralWork.trustFolder(!CoralWork.trust.trusted)
            }
        }

        // ── files ───────────────────────────────────────────────
        Files {
            visible: ["skills", "commands", "agents", "rules"].includes(root.part)
            items: visible ? root.have[root.part] ?? [] : []
            icon: root.shown.icon
        }
        Rows {
            visible: root.part === "hooks"
            Repeater {
                model: root.part === "hooks" ? root.have.hooks ?? [] : []
                CoralEntry {
                    required property var modelData
                    required property int index
                    icon: "webhook"
                    mono: true
                    name: modelData.command
                    tag: root.source(modelData.source)
                    detail: modelData.event + (modelData.match !== "" ? " · " + modelData.match : "")
                    first: index === 0
                    last: index === root.have.hooks.length - 1
                }
            }
        }
        StyledText {
            visible: (root.shown.n ?? 0) === 0 && !["memory", "permissions"].includes(root.part)
            style: "bodySm"
            color: Colors.on.surfaceVariant
            text: I18n.tr("None yet")
        }
        Row {
            visible: ["skills", "commands", "agents", "rules", "hooks"].includes(root.part)
            spacing: Tokens.space1
            CoralQuiet {
                icon: "auto_awesome"
                text: I18n.tr("Make one with Coral")
                onClicked: {
                    const what = ({ skills: I18n.tr("Make a skill that "), commands: I18n.tr("Make a command that "), agents: I18n.tr("Make a subagent that "), rules: I18n.tr("Make a rule that "), hooks: I18n.tr("Make a hook that ") })[root.part];
                    Coral.appPage = "chat";
                    Coral.newChat(Coral.folder);
                    root.compose(what);
                }
            }
            CoralQuiet {
                icon: "folder_open"
                text: I18n.tr("Open the folder")
                onClicked: {
                    Quickshell.execDetached(["sh", "-c", "mkdir -p \"$1\" && xdg-open \"$1\"", "sh", root.part === "hooks" ? root.configDir : root.configDir + "/" + root.part]);
                }
            }
        }

        // ── MCP servers ─────────────────────────────────────────
        Rows {
            visible: root.part === "mcp"
            Repeater {
                model: root.part === "mcp" ? root.have.mcp ?? [] : []
                CoralEntry {
                    id: server
                    required property var modelData
                    required property int index
                    icon: modelData.kind === "http" ? "cloud" : "hub"
                    name: modelData.name
                    detail: modelData.target
                    dimmed: modelData.disabled
                    first: index === 0
                    last: index === root.have.mcp.length - 1
                    CoralToolButton {
                        iconSize: Tokens.iconXs
                        icon: "delete"
                        label: I18n.tr("Remove %1", server.modelData.name)
                        onClicked: CoralWork.setServer(server.modelData.name, null)
                    }
                }
            }
        }
        Column {
            visible: root.part === "mcp"
            width: parent.width
            spacing: Tokens.space1
            Row {
                width: parent.width
                spacing: Tokens.space1
                CoralField {
                    id: mcpName
                    width: Tokens.coralMenuWidth / 2
                    placeholder: I18n.tr("Name")
                    button: false
                    onAccepted: mcpTarget.accept()
                }
                CoralField {
                    id: mcpTarget
                    width: parent.width - mcpName.width - parent.spacing
                    mono: true
                    placeholder: I18n.tr("Its command, or its address")
                    onAccepted: v => {
                        const words = v.match(/"[^"]*"|'[^']*'|\S+/g).map(w => w.replace(/^(["'])([\s\S]*)\1$/, "$2"));
                        CoralWork.setServer(mcpName.text.trim(), /^https?:\/\//.test(v) ? { url: v } : { command: words[0], args: words.slice(1) }, ok => {
                            if (ok)
                                mcpName.text = mcpTarget.text = "";
                        });
                    }
                }
            }
            CoralQuiet {
                icon: "edit"
                text: I18n.tr("Edit the file")
                onClicked: root.open(root.configDir + "/mcp.json")
            }
        }

        // ── plugins ─────────────────────────────────────────────
        Rows {
            visible: root.part === "plugins"
            Repeater {
                model: root.part === "plugins" ? root.have.plugins ?? [] : []
                CoralEntry {
                    id: plugin
                    required property var modelData
                    required property int index
                    property bool confirming: false
                    icon: "extension"
                    name: modelData.name
                    tag: modelData.version
                    detail: [modelData.description, root.brings(modelData)].filter(t => t !== "").join("\n")
                    dimmed: !modelData.on
                    first: index === 0
                    last: index === root.have.plugins.length - 1
                    Timer {
                        running: plugin.confirming
                        interval: 3000
                        onTriggered: plugin.confirming = false
                    }
                    CoralToolButton {
                        anchors.verticalCenter: parent?.verticalCenter
                        iconSize: Tokens.iconXs
                        icon: plugin.confirming ? "delete_forever" : "delete"
                        color: plugin.confirming ? Colors.error : Colors.on.surfaceVariant
                        label: plugin.confirming ? I18n.tr("Delete for good") : I18n.tr("Remove %1", plugin.modelData.name)
                        onClicked: plugin.confirming ? CoralWork.plugin("remove", { name: plugin.modelData.name }) : (plugin.confirming = true)
                    }
                    CoralSwitch {
                        anchors.verticalCenter: parent?.verticalCenter
                        checked: plugin.modelData.on
                        label: I18n.tr("Use %1", plugin.modelData.name)
                        onToggled: CoralWork.plugin(plugin.modelData.on ? "off" : "on", { name: plugin.modelData.name })
                    }
                }
            }
        }
        // Looked at before it's installed: its hooks and servers run as the person.
        CoralEntry {
            visible: root.part === "plugins" && root.found !== null
            icon: "extension"
            name: root.found?.name ?? ""
            tag: root.found?.version ?? ""
            detail: root.found ? [root.found.description, root.brings(root.found), root.found.has.hooks || root.found.has.mcp ? I18n.tr("Its hooks and servers run on this computer as you.") : ""].filter(t => t !== "").join("\n") : ""
            CoralPill {
                size: Tokens.coralControl
                text: I18n.tr("Cancel")
                onClicked: root.found = null
            }
            CoralPill {
                size: Tokens.coralControl
                tone: "primary"
                text: I18n.tr("Install")
                onClicked: CoralWork.plugin("add", { source: root.foundAt }, ok => {
                    if (ok) {
                        root.found = null;
                        pluginField.text = "";
                    }
                })
            }
        }
        Column {
            visible: root.part === "plugins"
            width: parent.width
            spacing: Tokens.space1
            CoralField {
                id: pluginField
                mono: true
                icon: "search"
                action: I18n.tr("Look at it")
                placeholder: I18n.tr("A git address, a folder or an archive")
                onAccepted: v => root.lookAt(v)
            }
            StyledText {
                visible: text !== ""
                width: parent.width
                wrapMode: Text.Wrap
                style: "bodySm"
                color: root.looking ? Colors.on.surfaceVariant : Colors.error
                text: root.looking ? I18n.tr("Fetching it…") : root.wrong
            }
            CoralQuiet {
                icon: "folder_open"
                text: I18n.tr("Choose a folder…")
                onClicked: FilePicker.open({ title: I18n.tr("A plugin's folder"), directory: true }, paths => {
                    if (paths.length > 0) {
                        pluginField.text = String(paths[0]).replace(/^file:\/\//, "");
                        root.lookAt(pluginField.text);
                    }
                })
            }
        }

        // ── memory ──────────────────────────────────────────────
        Repeater {
            model: root.part === "memory" ? (Coral.folder !== "" ? ["here", "everywhere"] : ["everywhere"]) : []
            Rows {
                id: facts
                required property string modelData
                readonly property bool here: modelData === "here"
                readonly property var list: root.have.memory?.[modelData] ?? []
                Head {
                    bottomPadding: Tokens.space1
                    text: facts.here ? I18n.tr("In this project") : I18n.tr("Everywhere")
                }
                Repeater {
                    model: facts.list
                    CoralEntry {
                        id: fact
                        required property string modelData
                        required property int index
                        icon: "bookmark"
                        detail: modelData
                        first: index === 0
                        last: index === facts.list.length - 1
                        CoralToolButton {
                            iconSize: Tokens.iconXs
                            icon: "delete"
                            label: I18n.tr("Forget this")
                            onClicked: CoralWork.forget(fact.modelData, facts.here)
                        }
                    }
                }
                Item {
                    width: 1
                    height: Tokens.spaceHalf
                }
                CoralField {
                    id: factField
                    placeholder: facts.here ? I18n.tr("Something about this project") : I18n.tr("Something to remember everywhere")
                    onAccepted: v => {
                        CoralWork.remember(v, facts.here);
                        factField.text = "";
                    }
                }
            }
        }

        // ── permissions ─────────────────────────────────────────
        Repeater {
            model: root.part === "permissions" ? [{ id: "allow", icon: "check", text: I18n.tr("Allow"), hint: "shell(npm test)" }, { id: "ask", icon: "help", text: I18n.tr("Ask"), hint: "shell(git push*)" },
                { id: "deny", icon: "block", text: I18n.tr("Never"), hint: "edit(.env)" }] : []
            Rows {
                id: rules
                required property var modelData
                readonly property var list: root.have.permissions?.[modelData.id] ?? []
                function change(next) {
                    CoralWork.setRules(Object.assign({}, root.have.permissions, { [modelData.id]: next }));
                }
                Head {
                    bottomPadding: Tokens.space1
                    text: rules.modelData.text
                }
                Repeater {
                    model: rules.list
                    CoralEntry {
                        id: rule
                        required property string modelData
                        required property int index
                        icon: rules.modelData.icon
                        mono: true
                        name: modelData
                        first: index === 0
                        last: index === rules.list.length - 1
                        CoralToolButton {
                            iconSize: Tokens.iconXs
                            icon: "delete"
                            label: I18n.tr("Remove %1", rule.modelData)
                            onClicked: rules.change(rules.list.filter(r => r !== rule.modelData))
                        }
                    }
                }
                Item {
                    width: 1
                    height: Tokens.spaceHalf
                }
                CoralField {
                    id: ruleField
                    mono: true
                    placeholder: rules.modelData.hint
                    label: I18n.tr("Add a rule")
                    onAccepted: v => {
                        rules.change(rules.list.concat([v]));
                        ruleField.text = "";
                    }
                }
            }
        }
    }

    signal compose(string text)

    // ── a plugin being looked at ────────────────────────────────
    property var found: null
    property string foundAt: ""
    property bool looking: false
    property string wrong: ""
    function lookAt(source) {
        foundAt = source;
        found = null;
        wrong = "";
        looking = true;
        CoralWork.lookAtPlugin(source, (ok, r) => {
            looking = false;
            if (ok)
                found = r.plugin;
            else
                wrong = r;
        });
    }
    function brings(p) {
        const h = p.has ?? {};
        const names = { skills: I18n.tr("Skills"), commands: I18n.tr("Commands"), agents: I18n.tr("Subagents"), rules: I18n.tr("Rules"), hooks: I18n.tr("Hooks"), mcp: I18n.tr("MCP servers") };
        return Object.keys(h).map(k => names[k] + ": " + h[k].join(", ")).join("\n");
    }
}
