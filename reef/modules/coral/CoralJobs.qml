import QtQuick
import Quickshell
import qs.theme
import qs.services
import qs.components

// The Coral app's Scheduled page: work Coral does by itself at a time, in a folder (coral/coral/
// schedule.py: systemd user timers, so nothing of Coral's needs to be open). Each with when it runs next,
// a switch, Run now and Delete; a press shows what the last one said. Under them, a new one: what to
// do, when, where, and whether it may change things. Then what past runs did (coral/coral/runlog.py),
// scheduled or not.
Flickable {
    id: root

    contentHeight: col.implicitHeight + Tokens.space8
    clip: true
    boundsBehavior: Flickable.StopAtBounds
    Component.onCompleted: {
        CoralWork.refreshJobs();
        CoralWork.refreshRuns();
    }
    Timer {
        interval: Tokens.coralPoll * 5
        repeat: true
        running: true
        onTriggered: CoralWork.refreshJobs()
    }

    property string opened: ""
    property string folder: Coral.folder
    property string mode: "auto"
    property string error: ""
    readonly property string folderName: folder === "" ? I18n.tr("Choose a folder") : folder.replace(/\/+$/, "").split("/").pop()
    function add() {
        CoralWork.job("add", { prompt: what.text, when: when.text.trim(), cwd: folder, mode: mode }, (ok, r) => {
            error = ok ? "" : r;
            if (ok)
                what.text = when.text = "";
        });
    }
    function at(seconds) {
        return I18n.date(new Date(seconds * 1000), "ddd d MMM, HH:mm");
    }

    Column {
        id: col
        width: Math.min(root.width - Tokens.space4 * 2, Tokens.coralAppColumn)
        x: (root.width - width) / 2
        y: Tokens.space2
        spacing: Tokens.space3

        Column {
            width: parent.width
            spacing: Tokens.spaceHalf
            Repeater {
                model: CoralWork.jobs.length
                Column {
                    id: job
                    required property int index
                    readonly property var j: CoralWork.jobs[index] ?? ({ id: "", name: "", when: "", cwd: "", on: false, last: null })
                    readonly property bool open: root.opened === j.id
                    property bool confirming: false
                    width: parent.width
                    spacing: Tokens.spaceHalf
                    Timer {
                        running: job.confirming
                        interval: 3000
                        onTriggered: job.confirming = false
                    }
                    CoralEntry {
                        icon: job.j.last && !job.j.last.ok ? "error" : "schedule"
                        name: job.j.name
                        tag: job.j.mode === "plan" ? I18n.tr("only looks") : ""
                        detail: job.j.when + " · " + job.j.cwd + (job.j.next > 0 ? " · " + I18n.tr("next %1", root.at(job.j.next)) : "")
                            + (job.j.last ? " · " + (job.j.last.ok ? I18n.tr("last done %1", root.at(job.j.last.time)) : I18n.tr("last didn't finish, %1", root.at(job.j.last.time))) : "")
                        dimmed: !job.j.on
                        first: job.index === 0
                        last: job.index === CoralWork.jobs.length - 1 && !job.open
                        pressable: job.j.last !== null
                        onClicked: root.opened = job.open ? "" : job.j.id
                        CoralToolButton {
                            anchors.verticalCenter: parent?.verticalCenter
                            iconSize: Tokens.iconXs
                            icon: "play_arrow"
                            label: I18n.tr("Run it now")
                            onClicked: CoralWork.job("run", { id: job.j.id }, ok => {
                                if (ok)
                                    Toasts.show({ text: I18n.tr("Started: you'll hear when it's done"), icon: "schedule" });
                            })
                        }
                        CoralToolButton {
                            anchors.verticalCenter: parent?.verticalCenter
                            iconSize: Tokens.iconXs
                            icon: job.confirming ? "delete_forever" : "delete"
                            color: job.confirming ? Colors.error : Colors.on.surfaceVariant
                            label: job.confirming ? I18n.tr("Delete for good") : I18n.tr("Delete it")
                            onClicked: job.confirming ? CoralWork.job("remove", { id: job.j.id }) : (job.confirming = true)
                        }
                        CoralSwitch {
                            anchors.verticalCenter: parent?.verticalCenter
                            checked: job.j.on
                            label: I18n.tr("On: %1", job.j.name)
                            onToggled: CoralWork.job(job.j.on ? "off" : "on", { id: job.j.id })
                        }
                    }
                    Rectangle {
                        visible: job.open
                        width: parent.width
                        height: said.implicitHeight + Tokens.space3 * 2
                        radius: Tokens.radiusXs
                        color: Colors.surfaceContainerLow
                        TextEdit {
                            id: said
                            x: Tokens.space3
                            y: Tokens.space3
                            width: parent.width - Tokens.space3 * 2
                            readOnly: true
                            selectByMouse: true
                            wrapMode: TextEdit.Wrap
                            textFormat: TextEdit.MarkdownText
                            font: Type.font("rowLabel")
                            color: Colors.on.surface
                            selectionColor: Colors.primaryContainer
                            selectedTextColor: Colors.on.primaryContainer
                            text: job.open ? job.j.last?.text || (job.j.last?.errors ?? []).join("\n") : ""
                        }
                    }
                }
            }
        }

        // ── a new one ───────────────────────────────────────────
        Rectangle {
            width: parent.width
            height: form.implicitHeight + Tokens.space3 * 2
            radius: Tokens.radiusLg
            color: Colors.surfaceContainerLow
            Column {
                id: form
                x: Tokens.space3
                y: Tokens.space3
                width: parent.width - Tokens.space3 * 2
                spacing: Tokens.space2
                CoralField {
                    id: what
                    button: false
                    placeholder: I18n.tr("What Coral should do, like: update the dependencies and run the tests")
                    label: I18n.tr("What Coral should do")
                    onAccepted: root.add()
                }
                CoralField {
                    id: when
                    button: false
                    placeholder: I18n.tr("When: daily 03:00, weekdays 9:00, mon,thu 18:30, every 30min")
                    label: I18n.tr("When")
                    onAccepted: root.add()
                }
                StyledText {
                    visible: root.error !== ""
                    width: parent.width
                    wrapMode: Text.Wrap
                    style: "bodySm"
                    color: Colors.error
                    text: root.error
                }
                Item {
                    width: parent.width
                    height: Tokens.coralControl
                    Row {
                        CoralQuiet {
                            icon: "folder"
                            text: root.folderName
                            label: I18n.tr("Folder: %1", root.folderName)
                            style: "labelMd"
                            onClicked: FilePicker.open({ title: I18n.tr("Coral works in"), directory: true, folder: root.folder || Quickshell.env("HOME") }, paths => {
                                if (paths.length > 0)
                                    root.folder = String(paths[0]).replace(/^file:\/\//, "");
                            })
                        }
                        CoralQuiet {
                            icon: root.mode === "auto" ? "bolt" : "visibility"
                            text: root.mode === "auto" ? I18n.tr("May change the folder") : I18n.tr("Only looks")
                            style: "labelMd"
                            onClicked: root.mode = root.mode === "auto" ? "plan" : "auto"
                        }
                    }
                    CoralPill {
                        anchors.right: parent.right
                        size: Tokens.coralControl
                        tone: "tonal"
                        text: I18n.tr("Schedule it")
                        enabledState: what.text.trim() !== "" && when.text.trim() !== "" && root.folder !== ""
                        onClicked: root.add()
                    }
                }
            }
        }

        // ── past runs ───────────────────────────────────────────
        StyledText {
            visible: CoralWork.pastRuns.length > 0
            topPadding: Tokens.space3
            style: "labelMd"
            color: Colors.on.surfaceVariant
            text: I18n.tr("What Coral did lately")
            Accessible.role: Accessible.Heading
        }
        Column {
            width: parent.width
            spacing: Tokens.spaceHalf
            Repeater {
                model: CoralWork.pastRuns.slice(0, 20)
                CoralEntry {
                    required property var modelData
                    required property int index
                    icon: ({ done: "check", limit: "timer_off", loop: "sync_problem", error: "error", stopped: "stop_circle" })[modelData.end] ?? "more_horiz"
                    name: modelData.asked.replace(/\s+/g, " ") || modelData.id
                    detail: [root.at(modelData.time), modelData.model + (modelData.quant ? " " + modelData.quant : ""), I18n.trn("%1 step", "%1 steps", modelData.requests),
                        modelData.failed > 0 ? I18n.trn("%1 tool failed", "%1 tools failed", modelData.failed) : "",
                        modelData.repairs + modelData.retries > 0 ? I18n.trn("%1 call put right", "%1 calls put right", modelData.repairs + modelData.retries) : "",
                        modelData.cached > 0 ? I18n.tr("%1% from the cache", Math.round(modelData.cache * 100)) : "", modelData.tps > 0 ? I18n.tr("%1 tok/s", modelData.tps) : ""].filter(t => t !== "").join(" · ")
                    first: index === 0
                    last: index === Math.min(20, CoralWork.pastRuns.length) - 1
                    pressable: true
                    onClicked: Qt.openUrlExternally("file://" + modelData.path)
                }
            }
        }
    }
}
