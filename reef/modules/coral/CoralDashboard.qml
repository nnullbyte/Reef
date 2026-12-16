import QtQuick
import qs.theme
import qs.services
import qs.components

// The Coral app's Dashboard (apps/CoralFramework, second frame): the engine, how fast it
// runs and where the model sits. The title, what's loaded and for how long, and Unload;
// then four cards (app-card-padding, radius-xl, surface-container-high) two by two: Speed
// (decode tok/s large, the last answers as a sparkline, prompt reading and the estimate),
// Context (how full, the KV cache, the engine and threads), Where the model is (GPU and
// RAM as one split bar, layers on the GPU) and the GPU (VRAM, load, heat, power, RAM).
// Nothing loaded: an empty state that leads to Models.
Item {
    id: root

    signal modelsRequested

    Component.onCompleted: CoralEngine.watch(true)
    Component.onDestruction: CoralEngine.watch(false)

    readonly property var e: CoralEngine.engine
    readonly property var st: CoralEngine.stats
    readonly property var hw: CoralEngine.hardware
    readonly property var gpu: hw.gpu ?? {}
    readonly property bool loaded: CoralEngine.ready && (e.model ?? "") !== ""

    function num(x, digits) {
        return Number(x ?? 0).toLocaleString(I18n.locale, "f", digits ?? 0);
    }
    function since(t) {
        const s = Math.max(0, Math.floor(Time.now.getTime() / 1000 - (t ?? 0)));
        const h = Math.floor(s / 3600), m = Math.floor(s % 3600 / 60);
        return h > 0 ? I18n.tr("%1 h %2 min", h, m) : I18n.tr("%1 min", m);
    }

    // ── header ──────────────────────────────────────────────────
    Item {
        id: head
        x: Tokens.appPagePadding
        y: Tokens.space4
        width: parent.width - Tokens.appPagePadding * 2 - Tokens.settingsClose - Tokens.space3
        height: titles.implicitHeight

        Column {
            id: titles
            width: parent.width - unload.width - Tokens.space4
            spacing: Tokens.space1
            StyledText {
                style: "settingsTitle"
                color: Colors.on.surface
                text: I18n.tr("Dashboard")
                Accessible.role: Accessible.Heading
            }
            StyledText {
                width: parent.width
                elide: Text.ElideRight
                visible: root.loaded
                style: "bodyMd"
                color: Colors.on.surfaceVariant
                text: I18n.tr("%1 · %2 · up %3", root.e.name ?? "", root.e.quant ?? "", root.since(root.e.since))
            }
        }
        CoralPill {
            id: unload
            anchors.right: parent.right
            anchors.verticalCenter: titles.verticalCenter
            visible: root.loaded
            icon: "eject"
            text: I18n.tr("Unload")
            enabledState: CoralEngine.pending === ""
            onClicked: CoralEngine.unload()
        }
    }

    EmptyState {
        anchors.centerIn: parent
        visible: CoralEngine.asked && !root.loaded
        icon: !CoralEngine.reachable ? "memory" : root.e.state === "loading" ? "hourglass_top" : "deployed_code"
        text: !CoralEngine.reachable ? I18n.tr("Coral isn't running")
            : root.e.state === "loading" ? I18n.tr("Loading %1…", root.e.name ?? "")
            : root.e.state === "error" ? I18n.tr("The model didn't start") : I18n.tr("No model loaded")
        buttonText: !CoralEngine.reachable ? I18n.tr("Start Coral") : root.e.state === "loading" ? "" : I18n.tr("Models")
        onClicked: {
            if (!CoralEngine.reachable) {
                CoralEngine.start();
                CoralEngine.refresh();
            } else {
                root.modelsRequested();
            }
        }
    }

    // ── cards ───────────────────────────────────────────────────
    Flickable {
        anchors.top: head.bottom
        anchors.topMargin: Tokens.space5
        anchors.bottom: parent.bottom
        x: Tokens.appPagePadding
        width: parent.width - Tokens.appPagePadding * 2
        visible: root.loaded
        clip: true
        contentHeight: grid.height + Tokens.space5
        boundsBehavior: Flickable.StopAtBounds

        Grid {
            id: grid
            width: parent.width
            columns: width >= Tokens.coralCardMin * 2 + spacing ? 2 : 1
            spacing: Tokens.space4
            readonly property real cell: (width - spacing * (columns - 1)) / columns

            // Speed
            DashCard {
                title: I18n.tr("Speed")
                Row {
                    spacing: Tokens.space2
                    StyledText {
                        id: speedBig
                        style: "appNumeral"
                        color: Colors.on.surface
                        text: root.num(root.st.decode, 1)
                    }
                    StyledText {
                        anchors.baseline: speedBig.baseline
                        style: "bodyLg"
                        color: Colors.on.surfaceVariant
                        text: I18n.tr("tok/s writing")
                    }
                }
                Row {
                    width: parent.width
                    height: Tokens.coralSpark
                    spacing: Tokens.space1
                    Accessible.role: Accessible.Graphic
                    Accessible.name: I18n.tr("The last answers' speeds")
                    readonly property var bars: root.st.history ?? []
                    readonly property real peak: Math.max(1, ...bars)
                    Repeater {
                        model: parent.bars
                        Rectangle {
                            required property var modelData
                            required property int index
                            anchors.bottom: parent.bottom
                            width: (parent.width - parent.spacing * 11) / 12
                            height: Math.max(Tokens.space1, parent.height * modelData / parent.peak)
                            topLeftRadius: Tokens.radiusXs
                            topRightRadius: Tokens.radiusXs
                            color: index === parent.bars.length - 1 ? Colors.primary : Colors.primaryContainer
                        }
                    }
                }
                KeyValue {
                    key: I18n.tr("Reading the prompt")
                    value: I18n.tr("%1 tok/s", root.num(root.st.prefill))
                }
                KeyValue {
                    key: I18n.tr("Estimate for this computer")
                    value: "~" + I18n.tr("%1 tok/s", root.num(root.e.plan?.tps))
                }
            }

            // Context
            DashCard {
                id: context
                readonly property real share: (root.st.ctx_used ?? 0) / Math.max(1, root.e.ctx ?? 1)
                title: I18n.tr("Context")
                Row {
                    spacing: Tokens.space2
                    StyledText {
                        id: ctxBig
                        style: "appNumeral"
                        color: Colors.on.surface
                        text: Math.round(context.share * 100) + "%"
                    }
                    StyledText {
                        anchors.baseline: ctxBig.baseline
                        style: "bodyLg"
                        color: Colors.on.surfaceVariant
                        text: I18n.tr("of %1K", Math.round((root.e.ctx ?? 0) / 1024))
                    }
                }
                Bar {
                    share: context.share
                }
                KeyValue {
                    key: I18n.tr("KV cache")
                    value: (root.e.kv_quant ?? "") + " · " + I18n.tr("%1 GB", root.num(root.e.plan?.kv_gb, 1))
                }
                KeyValue {
                    key: I18n.tr("Engine")
                    value: (root.e.backend ?? "").toUpperCase() + " · " + I18n.tr("%1 / %2 threads", root.e.threads ?? 0, root.e.batch_threads ?? 0)
                }
            }

            // Where the model is
            DashCard {
                id: where
                readonly property real g: root.e.gpu_gb || root.e.plan?.gpu_gb || 0
                readonly property real c: root.e.cpu_gb || root.e.plan?.cpu_gb || 0
                title: I18n.tr("Where the model is")
                Row {
                    width: parent.width
                    height: Tokens.coralBar
                    spacing: Tokens.spaceHalf
                    Accessible.role: Accessible.Graphic
                    Accessible.name: I18n.tr("%1 GB on the GPU, %2 GB in RAM", root.num(parent.g, 1), root.num(parent.c, 1))
                    Rectangle {
                        visible: where.g > 0
                        width: (parent.width - parent.spacing) * where.g / Math.max(0.01, where.g + where.c)
                        height: parent.height
                        radius: Tokens.pill(height)
                        color: Colors.primary
                    }
                    Rectangle {
                        visible: where.c > 0
                        width: (parent.width - parent.spacing) * where.c / Math.max(0.01, where.g + where.c)
                        height: parent.height
                        radius: Tokens.pill(height)
                        color: Colors.tertiaryContainer
                    }
                }
                Row {
                    spacing: Tokens.space4
                    Repeater {
                        model: [{ c: Colors.primary, t: I18n.tr("GPU %1 GB", root.num(where.g, 1)) },
                            { c: Colors.tertiaryContainer, t: I18n.tr("RAM %1 GB", root.num(where.c, 1)) }]
                        Row {
                            required property var modelData
                            spacing: Tokens.space2
                            Rectangle {
                                anchors.verticalCenter: parent.verticalCenter
                                width: Tokens.space2_5
                                height: width
                                radius: Tokens.pill(width)
                                color: modelData.c
                            }
                            StyledText {
                                style: "labelMd"
                                color: Colors.on.surfaceVariant
                                text: modelData.t
                            }
                        }
                    }
                }
                KeyValue {
                    visible: (root.e.layers?.[1] ?? 0) > 0
                    key: I18n.tr("Layers on the GPU")
                    value: I18n.tr("%1 of %2", root.e.layers?.[0] ?? 0, root.e.layers?.[1] ?? 0)
                }
            }

            // The GPU
            DashCard {
                title: root.gpu.name || I18n.tr("No GPU")
                KeyValue {
                    visible: (root.gpu.mem_total ?? 0) > 0
                    key: I18n.tr("VRAM")
                    value: I18n.tr("%1 / %2 GB", root.num((root.gpu.mem_used ?? 0) / 1024, 1), Math.round((root.gpu.mem_total ?? 0) / 1024))
                }
                Bar {
                    visible: (root.gpu.mem_total ?? 0) > 0
                    share: (root.gpu.mem_used ?? 0) / Math.max(1, root.gpu.mem_total ?? 1)
                }
                KeyValue {
                    visible: !!root.gpu.vendor
                    key: I18n.tr("Load · Heat · Power")
                    value: Math.round(root.gpu.util ?? 0) + "% · " + Math.round(root.gpu.temp ?? 0) + " °C · " + Math.round(root.gpu.power ?? 0) + " W"  // i18n: keep (units)
                }
                KeyValue {
                    key: I18n.tr("RAM")
                    value: I18n.tr("%1 / %2 GB", root.num(root.hw.ram_used, 1), Math.round(root.hw.ram_total ?? 0))
                }
            }
        }
    }

    component DashCard: Rectangle {
        property string title: ""
        default property alias body: inner.data
        width: grid.cell
        height: inner.implicitHeight + Tokens.appCardPadding * 2
        radius: Tokens.radiusXl
        color: Colors.surfaceContainerHigh
        Accessible.role: Accessible.Grouping
        Accessible.name: title
        Column {
            id: inner
            x: Tokens.appCardPadding
            y: Tokens.appCardPadding
            width: parent.width - Tokens.appCardPadding * 2
            spacing: Tokens.space3
            StyledText {
                width: parent.width
                elide: Text.ElideRight
                style: "titleMdEmphasized"
                color: Colors.on.surface
                text: parent.parent.title
            }
        }
    }
    component KeyValue: Item {
        property string key: ""
        property string value: ""
        width: parent?.width ?? 0
        height: k.implicitHeight
        Accessible.role: Accessible.StaticText
        Accessible.name: key + ": " + value
        StyledText {
            id: k
            width: parent.width - v.implicitWidth - Tokens.space3
            elide: Text.ElideRight
            style: "bodyMd"
            color: Colors.on.surfaceVariant
            text: parent.key
        }
        StyledText {
            id: v
            anchors.right: parent.right
            style: "bodyMd"
            color: Colors.on.surface
            text: parent.value
        }
    }
    component Bar: Rectangle {
        property real share: 0
        width: parent?.width ?? 0
        height: Tokens.coralBar
        radius: Tokens.pill(height)
        color: Colors.surfaceContainer
        Accessible.role: Accessible.ProgressBar
        Accessible.name: Math.round(share * 100) + "%"
        Rectangle {
            width: parent.width * Math.max(0, Math.min(1, parent.share))
            height: parent.height
            radius: parent.radius
            color: Colors.primary
        }
    }
}
