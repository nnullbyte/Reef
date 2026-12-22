import QtQuick
import Quickshell
import qs.theme
import qs.services
import qs.components

// Settings → Coral: where each part runs (chat, listening, speaking: on this computer or
// in the cloud), the local server, the cloud service (Groq by default) and its key, and
// voice. The key is saved to ~/.config/reef/keys/cloud (only you can read it), never to
// config.json; the field never shows it back. With Coral's daemon: how freely Coral may
// act in a folder at first, and the MCP servers it connects to there (~/.config/coral/mcp.json).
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

    // Agent mode and its MCP servers (Coral's daemon only).
    property var mcpServers: []
    Component.onCompleted: CoralEngine._call("GET", "/coral/mcp", null, (ok, r) => mcpServers = ok ? r.servers ?? [] : [])

    SettingsSection {
        width: parent.width
        visible: root.coral.chat === "coral"
        title: I18n.tr("Working in folders")
        Choice {
            text: I18n.tr("A new folder starts with")
            options: [{ value: "ask", label: I18n.tr("Ask first") }, { value: "edits", label: I18n.tr("Edits allowed") }, { value: "yolo", label: I18n.tr("Anything goes") }, { value: "all", label: I18n.tr("Allow everything") }]
            current: root.coral.agentMode
            onSelected: v => Config.options.coral.agentMode = v
        }
        SwitchRow {
            width: parent.width
            text: I18n.tr("Use the computer")
            description: I18n.tr("Coral may look at the screen and use the pointer and keyboard. It asks before each step, whatever the folder allows.")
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
        StyledText {
            width: parent.width
            style: "rowLabel"
            text: I18n.tr("MCP servers")
        }
        Repeater {
            model: root.mcpServers
            ListRow {
                required property var modelData
                width: root.width
                icon: modelData.kind === "http" ? "cloud" : "extension"
                title: modelData.name
                subtitle: modelData.target
            }
        }
        StyledText {
            width: parent.width
            visible: root.mcpServers.length === 0
            style: "bodySm"
            color: Colors.on.surfaceVariant
            text: I18n.tr("None yet")
        }
        Row {
            spacing: Tokens.space2
            PillButton {
                text: I18n.tr("Edit MCP servers")
                onClicked: Qt.openUrlExternally("file://" + (Quickshell.env("XDG_CONFIG_HOME") || Quickshell.env("HOME") + "/.config") + "/coral/mcp.json")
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
