import QtQuick
import qs.theme
import qs.services
import qs.components

// A model's own settings (apps/CoralModelSettings), kept by Coral's daemon in its config
// (model_settings), so the TUI and the CLI use them too. Under a model's row on the Models
// page, and on the Model settings page (the chat's model menu). One row per setting on
// surface-container, the outer corners radius-lg:
//   local (a catalog model): Context (the choices up to the model's own, and what it costs
//   here: the fit chip, the KV cache and the speed, from /coral/plan), Thinking (on/off),
//   Creativity (the temperature), Memory for the context (the KV cache: Exact f16, Balanced
//   q8_0, Small q4_0), Longest reply, Extra llama-server options, then Reset and, while it's
//   loaded, Reload now (context, memory and options apply when it starts).
//   cloud ("provider/model"): Thinking (the service's reasoning effort), Creativity, Longest reply.
// A setting never changed follows Coral's defaults (or the service).
Column {
    id: root

    required property string modelKey
    readonly property var entry: CoralEngine.catalog.find(m => m.key === modelKey) ?? null
    readonly property bool local: !modelKey.includes("/")      // "provider/model" is a service's
    readonly property var own: CoralEngine.modelSettings[modelKey] ?? {}
    readonly property var defaults: CoralEngine.modelDefaults
    readonly property bool loaded: local && CoralEngine.ready && CoralEngine.engine.model === modelKey

    spacing: Tokens.spaceHalf

    function set(changes) {
        CoralEngine.setModelSettings(modelKey, changes);
    }

    // ── context ─────────────────────────────────────────────────
    readonly property var ctxChoices: {
        if (!local)
            return [];
        const max = entry?.ctx || 32768;
        const out = [8192, 16384, 32768, 65536, 131072, 262144, 524288, 1048576].filter(v => v < max);
        out.push(max);
        return out;
    }
    readonly property int ctx: {
        if (!local)
            return 0;
        const want = own.ctx ?? Math.min(defaults.ctx ?? 32768, entry?.ctx || 32768);
        // The nearest choice at or below what's set.
        let best = ctxChoices[0] ?? want;
        for (const c of ctxChoices)
            if (c <= want)
                best = c;
        return best;
    }
    readonly property string kv: own.kv_quant ?? defaults.kv_quant ?? "q8_0"
    property var plan: null
    function replan() {
        if (local)
            CoralEngine.plan(modelKey, ctx, kv, p => root.plan = p);
    }
    onCtxChanged: replan()
    onEntryChanged: replan()
    onKvChanged: replan()
    Component.onCompleted: replan()
    readonly property var fits: ({
        GPU: { icon: "bolt", text: I18n.tr("On the GPU"), fill: Colors.primaryContainer, ink: Colors.on.primaryContainer },
        Hybrid: { icon: "contrast", text: I18n.tr("GPU + RAM"), fill: Colors.secondaryContainer, ink: Colors.on.secondaryContainer },
        Tight: { icon: "hard_drive", text: I18n.tr("Partly from disk"), fill: Colors.surfaceContainerHighest, ink: Colors.on.surfaceVariant },
        Disk: { icon: "hard_drive", text: I18n.tr("From disk"), fill: Colors.surfaceContainerHighest, ink: Colors.on.surfaceVariant }
    })
    function k(n) {
        return n >= 1048576 ? I18n.tr("%1M", n / 1048576) : I18n.tr("%1K", Math.round(n / 1024));
    }

    SetRow {
        first: true
        visible: root.local
        title: I18n.tr("Context")
        description: I18n.tr("How much of the conversation it keeps in mind")
        // What it costs here.
        Row {
            spacing: Tokens.space3
            visible: root.plan !== null
            Rectangle {
                readonly property var f: root.fits[root.plan?.fit] ?? root.fits.Disk
                anchors.verticalCenter: parent.verticalCenter
                width: fitRow.implicitWidth + Tokens.space2 * 2
                height: Tokens.coralCostChip
                radius: Tokens.pill(height)
                color: f.fill
                Row {
                    id: fitRow
                    anchors.centerIn: parent
                    spacing: Tokens.space1
                    Icon {
                        anchors.verticalCenter: parent.verticalCenter
                        name: parent.parent.f.icon
                        filled: true
                        size: Tokens.iconXs
                        color: parent.parent.f.ink
                    }
                    StyledText {
                        anchors.verticalCenter: parent.verticalCenter
                        style: "labelMd"
                        color: parent.parent.f.ink
                        text: parent.parent.f.text
                    }
                }
            }
            StyledText {
                anchors.verticalCenter: parent.verticalCenter
                style: "bodySm"
                color: Colors.on.surfaceVariant
                text: I18n.tr("KV cache %1 GB · ~%2 tok/s here", root.plan?.kv_gb ?? 0, Math.round(root.plan?.tps ?? 0))
            }
        }
        control: CoralChoice {
            width: Math.min(implicitWidth, root.width * 0.55)
            label: I18n.tr("Context")
            options: root.ctxChoices.map(v => ({ value: String(v), label: root.k(v) }))
            current: String(root.ctx)
            onSelected: v => root.set({ ctx: parseInt(v) })
        }
    }

    SetRow {
        first: !root.local
        visible: root.local
        title: I18n.tr("Thinking")
        description: I18n.tr("Reasons before it answers: better at hard questions, slower to start")
        control: Switch {
            checked: root.own.think ?? true
            onToggled: root.set({ think: !checked })
            Accessible.name: I18n.tr("Thinking")
        }
    }
    SetRow {
        first: !root.local
        visible: !root.local
        title: I18n.tr("Thinking")
        description: I18n.tr("How hard it reasons first (the service's reasoning effort)")
        control: CoralChoice {
            width: Math.min(implicitWidth, root.width * 0.6)
            label: I18n.tr("Thinking")
            options: [{ value: "", label: I18n.tr("Default") }, { value: "low", label: I18n.tr("Low") }, { value: "medium", label: I18n.tr("Medium") }, { value: "high", label: I18n.tr("High") }]
            current: root.own.effort ?? ""
            onSelected: v => root.set({ effort: v === "" ? null : v })
        }
    }

    SetRow {
        title: I18n.tr("Creativity")
        description: root.own.temperature === undefined && !root.local
            ? I18n.tr("The service's own until you move it · lower is more predictable")
            : I18n.tr("Temperature %1 · lower is more predictable", (root.own.temperature ?? root.defaults.temperature ?? 0.6).toFixed(2))
        control: ExpressiveSlider {
            width: Tokens.coralSettingsSlider
            height: Tokens.sliderHeight
            label: I18n.tr("Creativity")
            step: 0.05 / 1.5
            value: (root.own.temperature ?? root.defaults.temperature ?? 0.6) / 1.5
            onMoved: v => root.set({ temperature: Math.round(v * 1.5 * 20) / 20 })
        }
    }

    SetRow {
        visible: root.local
        title: I18n.tr("Memory for the context")
        description: I18n.tr("The KV cache: smaller fits a longer context, a little less exact")
        control: CoralChoice {
            width: Math.min(implicitWidth, root.width * 0.45)
            label: I18n.tr("Memory for the context")
            options: [{ value: "f16", label: I18n.tr("Exact") }, { value: "q8_0", label: I18n.tr("Balanced") }, { value: "q4_0", label: I18n.tr("Small") }]
            current: root.kv
            onSelected: v => root.set({ kv_quant: v })
        }
    }

    SetRow {
        last: !root.local
        title: I18n.tr("Longest reply")
        description: I18n.tr("Tokens in one answer")
        control: CoralChoice {
            width: Math.min(implicitWidth, root.width * 0.45)
            label: I18n.tr("Longest reply")
            options: [{ value: "0", label: I18n.tr("Auto") }, { value: "2048", label: I18n.tr("%1K", 2) }, { value: "8192", label: I18n.tr("%1K", 8) }, { value: "32768", label: I18n.tr("%1K", 32) }]
            current: String(root.own.max_tokens ?? 0)
            onSelected: v => root.set({ max_tokens: v === "0" ? null : parseInt(v) })
        }
    }

    SetRow {
        visible: root.local
        title: I18n.tr("Extra llama-server options")
        description: I18n.tr("Passed as they are when it loads")
        control: TextFieldRow {
            width: Tokens.coralSettingsField
            label: I18n.tr("Extra llama-server options")
            value: root.own.extra_args ?? ""
            placeholder: root.defaults.extra_args || I18n.tr("None")
            onCommitted: v => root.set({ extra_args: v.trim() === "" ? null : v.trim() })
        }
    }

    SetRow {
        visible: root.local
        title: I18n.tr("Tool calls")
        description: root.loaded && CoralEngine.engine.template?.checked && !CoralEngine.engine.template.tools
            ? I18n.tr("Its chat template leaves tools out, so they go in the prompt") : I18n.tr("Through its chat template, or written in the prompt")
        control: CoralChoice {
            width: Math.min(implicitWidth, root.width * 0.45)
            label: I18n.tr("Tool calls")
            options: [{ value: "", label: I18n.tr("Auto") }, { value: "native", label: I18n.tr("Template") }, { value: "prompt", label: I18n.tr("Prompt") }]
            current: root.own.tool_format ?? ""
            onSelected: v => root.set({ tool_format: v === "" ? null : v })
        }
    }

    SetRow {
        visible: root.local
        title: I18n.tr("Chat template")
        description: I18n.tr("Another one than the model's own: a file, or a name llama.cpp knows")
        control: TextFieldRow {
            width: Tokens.coralSettingsField
            label: I18n.tr("Chat template")
            value: root.own.chat_template ?? ""
            placeholder: I18n.tr("The model's own")
            onCommitted: v => root.set({ chat_template: v.trim() === "" ? null : v.trim() })
        }
    }

    // Reset, and Reload now while it's loaded.
    SetRow {
        last: true
        visible: root.local
        description: root.loaded ? I18n.tr("Context, memory and options apply when it loads again")
            : I18n.tr("Saved for the next time it loads")
        control: Row {
            spacing: Tokens.space2
            CoralPill {
                size: Tokens.coralControl
                text: I18n.tr("Reset")
                label: I18n.tr("Reset the settings of %1", root.entry?.name ?? root.modelKey)
                enabledState: Object.keys(root.own).length > 0
                onClicked: root.set({})
            }
            CoralPill {
                size: Tokens.coralControl
                visible: root.loaded
                icon: CoralEngine.pending === root.modelKey ? "hourglass_top" : "restart_alt"
                text: CoralEngine.pending === root.modelKey ? I18n.tr("Loading…") : I18n.tr("Reload now")
                tone: "primary"
                enabledState: CoralEngine.pending === ""
                onClicked: CoralEngine.reload(root.modelKey)
            }
        }
    }
    // For a cloud model, Reset on its own.
    Item {
        visible: !root.local && Object.keys(root.own).length > 0
        width: root.width
        height: cloudReset.height + Tokens.space2
        CoralPill {
            size: Tokens.coralControl
            id: cloudReset
            anchors.right: parent.right
            anchors.bottom: parent.bottom
            text: I18n.tr("Reset")
            onClicked: root.set({})
        }
    }

    // One setting: its name and what it does on the left (anything else under them), its
    // control on the right.
    component SetRow: Rectangle {
        id: setRow
        property string title: ""
        property string description: ""
        property bool first: false
        property bool last: false
        property Item control: null
        default property alias extra: under.data
        width: root.width
        height: Math.max(Tokens.coralSettingsRow, Math.max(labels.implicitHeight, controlSlot.height) + Tokens.space2 * 2)
        topLeftRadius: first ? Tokens.radiusLg : Tokens.radiusXs
        topRightRadius: topLeftRadius
        bottomLeftRadius: last ? Tokens.radiusLg : Tokens.radiusXs
        bottomRightRadius: bottomLeftRadius
        color: Colors.surfaceContainerLow
        onControlChanged: if (control) control.parent = controlSlot
        Column {
            id: labels
            anchors.left: parent.left
            anchors.leftMargin: Tokens.space4
            anchors.right: controlSlot.left
            anchors.rightMargin: Tokens.space4
            anchors.verticalCenter: parent.verticalCenter
            spacing: Tokens.spaceHalf
            StyledText {
                width: parent.width
                visible: setRow.title !== ""
                style: "tileLabel"
                color: Colors.on.surface
                text: setRow.title
                Accessible.role: Accessible.Heading
            }
            StyledText {
                width: parent.width
                visible: setRow.description !== ""
                wrapMode: Text.Wrap
                style: "bodySm"
                color: Colors.on.surfaceVariant
                text: setRow.description
            }
            Column {
                id: under
                width: parent.width
                topPadding: children.length > 0 ? Tokens.space1 : 0
            }
        }
        Item {
            id: controlSlot
            anchors.right: parent.right
            anchors.rightMargin: Tokens.space4
            anchors.verticalCenter: parent.verticalCenter
            width: setRow.control?.width ?? 0
            height: setRow.control?.height ?? 0
        }
    }
}
