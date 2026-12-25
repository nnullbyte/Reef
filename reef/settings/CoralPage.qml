import QtQuick
import Quickshell
import qs.theme
import qs.services
import qs.components

// Settings → Coral: where each part runs (chat, listening, speaking: on this computer or
// in the cloud), the local server, the cloud service (Groq by default) and its key, and
// voice. The key is saved to ~/.config/reef/keys/cloud (only you can read it), never to
// config.json; the field never shows it back. With Coral's daemon: the agent (the mode a session
// starts in, the sandbox, undo, checking, its extra tools, limits), a model for each kind of work and
// the providers they come from, and using the computer. What it can use (skills, MCP servers, plugins,
// permission rules…) is in the Coral app → Extensions.
Column {
    id: root

    spacing: Tokens.settingsGap

    readonly property var coral: Config.options.coral
    readonly property var where: [{ value: "local", label: I18n.tr("This computer") }, { value: "cloud", label: I18n.tr("Cloud") }]
    // Voice can also be Coral's daemon (the voice the terminal app and `coral say` use).
    readonly property var voiceWhere: [{ value: "coral", label: I18n.tr("Coral") }, { value: "local", label: I18n.tr("This computer") }, { value: "cloud", label: I18n.tr("Cloud") }]
    readonly property var chatWhere: [{ value: "coral", label: I18n.tr("Coral") }, { value: "local", label: I18n.tr("Another server") },
        { value: "cloud", label: I18n.tr("Cloud") }]

    component Choice: Column {
        id: choice
        property string text: ""
        property string current: ""
        property var options: root.where
        signal selected(string value)
        width: parent.width
        spacing: Tokens.space2
        StyledText {
            width: parent.width
            style: "rowLabel"
            text: choice.text
        }
        SegmentedButtons {
            width: parent.width
            label: choice.text
            options: choice.options
            current: choice.current
            onSelected: v => choice.selected(v)
        }
    }

    SettingsSection {
        width: parent.width
        title: I18n.tr("Where Coral runs")
        Choice {
            text: I18n.tr("Chat")
            options: root.chatWhere
            current: root.coral.chat
            onSelected: v => Config.options.coral.chat = v
        }
        Choice {
            text: I18n.tr("Listening (speech to text)")
            options: root.voiceWhere
            current: root.coral.listen
            onSelected: v => Config.options.coral.listen = v
        }
        Choice {
            text: I18n.tr("Speaking (text to speech)")
            options: root.voiceWhere
            current: root.coral.speech
            onSelected: v => Config.options.coral.speech = v
        }
    }

    SettingsSection {
        width: parent.width
        title: I18n.tr("Cloud")
        TextFieldRow {
            width: parent.width
            text: I18n.tr("Endpoint")
            placeholder: "https://api.groq.com/openai/v1"
            value: root.coral.cloud.endpoint
            onCommitted: v => Config.options.coral.cloud.endpoint = Coral.base(v)
        }
        TextFieldRow {
            id: keyField
            width: parent.width
            secret: true
            text: Coral.hasKey ? I18n.tr("API key (saved; type a new one to replace it)") : I18n.tr("API key")
            placeholder: Coral.hasKey ? "••••••••" : "gsk_…"
            value: ""
            onCommitted: v => {
                if (v.trim() !== "")
                    Coral.saveKey(v);
                clear();
            }
        }
        PillButton {
            visible: Coral.hasKey
            text: I18n.tr("Forget the key")
            onClicked: Coral.saveKey("")
        }
        TextFieldRow {
            width: parent.width
            text: I18n.tr("Or read the key from this environment variable")
            placeholder: I18n.tr("GROQ_API_KEY")
            value: root.coral.cloud.keyEnv
            onCommitted: v => {
                Config.options.coral.cloud.keyEnv = v.trim();
                Coral.checkKey();
            }
        }
        TextFieldRow {
            width: parent.width
            text: I18n.tr("Chat model")
            placeholder: "openai/gpt-oss-120b"
            value: root.coral.cloud.model
            onCommitted: v => Config.options.coral.cloud.model = v.trim()
        }
        TextFieldRow {
            width: parent.width
            text: I18n.tr("Speech-to-text model")
            placeholder: "whisper-large-v3-turbo"
            value: root.coral.cloud.listenModel
            onCommitted: v => Config.options.coral.cloud.listenModel = v.trim()
        }
        TextFieldRow {
            width: parent.width
            text: I18n.tr("Text-to-speech model")
            placeholder: "canopylabs/orpheus-v1-english"
            value: root.coral.cloud.speechModel
            onCommitted: v => Config.options.coral.cloud.speechModel = v.trim()
        }
        TextFieldRow {
            width: parent.width
            text: I18n.tr("Cloud voice")
            placeholder: "troy"
            value: root.coral.cloud.speechVoice
            onCommitted: v => Config.options.coral.cloud.speechVoice = v.trim()
        }
    }

    SettingsSection {
        width: parent.width
        title: I18n.tr("This computer")
        TextFieldRow {
            width: parent.width
            visible: root.coral.chat === "coral"
            text: I18n.tr("Coral's model")
            placeholder: I18n.tr("What's loaded, or the last one used")
            value: root.coral.daemon.model
            onCommitted: v => Config.options.coral.daemon.model = v.trim()
        }
        TextFieldRow {
            width: parent.width
            visible: root.coral.chat !== "coral"
            text: I18n.tr("Local server")
            placeholder: "http://localhost:11434/v1"
            value: root.coral.local.endpoint
            onCommitted: v => Config.options.coral.local.endpoint = Coral.base(v)
        }
        TextFieldRow {
            width: parent.width
            visible: root.coral.chat !== "coral"
            text: I18n.tr("Local model")
            placeholder: I18n.tr("The server's first model")
            value: root.coral.local.model
            onCommitted: v => Config.options.coral.local.model = v.trim()
        }
    }

    SettingsSection {
        width: parent.width
        title: I18n.tr("Conversation")
        SwitchRow {
            width: parent.width
            text: I18n.tr("Offer actions")
            description: I18n.tr("Buttons under a reply that change a setting or open something. They run only when pressed.")
            checked: root.coral.actions
            onToggled: Config.options.coral.actions = !checked
        }
        PillButton {
            text: I18n.tr("Ask Coral")
            onClicked: Actions.islandRequested("coral")
        }
    }

    // The agent (Coral's daemon only). Its settings live in Coral's own config, so the terminal app
    // and `coral run` go by them too; CoralWork reads and changes them.
    Component.onCompleted: {
        CoralWork.refreshSettings();
        CoralWork.refreshProviders();
    }
    readonly property var agent: CoralWork.settings
    readonly property bool agentKnown: agent.mode !== undefined

    SettingsSection {
        width: parent.width
        visible: root.coral.chat === "coral"
        title: I18n.tr("Agent")
        Choice {
            text: I18n.tr("A new session starts in")
            options: [{ value: "plan", label: I18n.tr("Plan") }, { value: "build", label: I18n.tr("Build") }, { value: "auto", label: I18n.tr("Auto") }, { value: "all", label: I18n.tr("Allow everything") }]
            current: Coral.normalMode(root.coral.agentMode)
            onSelected: v => Config.options.coral.agentMode = v
        }
        StyledText {
            width: parent.width
            wrapMode: Text.Wrap
            style: "bodySm"
            color: Colors.on.surfaceVariant
            text: ({ plan: I18n.tr("Coral looks and plans, and changes nothing."), build: I18n.tr("Coral works in the project and asks before commands and what's outside it."),
                auto: I18n.tr("Coral goes on by itself inside the sandbox, and asks before leaving it."), all: I18n.tr("Coral never asks, not even to use the screen, pointer and keyboard.") })[Coral.normalMode(root.coral.agentMode)]
        }
        Row {
            visible: !root.agentKnown
            spacing: Tokens.space3
            StyledText {
                anchors.verticalCenter: parent.verticalCenter
                style: "bodySm"
                color: Colors.on.surfaceVariant
                text: I18n.tr("Coral isn't running, so the rest of its settings don't show.")
            }
            PillButton {
                text: I18n.tr("Start Coral")
                onClicked: {
                    CoralEngine.start();
                    agentSoon.restart();
                }
            }
            Timer {
                id: agentSoon
                interval: Tokens.coralPoll
                repeat: true
                onTriggered: {
                    if (root.agentKnown)
                        return stop();
                    CoralWork.refreshSettings();
                    CoralWork.refreshProviders();
                }
            }
        }
        SwitchRow {
            width: parent.width
            visible: root.agentKnown && Coral.normalMode(root.coral.agentMode) === "build"
            text: I18n.tr("Ask before edits")
            description: I18n.tr("In Build. Off, edits in the project go through; you can undo them.")
            checked: root.agent.ask_edits ?? true
            onToggled: CoralWork.set("ask_edits", !checked)
        }
        SwitchRow {
            width: parent.width
            visible: root.agentKnown
            text: I18n.tr("Run commands in a sandbox")
            description: root.agent.sandbox_works === false ? I18n.tr("It doesn't work on this computer (%1), so every command asks.", root.agent.sandbox_why ?? "")
                : I18n.tr("Only the project can change, and your keys, browsers and desktop are out of reach (bubblewrap).")
            checked: root.agent.sandbox ?? true
            onToggled: CoralWork.set("sandbox", !checked)
        }
        SwitchRow {
            width: parent.width
            visible: root.agentKnown && (root.agent.sandbox ?? true)
            text: I18n.tr("Network in the sandbox")
            description: I18n.tr("Off, a command that needs it asks to run outside.")
            checked: root.agent.sandbox_network ?? false
            onToggled: CoralWork.set("sandbox_network", !checked)
        }
        SwitchRow {
            width: parent.width
            visible: root.agentKnown
            text: I18n.tr("Undo")
            description: I18n.tr("The project is recorded before Coral changes it, apart from your own git.")
            checked: root.agent.checkpoints ?? true
            onToggled: CoralWork.set("checkpoints", !checked)
        }
        SwitchRow {
            width: parent.width
            visible: root.agentKnown
            text: I18n.tr("Check changes")
            description: I18n.tr("Run the project's tests or build after changes, and let Coral fix what fails.")
            checked: (root.agent.verify ?? "auto") !== "off"
            onToggled: CoralWork.set("verify", checked ? "off" : "auto")
        }
        SwitchRow {
            width: parent.width
            visible: root.agentKnown
            text: I18n.tr("Subagents")
            description: I18n.tr("Coral hands searching and reviewing to agents with a fresh context.")
            checked: root.agent.subagents ?? true
            onToggled: CoralWork.set("subagents", !checked)
        }
        SwitchRow {
            width: parent.width
            visible: root.agentKnown
            text: I18n.tr("Memory")
            description: I18n.tr("Facts and preferences kept between sessions. See them in Coral → Extensions.")
            checked: root.agent.memory ?? true
            onToggled: CoralWork.set("memory", !checked)
        }
        SwitchRow {
            width: parent.width
            visible: root.agentKnown
            text: I18n.tr("Use the web")
            description: I18n.tr("Coral searches the web and reads pages. What it searches for leaves this computer. An address it made up itself asks first.")
            checked: root.agent.web ?? true
            onToggled: CoralWork.set("web", !checked)
        }
        TextFieldRow {
            width: parent.width
            visible: root.agentKnown && (root.agent.web ?? true)
            text: I18n.tr("Search with your own SearXNG")
            placeholder: I18n.tr("Empty: DuckDuckGo")
            value: root.agent.web_searxng ?? ""
            onCommitted: v => CoralWork.set("web_searxng", v.trim() === "" || /^https?:\/\//.test(v.trim()) ? v.trim() : "http://" + v.trim())
        }
        SwitchRow {
            width: parent.width
            visible: root.agentKnown
            text: I18n.tr("Keep a plan")
            description: I18n.tr("One more tool: a list of steps that shows in the side pane.")
            checked: (root.agent.extra_tools ?? []).includes("todo")
            onToggled: root.extraTool("todo", !checked)
        }
        SwitchRow {
            width: parent.width
            text: I18n.tr("Fold finished steps")
            description: I18n.tr("What Coral read, ran and edited becomes one line once it's done.")
            checked: root.coral.workspace.foldSteps
            onToggled: Config.options.coral.workspace.foldSteps = !checked
        }
        SwitchRow {
            width: parent.width
            visible: root.agentKnown
            text: I18n.tr("Keep logs")
            description: I18n.tr("What each run did, on this computer for 30 days (Coral → Scheduled, or coral runs).")
            checked: root.agent.logs ?? true
            onToggled: CoralWork.set("logs", !checked)
        }
        Choice {
            visible: root.agentKnown
            text: I18n.tr("Steps in one turn, at most")
            options: [{ value: "20", label: "20" }, { value: "40", label: "40" }, { value: "80", label: "80" }, { value: "200", label: "200" }]
            current: String(root.agent.max_tool_rounds ?? 40)
            onSelected: v => CoralWork.set("max_tool_rounds", parseInt(v))
        }
        Choice {
            visible: root.agentKnown
            text: I18n.tr("How much of a command's output Coral reads")
            options: [{ value: "4000", label: I18n.tr("Little") }, { value: "8000", label: I18n.tr("Normal") }, { value: "20000", label: I18n.tr("A lot") }]
            current: String(root.agent.tool_output ?? 8000)
            onSelected: v => CoralWork.set("tool_output", parseInt(v))
        }
        Row {
            spacing: Tokens.space2
            PillButton {
                text: I18n.tr("Extensions")
                onClicked: {
                    Coral.appPage = "extras";
                    Coral.openApp();
                }
            }
            PillButton {
                text: I18n.tr("Models")
                onClicked: {
                    Coral.appPage = "models";
                    Coral.openApp();
                }
            }
        }
    }
    function extraTool(name, on) {
        const have = (agent.extra_tools ?? []).filter(t => t !== name);
        CoralWork.set("extra_tools", on ? have.concat([name]) : have);
    }

    // A model per kind of work, and where models come from besides this computer.
    SettingsSection {
        width: parent.width
        visible: root.coral.chat === "coral" && root.agentKnown
        title: I18n.tr("Models for each task")
        StyledText {
            width: parent.width
            wrapMode: Text.Wrap
            style: "bodySm"
            color: Colors.on.surfaceVariant
            text: I18n.tr("Empty is the conversation's own. Two models on this computer take turns in memory, which is slow: a small cloud one for searching goes well with a big local one.")
        }
        Repeater {
            model: [{ id: "code", text: I18n.tr("Working in a project") }, { id: "search", text: I18n.tr("Searching (the explorer)") }, { id: "review", text: I18n.tr("Reviewing (the reviewer)") }, { id: "summary", text: I18n.tr("Summing up and naming conversations") }]
            TextFieldRow {
                required property var modelData
                width: parent.width
                text: modelData.text
                placeholder: "groq/openai/gpt-oss-20b"     // i18n: keep
                value: root.agent.task_models?.[modelData.id] ?? ""
                onCommitted: v => CoralWork.set("task_models", Object.assign({}, root.agent.task_models, { [modelData.id]: v.trim() }))
            }
        }
        StyledText {
            width: parent.width
            style: "rowLabel"
            text: I18n.tr("Providers")
        }
        Repeater {
            model: CoralWork.providers
            ListRow {
                id: providerRow
                required property var modelData
                width: root.width
                icon: "cloud"
                title: modelData.name
                subtitle: modelData.base_url + (modelData.has_key ? "" : " · " + I18n.tr("no key"))
                onClicked: {
                    providerName.clear();
                    root.editing = modelData.name;
                }
            }
        }
        TextFieldRow {
            id: providerName
            width: parent.width
            text: I18n.tr("Add a provider: its name")
            placeholder: I18n.tr("groq, openrouter, openai, anthropic, ollama, or a name of yours")
            value: root.editing
            onCommitted: v => root.editing = v.trim()
        }
        TextFieldRow {
            id: providerUrl
            width: parent.width
            visible: root.editing !== ""
            text: I18n.tr("Its address")
            placeholder: root.presets.includes(root.editing) ? I18n.tr("Known") : "http://10.0.0.5:8080/v1"
            value: CoralWork.providers.find(p => p.name === root.editing)?.base_url ?? ""
            onEdited: v => root.providerAt = v
        }
        TextFieldRow {
            id: providerKey
            width: parent.width
            visible: root.editing !== ""
            secret: true
            text: I18n.tr("Its key")
            placeholder: CoralWork.providers.find(p => p.name === root.editing)?.has_key ? "••••••••" : "sk-…"
            onEdited: v => root.providerSecret = v
        }
        StyledText {
            width: parent.width
            visible: root.providerError !== ""
            wrapMode: Text.Wrap
            style: "bodySm"
            color: Colors.error
            text: root.providerError
        }
        Row {
            visible: root.editing !== ""
            spacing: Tokens.space2
            PillButton {
                text: I18n.tr("Save")
                accent: true
                onClicked: {
                    const f = { name: root.editing };
                    if (root.presets.includes(root.editing))
                        f.preset = root.editing;
                    if (root.providerAt.trim() !== "")
                        f.base_url = Coral.base(root.providerAt);
                    if (root.providerSecret.trim() !== "")
                        f.key = root.providerSecret.trim();
                    CoralWork.provider("add", f, (ok, r) => root.providerDone(ok, r));
                }
            }
            PillButton {
                visible: CoralWork.providers.some(p => p.name === root.editing)
                text: I18n.tr("Remove")
                onClicked: CoralWork.provider("remove", { name: root.editing }, (ok, r) => root.providerDone(ok, r))
            }
        }
    }
    readonly property var presets: ["groq", "openrouter", "openai", "anthropic", "ollama"]
    property string editing: ""
    property string providerAt: ""
    property string providerSecret: ""
    property string providerError: ""
    function providerDone(ok, r) {
        providerError = ok ? "" : r;
        if (!ok)
            return;
        providerKey.clear();
        providerUrl.clear();
        providerName.clear();
        providerAt = providerSecret = editing = "";
    }

    SettingsSection {
        width: parent.width
        visible: root.coral.chat === "coral"
        title: I18n.tr("Using the computer")
        SwitchRow {
            width: parent.width
            text: I18n.tr("Use the computer")
            description: I18n.tr("Coral may look at the screen and use the pointer and keyboard. It asks before each step, whatever the mode, except in Allow everything.")
            checked: root.coral.computerUse ?? false
            onToggled: Config.options.coral.computerUse = !checked
        }
        SwitchRow {
            width: parent.width
            visible: root.coral.computerUse ?? false
            text: I18n.tr("Show Coral the screen after each step")
            description: I18n.tr("It sees what each click or key did right away. Off, it takes a picture only when it asks for one.")
            checked: root.coral.computerLook ?? true
            onToggled: Config.options.coral.computerLook = !checked
        }
        // Coral in control (screens/ComputerUse).
        SwitchRow {
            width: parent.width
            visible: root.coral.computerUse ?? false
            text: I18n.tr("Show when Coral is in control")
            description: I18n.tr("The edge waves and a black island with what it's doing.")
            checked: root.coral.control.sign
            onToggled: Config.options.coral.control.sign = !checked
        }
        SwitchRow {
            width: parent.width
            visible: (root.coral.computerUse ?? false) && root.coral.control.sign
            text: I18n.tr("Ask on the island")
            description: I18n.tr("Allow or stop each step without opening Coral.")
            checked: root.coral.control.ask
            onToggled: Config.options.coral.control.ask = !checked
        }
        ListRow {
            width: parent.width
            visible: (root.coral.computerUse ?? false) && KeyBinds.of("coralStop") !== ""
            icon: "keyboard"
            title: I18n.tr("Stop Coral")
            subtitle: I18n.tr("%1 stops it at once, wherever you are.", KeyBinds.of("coralStop"))
        }
        Choice {
            visible: (root.coral.computerUse ?? false) && root.coral.control.sign
            text: I18n.tr("Island")
            options: [{ value: "bottom", label: I18n.tr("Bottom") }, { value: "top", label: I18n.tr("Top") }]
            current: root.coral.control.position
            onSelected: v => Config.options.coral.control.position = v
        }
    }

    readonly property var dictation: root.coral.dictation
    readonly property var waves: root.coral.waves

    SettingsSection {
        width: parent.width
        title: I18n.tr("Dictation")
        SwitchRow {
            width: parent.width
            text: I18n.tr("Dictation")
            description: KeyBinds.of("dictate") !== "" ? I18n.tr("%1: hold to talk, or tap to keep listening. What you say is typed where you are.", KeyBinds.of("dictate"))
                : I18n.tr("Hold the dictation key to talk, or tap it to keep listening. What you say is typed where you are.")
            checked: root.dictation.enabled
            onToggled: Config.options.coral.dictation.enabled = !checked
        }
        Choice {
            visible: root.dictation.enabled
            text: I18n.tr("Language")
            options: [{ value: "auto", label: I18n.tr("Detect") }, { value: "es", label: I18n.tr("Español") }, { value: "en", label: I18n.tr("English") }]
            current: root.dictation.language
            onSelected: v => Config.options.coral.dictation.language = v
        }
        SwitchRow {
            width: parent.width
            visible: root.dictation.enabled
            text: I18n.tr("Tidy up with Coral")
            description: I18n.tr("Punctuation and filler words, by Coral's model, before it's typed.")
            checked: root.dictation.tidy
            onToggled: Config.options.coral.dictation.tidy = !checked
        }
        Choice {
            visible: root.dictation.enabled
            text: I18n.tr("Controls")
            options: [{ value: "bottom", label: I18n.tr("Bottom") }, { value: "top", label: I18n.tr("Top") }]
            current: root.dictation.position
            onSelected: v => Config.options.coral.dictation.position = v
        }
    }

    // Coral's mark, everywhere it shows (components/CoralMark).
    SettingsSection {
        width: parent.width
        title: I18n.tr("Coral's logo")
        CoralMark {
            size: Tokens.coralOrbCore
            Accessible.ignored: false
            Accessible.role: Accessible.Graphic
            Accessible.name: I18n.tr("Preview of Coral's logo")
        }
        Choice {
            text: I18n.tr("Colors")
            options: [{ value: "rainbow", label: I18n.tr("Rainbow") }, { value: "coral", label: "Coral" }, { value: "scheme", label: I18n.tr("Shell colors") }]
            current: root.coral.mark.colors
            onSelected: v => Config.options.coral.mark.colors = v
        }
        Choice {
            text: I18n.tr("Moves")
            options: [{ value: "always", label: I18n.tr("Always") }, { value: "busy", label: I18n.tr("While Coral works") }, { value: "never", label: I18n.tr("Never") }]
            current: root.coral.mark.motion
            onSelected: v => Config.options.coral.mark.motion = v
        }
    }

    SettingsSection {
        width: parent.width
        title: I18n.tr("Edge waves")
        // A small screen with the waves as they'll look, moving.
        Rectangle {
            id: wavesPreview
            width: Math.min(parent.width, Tokens.coralCardMin)
            height: width * 10 / 16
            radius: Tokens.radiusLg
            color: Colors.surfaceContainerLowest
            clip: true
            Accessible.role: Accessible.Graphic
            Accessible.name: I18n.tr("Preview of the edge waves")
            // A voice rising and falling, so Follow the voice shows.
            property real t: 0
            FrameAnimation {
                running: wavesPreview.visible && !Motion.reduceMotion
                onTriggered: wavesPreview.t += frameTime
            }
            EdgeWaves {
                anchors.fill: parent
                radius: Tokens.radiusLg
                size: wavesPreview.width / Tokens.coralAppWidth
                level: 0.5 + 0.5 * Math.sin(wavesPreview.t * 2.2)
            }
        }
        SwitchRow {
            width: parent.width
            text: I18n.tr("While dictating")
            checked: root.waves.dictation
            onToggled: Config.options.coral.waves.dictation = !checked
        }
        SwitchRow {
            width: parent.width
            text: I18n.tr("While Coral listens and speaks")
            checked: root.waves.voice
            onToggled: Config.options.coral.waves.voice = !checked
        }
        SwitchRow {
            width: parent.width
            text: I18n.tr("While Coral is in control")
            checked: root.waves.control
            onToggled: Config.options.coral.waves.control = !checked
        }
        Choice {
            text: I18n.tr("Colors")
            options: [{ value: "scheme", label: I18n.tr("Shell colors") }, { value: "wallpaper", label: I18n.tr("Wallpaper") }, { value: "one", label: I18n.tr("One color") }]
            current: root.waves.colors
            onSelected: v => Config.options.coral.waves.colors = v
        }
        SliderRow {
            width: parent.width
            text: I18n.tr("Thickness")
            value: root.waves.thickness
            format: v => Math.round(v * 100) + "%"
            onMoved: v => Config.options.coral.waves.thickness = v
        }
        SliderRow {
            width: parent.width
            text: I18n.tr("Waves")
            value: root.waves.waviness
            format: v => Math.round(v * 100) + "%"
            onMoved: v => Config.options.coral.waves.waviness = v
        }
        SliderRow {
            width: parent.width
            text: I18n.tr("Speed")
            value: root.waves.speed
            format: v => Math.round(v * 100) + "%"
            onMoved: v => Config.options.coral.waves.speed = v
        }
        SwitchRow {
            width: parent.width
            text: I18n.tr("Follow the voice")
            description: I18n.tr("Louder makes the waves bigger.")
            checked: root.waves.followVoice
            onToggled: Config.options.coral.waves.followVoice = !checked
        }
    }

    // Images (apps/CoralImages): the shell's switches in Config, the rest in Coral's own config.
    readonly property var img: CoralImages.settings
    SettingsSection {
        width: parent.width
        visible: root.coral.chat === "coral"
        title: I18n.tr("Images")
        Component.onCompleted: CoralImages.refresh()
        SwitchRow {
            width: parent.width
            text: I18n.tr("Image generation")
            description: I18n.tr("ComfyUI on this computer, run by Coral")
            checked: root.coral.images.enabled
            onToggled: Config.options.coral.images.enabled = !checked
        }
        SwitchRow {
            width: parent.width
            visible: root.coral.images.enabled
            text: I18n.tr("Coral can make images in chats")
            description: I18n.tr("It asks before changing a workflow")
            checked: root.coral.images.chat
            onToggled: Config.options.coral.images.chat = !checked
        }
        Choice {
            visible: root.coral.images.enabled
            text: I18n.tr("While an image is made, when both don't fit on the GPU")
            options: [{ value: "free", label: I18n.tr("Unload the chat model") }, { value: "wait", label: I18n.tr("Keep it loaded") }]
            current: (root.img.image_free_gpu ?? true) ? "free" : "wait"
            onSelected: v => CoralImages.setSettings({ image_free_gpu: v === "free" })
        }
        TextFieldRow {
            width: parent.width
            visible: root.coral.images.enabled
            label: I18n.tr("Save images to")
            value: String(root.img.image_dir ?? "").replace(Quickshell.env("HOME"), "~")
            placeholder: "~/Pictures/Coral"     // i18n: keep
            onCommitted: v => CoralImages.setSettings({ image_dir: v.trim() })
        }
        Choice {
            visible: root.coral.images.enabled
            text: I18n.tr("Let ComfyUI go after")
            options: [{ value: "5", label: I18n.tr("5 min") }, { value: "15", label: I18n.tr("15 min") }, { value: "60", label: I18n.tr("1 hour") }, { value: "0", label: I18n.tr("Never") }]
            current: String(root.img.image_idle_min ?? 15)
            onSelected: v => CoralImages.setSettings({ image_idle_min: parseInt(v) })
        }
        SwitchRow {
            width: parent.width
            visible: root.coral.images.enabled
            text: I18n.tr("Share workflows with ComfyUI's editor")
            description: I18n.tr("What you save, change or delete in one is the same in the other")
            checked: root.img.image_share ?? true
            onToggled: CoralImages.setSettings({ image_share: !checked })
        }
    }

    SettingsSection {
        width: parent.width
        title: I18n.tr("Voice")
        SwitchRow {
            width: parent.width
            text: I18n.tr("Voice")
            description: KeyBinds.of("coral") !== "" ? I18n.tr("Talk to Coral with %1 and hear it answer.", KeyBinds.of("coral"))
                : I18n.tr("Talk to Coral and hear it answer.")
            checked: root.coral.voice
            onToggled: Config.options.coral.voice = !checked
        }
        SwitchRow {
            width: parent.width
            visible: root.coral.voice
            text: I18n.tr("Speak replies")
            description: Object.keys(CoralVoice.voices).length > 0 ? I18n.tr("Local voices: ") + Object.keys(CoralVoice.voices).join(", ") + "." : ""
            checked: root.coral.speak
            onToggled: Config.options.coral.speak = !checked
        }
        Column {
            width: parent.width
            visible: root.coral.voice
            spacing: Tokens.space2
            StyledText {
                width: parent.width
                style: "rowLabel"
                text: I18n.tr("Listening language")
            }
            SegmentedButtons {
                width: parent.width
                label: I18n.tr("Listening language")
                options: [{ value: "auto", label: I18n.tr("Detect") }, { value: "es", label: I18n.tr("Español") }, { value: "en", label: I18n.tr("English") }]
                current: root.coral.listenLanguage
                onSelected: v => Config.options.coral.listenLanguage = v
            }
        }
        SwitchRow {
            width: parent.width
            visible: root.coral.voice
            text: I18n.tr("Keep listening after a reply")
            description: I18n.tr("A few seconds for a follow-up, then the Pearl folds away and the reply waits on the Island.")
            checked: root.coral.followUp
            onToggled: Config.options.coral.followUp = !checked
        }
        SwitchRow {
            width: parent.width
            visible: root.coral.voice
            text: I18n.tr("Wake word")
            description: I18n.tr("Say “Hey Coral” or “Oye Coral”. The microphone stays on while this is on.")
            checked: root.coral.wake
            onToggled: Config.options.coral.wake = !checked
        }
        Choice {
            visible: root.coral.voice && root.coral.wake
            text: I18n.tr("Listen for it on")
            current: root.coral.wakeWith
            onSelected: v => Config.options.coral.wakeWith = v
        }
        StyledText {
            width: parent.width
            visible: root.coral.voice && root.coral.wake
            wrapMode: Text.Wrap
            style: "bodySm"
            color: Colors.on.surfaceVariant
            text: CoralWake.missing !== "" ? I18n.tr("Wake word needs ") + CoralWake.missing + "."
                : root.coral.wakeWith === "cloud" ? "Each short burst of speech near the microphone is sent to " + Coral.base(root.coral.cloud.endpoint).replace(/^https?:\/\//, "") + " to check for the phrase."
                : I18n.tr("Checked on this computer with whisper's tiny model.")
        }
        StyledText {
            width: parent.width
            visible: root.coral.voice && CoralVoice.missing !== ""
            wrapMode: Text.Wrap
            style: "bodySm"
            color: Colors.on.surfaceVariant
            text: I18n.tr("Missing: %1.", CoralVoice.missing)
        }
        PillButton {
            visible: root.coral.voice
            text: I18n.tr("Look again")
            onClicked: {
                CoralVoice.rescan();
                Coral.checkKey();
            }
        }
    }
}
