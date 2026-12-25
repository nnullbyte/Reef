import QtQuick
import Quickshell
import qs.theme
import qs.services
import qs.components

// The Coral app's Workflows & models page (from Images): Import workflow and Open ComfyUI; Reef's
// workflows and yours as one card of rows (coral-workflow-row): the name with a Reef or Yours tag, what
// it's for, Default or Use, and what's missing (its download size, one click fetches it); the models
// on disk by kind.
Flickable {
    id: root

    contentHeight: col.implicitHeight + Tokens.space8
    clip: true
    boundsBehavior: Flickable.StopAtBounds

    component Tag: Rectangle {
        property string text: ""
        property string tone: "reef"        // reef | yours | missing | plain
        implicitWidth: tagText.implicitWidth + Tokens.space2 * 2
        implicitHeight: Tokens.coralTag
        radius: Tokens.pill(height)
        color: tone === "reef" ? Colors.primaryContainer : tone === "yours" ? Colors.tertiaryContainer
            : tone === "missing" ? Colors.errorContainer : Colors.surfaceContainerHighest
        StyledText {
            id: tagText
            anchors.centerIn: parent
            style: "labelSm"
            color: parent.tone === "reef" ? Colors.on.primaryContainer : parent.tone === "yours" ? Colors.on.tertiaryContainer
                : parent.tone === "missing" ? Colors.on.errorContainer : Colors.on.surface
            text: parent.text
        }
    }

    Column {
        id: col
        width: Math.min(root.width - Tokens.space4 * 2, Tokens.coralAppColumn)
        x: (root.width - width) / 2
        y: Tokens.space2
        spacing: Tokens.space3

        Item {
            width: parent.width
            height: Tokens.coralControl
            CoralQuiet {
                icon: "arrow_back"
                text: I18n.tr("Images")
                onClicked: Coral.appPage = "images"
            }
            StyledText {
                anchors.centerIn: parent
                style: "bodySm"
                color: Colors.on.surfaceVariant
                text: I18n.tr("ComfyUI %1 · %2 GB of models", CoralImages.state.version ?? "",
                    Math.round((CoralImages.state.models ?? []).reduce((a, m) => a + m.size_gb, 0)))
            }
            Row {
                anchors.right: parent.right
                CoralToolButton {
                    size: Tokens.coralControl
                    icon: "upload_file"
                    label: I18n.tr("Import workflow")
                    enabledState: CoralImages.installed
                    onClicked: FilePicker.open({ title: I18n.tr("Import a ComfyUI workflow"), multiple: false }, paths => {
                        if (paths.length > 0)
                            CoralImages.importFile(paths[0]);
                    })
                }
                CoralToolButton {
                    size: Tokens.coralControl
                    icon: "open_in_new"
                    label: I18n.tr("Open ComfyUI")
                    enabledState: CoralImages.installed
                    onClicked: CoralImages.openComfy()
                }
            }
        }
        StyledText {
            width: parent.width
            visible: CoralImages.error !== ""
            wrapMode: Text.Wrap
            style: "bodySm"
            color: Colors.error
            text: CoralImages.error
        }

        // ── workflows ───────────────────────────────────────────
        StyledText {
            leftPadding: Tokens.space1
            style: "labelMd"
            color: Colors.on.surfaceVariant
            text: I18n.tr("Workflows")
        }
        Column {
            width: parent.width
            spacing: Tokens.spaceHalf
            Repeater {
                model: CoralImages.workflows
                Rectangle {
                    id: wrow
                    required property var modelData
                    required property int index
                    readonly property var w: modelData
                    readonly property var missing: (w.models ?? []).filter(m => !m.have)
                    readonly property var job: missing.map(m => CoralImages.downloadOf(m.folder + "/" + m.file)).find(j => j) ?? null
                    readonly property bool isDefault: w.id === CoralImages.defaultId
                    property bool confirming: false
                    width: parent.width
                    height: Math.max(Tokens.coralWorkflowRow, wcol.implicitHeight + Tokens.space3 * 2)
                    topLeftRadius: index === 0 ? Tokens.radiusLg : Tokens.radiusXs
                    topRightRadius: topLeftRadius
                    bottomLeftRadius: index === CoralImages.workflows.length - 1 ? Tokens.radiusLg : Tokens.radiusXs
                    bottomRightRadius: bottomLeftRadius
                    color: Colors.surfaceContainerLow
                    Timer {
                        running: wrow.confirming
                        interval: 3000
                        onTriggered: wrow.confirming = false
                    }
                    Column {
                        id: wcol
                        x: Tokens.space4
                        anchors.verticalCenter: parent.verticalCenter
                        width: parent.width - x - wactions.width - Tokens.space4 * 2
                        spacing: Tokens.spaceHalf
                        Row {
                            spacing: Tokens.space2
                            StyledText {
                                anchors.verticalCenter: parent.verticalCenter
                                width: Math.min(implicitWidth, wcol.width - wtag.width - Tokens.space2)
                                elide: Text.ElideRight
                                style: "tileLabel"
                                color: Colors.on.surface
                                text: wrow.w.name
                            }
                            Tag {
                                id: wtag
                                anchors.verticalCenter: parent.verticalCenter
                                tone: wrow.w.source === "reef" ? "reef" : "yours"
                                text: wrow.w.source === "reef" ? (wrow.w.edited ? I18n.tr("Reef · edited") : I18n.tr("Reef")) : I18n.tr("Yours")
                            }
                        }
                        StyledText {
                            width: parent.width
                            wrapMode: Text.Wrap
                            style: "bodySm"
                            color: (wrow.w.note ?? "") !== "" && wrow.w.note !== "converting" ? Colors.error : Colors.on.surfaceVariant
                            text: (wrow.w.note ?? "") !== "" && wrow.w.note !== "converting" ? wrow.w.note
                                : wrow.w.note === "converting" ? I18n.tr("Gets ready the first time it runs")
                                : wrow.w.about !== "" ? wrow.w.about
                                : (wrow.w.models ?? []).map(m => m.file.replace(/\.(safetensors|gguf|pth?)$/, "")).join(" · ")
                        }
                        // A download under way.
                        Row {
                            visible: wrow.job !== null
                            spacing: Tokens.space3
                            Rectangle {
                                anchors.verticalCenter: parent.verticalCenter
                                width: wcol.width * 0.4
                                height: Tokens.coralBar
                                radius: Tokens.pill(height)
                                color: Colors.surfaceContainer
                                Rectangle {
                                    width: parent.width * (wrow.job && wrow.job.total > 0 ? wrow.job.done / wrow.job.total : 0)
                                    height: parent.height
                                    radius: parent.radius
                                    color: Colors.tertiary
                                }
                            }
                            StyledText {
                                anchors.verticalCenter: parent.verticalCenter
                                width: wcol.width * 0.6 - Tokens.space3
                                elide: Text.ElideMiddle
                                style: "labelLg"
                                color: Colors.on.surfaceVariant
                                text: wrow.job ? I18n.tr("%1 · %2 MB/s", wrow.job.file, (wrow.job.speed / 1e6).toFixed(1)) : ""
                            }
                        }
                    }
                    Row {
                        id: wactions
                        anchors.right: parent.right
                        anchors.rightMargin: Tokens.space4
                        anchors.verticalCenter: parent.verticalCenter
                        spacing: Tokens.space2
                        Tag {
                            anchors.verticalCenter: parent.verticalCenter
                            visible: wrow.missing.length > 0 && wrow.job === null
                            tone: "missing"
                            text: wrow.missing.length === 1 ? I18n.tr("Missing a model") : I18n.tr("Missing %1 models", wrow.missing.length)
                        }
                        Tag {
                            anchors.verticalCenter: parent.verticalCenter
                            visible: wrow.isDefault
                            tone: "plain"
                            text: I18n.tr("Default")
                        }
                        CoralPill {
                            size: Tokens.coralControl
                            anchors.verticalCenter: parent.verticalCenter
                            visible: wrow.missing.length > 0 && wrow.job === null && (wrow.w.missing_unknown ?? []).length === 0
                            icon: "download"
                            text: I18n.tr("%1 GB", wrow.w.missing_gb)
                            label: I18n.tr("Download %1 GB for %2", wrow.w.missing_gb, wrow.w.name)
                            onClicked: CoralImages.download(wrow.w.id)
                        }
                        CoralPill {
                            size: Tokens.coralControl
                            anchors.verticalCenter: parent.verticalCenter
                            visible: wrow.job !== null
                            icon: "close"
                            label: I18n.tr("Stop the download")
                            onClicked: CoralImages.cancelDownload(wrow.job.key)
                        }
                        CoralPill {
                            size: Tokens.coralControl
                            anchors.verticalCenter: parent.verticalCenter
                            visible: !wrow.isDefault && wrow.missing.length === 0 && !wrow.w.edit
                            text: I18n.tr("Use")
                            label: I18n.tr("Use %1 for new pictures", wrow.w.name)
                            onClicked: CoralImages.setDefault(wrow.w.id)
                        }
                        CoralToolButton {
                            anchors.verticalCenter: parent.verticalCenter
                            visible: wrow.w.source !== "reef" || wrow.w.edited
                            icon: wrow.confirming ? "delete_forever" : wrow.w.source === "reef" ? "restart_alt" : "delete"
                            label: wrow.w.source === "reef" ? I18n.tr("Back to Reef's settings")
                                : wrow.confirming ? I18n.tr("Delete for good") : I18n.tr("Delete the workflow")
                            color: wrow.confirming ? Colors.error : Colors.on.surfaceVariant
                            onClicked: wrow.w.source === "reef" || wrow.confirming ? CoralImages.remove(wrow.w.id) : (wrow.confirming = true)
                        }
                    }
                }
            }
        }

        // ── models on disk ──────────────────────────────────────
        StyledText {
            leftPadding: Tokens.space1
            style: "labelMd"
            color: Colors.on.surfaceVariant
            text: I18n.tr("Models")
        }
        Column {
            id: modelsCol
            width: parent.width
            spacing: Tokens.spaceHalf
            readonly property var kinds: {
                const names = { diffusion_models: I18n.tr("Diffusion"), checkpoints: I18n.tr("Checkpoints"), text_encoders: I18n.tr("Text encoders"),
                    vae: I18n.tr("VAE"), loras: I18n.tr("LoRAs"), upscale_models: I18n.tr("Upscalers") };
                const out = [];
                for (const m of CoralImages.state.models ?? []) {
                    const k = names[m.folder] ?? m.folder;
                    let g = out.find(x => x.name === k);
                    if (!g)
                        out.push(g = { name: k, files: [] });
                    g.files.push(m.file.replace(/\.(safetensors|gguf|pth?|ckpt|sft)$/, "") + " · " + m.size_gb + " GB");
                }
                return out;
            }
            StyledText {
                visible: modelsCol.kinds.length === 0
                leftPadding: Tokens.space1
                style: "bodySm"
                color: Colors.on.surfaceVariant
                text: I18n.tr("No models yet: download a workflow's above.")
            }
            Repeater {
                model: modelsCol.kinds
                Rectangle {
                    required property var modelData
                    required property int index
                    width: parent.width
                    height: Math.max(Tokens.coralWorkflowRow, mcol.implicitHeight + Tokens.space3 * 2)
                    topLeftRadius: index === 0 ? Tokens.radiusLg : Tokens.radiusXs
                    topRightRadius: topLeftRadius
                    bottomLeftRadius: index === modelsCol.kinds.length - 1 ? Tokens.radiusLg : Tokens.radiusXs
                    bottomRightRadius: bottomLeftRadius
                    color: Colors.surfaceContainerLow
                    Column {
                        id: mcol
                        x: Tokens.space4
                        anchors.verticalCenter: parent.verticalCenter
                        width: parent.width - Tokens.space4 * 2
                        StyledText {
                            style: "tileLabel"
                            color: Colors.on.surface
                            text: modelData.name
                        }
                        StyledText {
                            width: parent.width
                            wrapMode: Text.Wrap
                            style: "bodySm"
                            color: Colors.on.surfaceVariant
                            text: modelData.files.join("\n")
                        }
                    }
                }
            }
        }
    }
}
