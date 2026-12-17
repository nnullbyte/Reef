import QtQuick
import qs.theme
import qs.services
import qs.components

// The Coral app's Models page (apps/CoralFramework, first frame): the catalog with what fits
// this computer. A title and the hardware line, filters (Fits / Downloaded / All) and an
// order (Smartest / Best at code / Fastest), then the models as one group of rows on
// surface-container-high (coral-model-row): name and maker, size and context; a fit chip;
// the speed (measured once used, else estimated); and Load, Unload, the download size or
// the download's Pause and Cancel. Clicking a row opens it: its quants as chips (the
// chosen one primary) and its intelligence and code scores as bars. A downloaded model's
// tune button opens its settings under the row (CoralModelSettings, apps/CoralModelSettings).
Item {
    id: root

    property string filter: "fits"
    property string order: "smart"
    property string open: ""                // the row that shows its quants
    property string tuning: ""              // the row that shows its settings
    property var chosen: ({})              // key → quant picked on its row

    Component.onCompleted: CoralEngine.watch(true)
    Component.onDestruction: CoralEngine.watch(false)

    readonly property var hw: CoralEngine.hardware
    readonly property var gpu: hw.gpu ?? {}

    // The quant a row shows: picked, else what's loaded, else the first downloaded, else
    // the best for this computer.
    function quantOf(m) {
        if (chosen[m.key])
            return chosen[m.key];
        if (CoralEngine.engine.model === m.key)
            return CoralEngine.engine.quant;
        return (m.installed ?? [])[0] ?? m.best?.quant ?? (m.quants[0]?.quant ?? "");
    }
    function q(m) {
        const name = quantOf(m);
        return (m.quants ?? []).find(x => x.quant === name) ?? {};
    }
    function pick(key, quant) {
        const c = Object.assign({}, chosen);
        c[key] = quant;
        chosen = c;
    }

    readonly property var models: {
        const list = CoralEngine.catalog.filter(m => filter === "all" ? true
            : filter === "downloaded" ? (m.installed ?? []).length > 0
            : ["GPU", "Hybrid"].includes(q(m).fit) || (m.installed ?? []).length > 0);
        const by = order === "code" ? (m => m.code) : order === "fast" ? (m => q(m).tps ?? 0) : (m => q(m).iq ?? m.iq);
        return list.slice().sort((a, b) => by(b) - by(a));
    }

    function gb(mib) {
        return I18n.tr("%1 GB", Math.round((mib ?? 0) / 1024));
    }
    function sizeLabel(m) {
        const parts = [m.maker];
        parts.push(m.moe ? I18n.tr("MoE %1B · %2B active", m.total_b, m.active_b) : I18n.tr("dense %1B", m.total_b));
        if (m.ctx)
            parts.push(I18n.tr("%1K context", Math.round(m.ctx / 1024)));
        return parts.join(" · ");
    }
    readonly property var fits: ({
        GPU: { icon: "bolt", text: I18n.tr("On the GPU"), fill: Colors.primaryContainer, ink: Colors.on.primaryContainer },
        Hybrid: { icon: "contrast", text: I18n.tr("GPU + RAM"), fill: Colors.secondaryContainer, ink: Colors.on.secondaryContainer },
        Tight: { icon: "hard_drive", text: I18n.tr("Partly from disk"), fill: Colors.surfaceContainerHighest, ink: Colors.on.surfaceVariant },
        Disk: { icon: "hard_drive", text: I18n.tr("From disk"), fill: Colors.surfaceContainerHighest, ink: Colors.on.surfaceVariant }
    })

    Column {
        id: head
        x: Tokens.appPagePadding
        y: Tokens.space4
        width: parent.width - Tokens.appPagePadding * 2
        spacing: Tokens.space1

        StyledText {
            style: "settingsTitle"
            color: Colors.on.surface
            text: I18n.tr("Models")
            Accessible.role: Accessible.Heading
        }
        StyledText {
            width: parent.width
            elide: Text.ElideRight
            style: "bodyMd"
            color: Colors.on.surfaceVariant
            visible: CoralEngine.reachable
            text: [root.gpu.name || I18n.tr("No GPU"),
                (root.gpu.mem_total ?? 0) > 0 ? I18n.tr("%1 VRAM", root.gb(root.gpu.mem_total)) : "",
                I18n.tr("%1 RAM", I18n.tr("%1 GB", Math.round(root.hw.ram_total ?? 0))),
                (CoralEngine.engine.backend ?? "").toUpperCase()].filter(s => s !== "").join(" · ")
        }
        Item {
            width: 1
            height: Tokens.space3
        }
        Flow {
            width: parent.width
            spacing: Tokens.space3
            visible: CoralEngine.reachable
            SegmentedButtons {
                width: implicitWidth
                label: I18n.tr("Show")
                options: [{ value: "fits", label: I18n.tr("Fits") }, { value: "downloaded", label: I18n.tr("Downloaded") }, { value: "all", label: I18n.tr("All") }]
                current: root.filter
                onSelected: v => root.filter = v
            }
            SegmentedButtons {
                width: implicitWidth
                label: I18n.tr("Order")
                options: [{ value: "smart", label: I18n.tr("Smartest") }, { value: "code", label: I18n.tr("Best at code") }, { value: "fast", label: I18n.tr("Fastest") }]
                current: root.order
                onSelected: v => root.order = v
            }
        }
        StyledText {
            width: parent.width
            visible: CoralEngine.lastError !== ""
            wrapMode: Text.Wrap
            topPadding: Tokens.space2
            style: "bodyMd"
            color: Colors.error
            text: CoralEngine.lastError
        }
    }

    EmptyState {
        anchors.centerIn: parent
        visible: !CoralEngine.reachable && CoralEngine.asked
        icon: "memory"
        text: CoralEngine.error !== "" ? I18n.tr("Coral isn't running") : I18n.tr("Looking for Coral…")
        buttonText: I18n.tr("Start Coral")
        onClicked: {
            CoralEngine.start();
            CoralEngine.refresh();
        }
    }

    ListView {
        id: list
        anchors.top: head.bottom
        anchors.topMargin: Tokens.space4
        anchors.bottom: parent.bottom
        x: Tokens.appPagePadding
        width: parent.width - Tokens.appPagePadding * 2
        visible: CoralEngine.reachable
        clip: true
        spacing: Tokens.spaceHalf
        boundsBehavior: Flickable.StopAtBounds
        model: root.models
        footer: Item {
            width: 1
            height: Tokens.space5
        }

        delegate: Rectangle {
            id: row
            required property var modelData
            required property int index
            readonly property var m: modelData
            readonly property var qq: root.q(m)
            readonly property string quant: root.quantOf(m)
            readonly property bool installed: (m.installed ?? []).includes(quant)
            readonly property bool loaded: CoralEngine.engine.model === m.key && CoralEngine.engine.quant === quant && CoralEngine.ready
            readonly property var job: CoralEngine.downloadOf(m.key, quant)
            readonly property bool isOpen: root.open === m.key
            readonly property var fit: root.fits[qq.fit] ?? root.fits.Disk
            property bool confirming: false

            width: list.width
            height: Math.max(Tokens.coralModelRow, body.implicitHeight + Tokens.space4 * 2)
            topLeftRadius: index === 0 ? Tokens.radiusXl : Tokens.radiusXs
            topRightRadius: topLeftRadius
            bottomLeftRadius: index === list.count - 1 ? Tokens.radiusXl : Tokens.radiusXs
            bottomRightRadius: bottomLeftRadius
            color: isOpen ? Colors.surfaceContainerHighest : Colors.surfaceContainerHigh
            Accessible.role: Accessible.ListItem
            Accessible.name: m.name + ", " + fit.text + ", " + (qq.measured ? I18n.tr("%1 tokens a second, measured", Math.round(qq.tps ?? 0))
                : I18n.tr("about %1 tokens a second", Math.round(qq.tps ?? 0)))

            Timer {
                running: row.confirming
                interval: 3000
                onTriggered: row.confirming = false
            }
            MouseArea {
                anchors.fill: parent
                cursorShape: Qt.PointingHandCursor
                onClicked: root.open = row.isOpen ? "" : row.m.key
            }

            Column {
                id: body
                x: Tokens.space5
                y: Tokens.space4
                width: parent.width - Tokens.space5 * 2
                spacing: Tokens.space3

                Item {
                    width: parent.width
                    height: Math.max(names.implicitHeight, Tokens.appTool)

                    Column {
                        id: names
                        anchors.left: parent.left
                        anchors.right: fitChip.left
                        anchors.rightMargin: Tokens.space4
                        anchors.verticalCenter: parent.verticalCenter
                        StyledText {
                            width: parent.width
                            elide: Text.ElideRight
                            style: "titleMdEmphasized"
                            color: Colors.on.surface
                            text: row.m.name
                        }
                        StyledText {
                            width: parent.width
                            elide: Text.ElideRight
                            style: "bodyMd"
                            color: Colors.on.surfaceVariant
                            text: root.sizeLabel(row.m)
                        }
                    }

                    // fit
                    Rectangle {
                        id: fitChip
                        anchors.right: speed.left
                        anchors.rightMargin: Tokens.space4
                        anchors.verticalCenter: parent.verticalCenter
                        width: fitRow.implicitWidth + Tokens.space3 * 2
                        height: Tokens.coralChip
                        radius: Tokens.pill(height)
                        color: row.fit.fill
                        Row {
                            id: fitRow
                            anchors.centerIn: parent
                            spacing: Tokens.space1
                            Icon {
                                anchors.verticalCenter: parent.verticalCenter
                                name: row.fit.icon
                                filled: true
                                size: Tokens.iconSm
                                color: row.fit.ink
                            }
                            StyledText {
                                anchors.verticalCenter: parent.verticalCenter
                                style: "buttonLabel"
                                color: row.fit.ink
                                text: row.fit.text
                            }
                        }
                    }

                    // speed
                    Item {
                        id: speed
                        anchors.right: actions.left
                        anchors.rightMargin: Tokens.space4
                        anchors.verticalCenter: parent.verticalCenter
                        width: Math.max(Tokens.coralSpeedCol, speedRow.implicitWidth)
                        height: speedRow.implicitHeight
                        Row {
                            id: speedRow
                            spacing: Tokens.space1
                            StyledText {
                                id: speedNum
                                style: "headlineSm"
                                color: Colors.on.surface
                                text: "~" + ((row.qq.tps ?? 0) >= 10 ? Math.round(row.qq.tps) : (row.qq.tps ?? 0).toFixed(1))
                            }
                            StyledText {
                                anchors.baseline: speedNum.baseline
                                style: "bodyMd"
                                // Measured once used (primary), else estimated.
                                color: row.qq.measured ? Colors.primary : Colors.on.surfaceVariant
                                text: I18n.tr("tok/s")
                            }
                        }
                    }

                    // actions
                    Row {
                        id: actions
                        anchors.right: parent.right
                        anchors.verticalCenter: parent.verticalCenter
                        spacing: Tokens.space2
                        layoutDirection: Qt.RightToLeft

                        CoralPill {
                            visible: row.loaded
                            icon: "eject"
                            text: I18n.tr("Unload")
                            tone: "tonal"
                            enabledState: CoralEngine.pending === ""
                            onClicked: CoralEngine.unload()
                        }
                        CoralPill {
                            visible: row.installed && !row.loaded
                            icon: CoralEngine.pending === row.m.key ? "hourglass_top" : "play_arrow"
                            text: CoralEngine.pending === row.m.key ? I18n.tr("Loading…") : I18n.tr("Load")
                            tone: "primary"
                            enabledState: CoralEngine.pending === ""
                            onClicked: CoralEngine.load(row.m.key, row.quant)
                        }
                        CoralToolButton {
                            anchors.verticalCenter: parent.verticalCenter
                            visible: (row.m.installed ?? []).length > 0
                            icon: "tune"
                            label: I18n.tr("Settings for %1", row.m.name)
                            color: root.tuning === row.m.key ? Colors.on.secondaryContainer : Colors.on.surfaceVariant
                            fill: root.tuning === row.m.key ? Colors.secondaryContainer : Qt.alpha(Colors.surfaceContainerHigh, 0)
                            filled: root.tuning === row.m.key
                            onClicked: root.tuning = root.tuning === row.m.key ? "" : row.m.key
                        }
                        CoralToolButton {
                            anchors.verticalCenter: parent.verticalCenter
                            visible: row.installed
                            icon: row.confirming ? "delete_forever" : "delete"
                            label: row.confirming ? I18n.tr("Delete %1 for good", row.quant) : I18n.tr("Delete %1", row.quant)
                            color: row.confirming ? Colors.error : Colors.on.surfaceVariant
                            onClicked: row.confirming ? CoralEngine.remove(row.m.key, row.quant) : (row.confirming = true)
                        }
                        CoralPill {
                            visible: !row.installed && !row.job
                            icon: "download"
                            text: I18n.tr("%1 GB", row.qq.size_gb ?? "?")
                            label: I18n.tr("Download %1 (%2 GB)", row.m.name, row.qq.size_gb ?? "?")
                            onClicked: CoralEngine.download(row.m.key, row.quant)
                        }
                        CoralPill {
                            visible: !!row.job
                            icon: "close"
                            label: I18n.tr("Cancel the download")
                            onClicked: CoralEngine.control(row.job.id, "cancel")
                        }
                        CoralPill {
                            visible: !!row.job && row.job.state !== "error"
                            icon: row.job?.state === "paused" ? "play_arrow" : "pause"
                            label: row.job?.state === "paused" ? I18n.tr("Resume the download") : I18n.tr("Pause the download")
                            onClicked: CoralEngine.control(row.job.id, row.job.state === "paused" ? "resume" : "pause")
                        }
                    }
                }

                // Its settings (the tune button).
                Loader {
                    width: parent.width
                    active: root.tuning === row.m.key
                    visible: active
                    sourceComponent: Item {
                        width: parent?.width ?? 0
                        implicitHeight: panel.implicitHeight
                        // Clicks here don't fold the row.
                        MouseArea {
                            anchors.fill: parent
                        }
                        CoralModelSettings {
                            id: panel
                            width: parent.width
                            modelKey: row.m.key
                        }
                    }
                }

                // A download: its bar, then how far, how fast and how long.
                Item {
                    width: parent.width
                    height: Tokens.coralBar * 2
                    visible: !!row.job
                    Rectangle {
                        anchors.verticalCenter: parent.verticalCenter
                        width: parent.width - dlText.implicitWidth - Tokens.space3
                        height: Tokens.coralBar
                        radius: Tokens.pill(height)
                        color: Colors.surfaceContainer
                        Rectangle {
                            width: parent.width * Math.min(1, (row.job?.done ?? 0) / Math.max(1, row.job?.total ?? 1))
                            height: parent.height
                            radius: parent.radius
                            color: row.job?.state === "error" ? Colors.error : Colors.tertiary
                        }
                    }
                    StyledText {
                        id: dlText
                        anchors.right: parent.right
                        anchors.verticalCenter: parent.verticalCenter
                        style: "monoMd"
                        color: row.job?.state === "error" ? Colors.error : Colors.on.surfaceVariant
                        text: !row.job ? "" : row.job.state === "error" ? row.job.error
                            : row.job.state === "paused" ? I18n.tr("%1 / %2 GB · paused", (row.job.done / 1e9).toFixed(1), (row.job.total / 1e9).toFixed(1))
                            : row.job.state === "queued" ? I18n.tr("waiting")
                            : I18n.tr("%1 / %2 GB · %3 MB/s · %4", (row.job.done / 1e9).toFixed(1), (row.job.total / 1e9).toFixed(1),
                                Math.round(row.job.speed / 1e6), root.eta(row.job))
                    }
                }

                // Open: the quants, then the scores.
                Flow {
                    width: parent.width
                    spacing: Tokens.space2
                    visible: row.isOpen
                    Repeater {
                        model: row.isOpen ? row.m.quants : []
                        Rectangle {
                            id: chip
                            required property var modelData
                            readonly property bool on: modelData.quant === row.quant
                            readonly property bool have: (row.m.installed ?? []).includes(modelData.quant)
                            width: chipRow.implicitWidth + Tokens.space3 * 2
                            height: Tokens.coralQuant
                            radius: Tokens.radiusMd
                            color: on ? Colors.primary : Colors.surfaceContainer
                            activeFocusOnTab: true
                            Accessible.role: Accessible.RadioButton
                            Accessible.checked: on
                            Accessible.name: I18n.tr("%1, %2 GB", modelData.quant, modelData.size_gb) + (have ? ", " + I18n.tr("downloaded") : "")
                            Keys.onReturnPressed: root.pick(row.m.key, modelData.quant)
                            Keys.onSpacePressed: root.pick(row.m.key, modelData.quant)
                            border.width: activeFocus ? 2 : 0
                            border.color: on ? Colors.on.primary : Colors.primary
                            Row {
                                id: chipRow
                                anchors.centerIn: parent
                                spacing: Tokens.space2
                                Icon {
                                    anchors.verticalCenter: parent.verticalCenter
                                    visible: chip.on || chip.have
                                    name: chip.on ? "check" : "download_done"
                                    size: Tokens.iconSm
                                    color: chip.on ? Colors.on.primary : Colors.on.surfaceVariant
                                }
                                StyledText {
                                    anchors.verticalCenter: parent.verticalCenter
                                    style: "buttonLabel"
                                    color: chip.on ? Colors.on.primary : Colors.on.surface
                                    text: chip.modelData.quant
                                }
                                StyledText {
                                    anchors.verticalCenter: parent.verticalCenter
                                    style: "labelSm"
                                    color: chip.on ? Colors.on.primary : Colors.on.surfaceVariant
                                    text: I18n.tr("%1 GB", chip.modelData.size_gb)
                                }
                            }
                            MouseArea {
                                anchors.fill: parent
                                cursorShape: Qt.PointingHandCursor
                                onClicked: root.pick(row.m.key, chip.modelData.quant)
                            }
                        }
                    }
                }
                Row {
                    width: parent.width
                    spacing: Tokens.space5
                    visible: row.isOpen
                    Repeater {
                        model: [{ label: I18n.tr("Intelligence"), value: row.qq.iq ?? row.m.iq, color: Colors.primary },
                            { label: I18n.tr("Code"), value: row.m.code, color: Colors.secondary }]
                        Column {
                            required property var modelData
                            width: (row.width - Tokens.space5 * 3) / 2
                            spacing: Tokens.space1
                            Accessible.role: Accessible.ProgressBar
                            Accessible.name: modelData.label + " " + modelData.value
                            StyledText {
                                style: "labelMd"
                                color: Colors.on.surfaceVariant
                                text: modelData.label
                            }
                            Rectangle {
                                width: parent.width
                                height: Tokens.coralBar
                                radius: Tokens.pill(height)
                                color: Colors.surfaceContainer
                                Rectangle {
                                    width: parent.width * Math.max(0, Math.min(1, modelData.value / 100))
                                    height: parent.height
                                    radius: parent.radius
                                    color: modelData.color
                                }
                            }
                        }
                    }
                }
                StyledText {
                    width: parent.width
                    visible: row.isOpen && (row.m.blurb ?? "") !== ""
                    wrapMode: Text.Wrap
                    style: "bodyMd"
                    color: Colors.on.surfaceVariant
                    text: row.m.blurb ?? ""   // i18n: keep (from Coral's catalog)
                }
            }
        }
    }

    function eta(j) {
        const left = (j.total - j.done) / Math.max(1, j.speed);
        return left > 3600 ? I18n.tr("%1 h", Math.round(left / 360) / 10) : left > 60 ? I18n.tr("%1 min", Math.round(left / 60)) : I18n.tr("%1 s", Math.round(left));
    }
}
