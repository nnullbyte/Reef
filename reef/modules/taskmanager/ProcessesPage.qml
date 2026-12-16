import QtQuick
import Quickshell
import qs.theme
import qs.services
import qs.components

// Task Manager → Processes: apps (processes that own a window, their title under the name)
// then background processes, each sorted by the chosen column (Name, CPU, Memory, PID,
// User). CPU and memory cells warm toward primary-container as they get busy. A row
// selects on click; End task (the header's tool, Delete) asks it to quit, End now
// (Shift+Delete, or its context menu) kills it. Reef itself is never ended.
FocusScope {
    id: root

    property string filter: ""
    readonly property string subtitle: I18n.trn("%1 process", "%1 processes", TaskManager.processCount) + " · " + I18n.trn("%1 thread", "%1 threads", TaskManager.threadCount) + " · " + I18n.tr("CPU %1", Math.round(SystemStats.cpu * 100) + "%") + " · " + I18n.tr("Memory %1", SystemStats.memPercentText)
    property int selectedPid: -1
    readonly property var selected: TaskManager.processes.find(p => p.pid === selectedPid) ?? null

    // Narrow windows drop User, then PID, so the name keeps room.
    readonly property var columns: [
        { key: "name", label: I18n.tr("Name"), width: -1, sortable: true },
        { key: "cpu", label: I18n.tr("CPU"), width: Tokens.taskmanColNum, align: "right", sortable: true },
        { key: "mem", label: I18n.tr("Memory"), width: Tokens.taskmanColWide, align: "right", sortable: true },
        { key: "pid", label: I18n.tr("PID"), width: Tokens.taskmanColNum, align: "right", sortable: true, minWidth: Tokens.taskmanColWide * 5 },
        { key: "user", label: I18n.tr("User"), width: Tokens.taskmanColWide, sortable: true, minWidth: Tokens.taskmanColWide * 6 }
    ].filter(c => !c.minWidth || width >= c.minWidth)

    readonly property var matching: {
        const q = filter.trim().toLowerCase();
        return q === "" ? TaskManager.processes : TaskManager.processes.filter(p => p.name.toLowerCase().includes(q) || p.window.toLowerCase().includes(q) || String(p.pid) === q || p.command.toLowerCase().includes(q));
    }
    readonly property var apps: TaskManager.sorted(matching.filter(p => p.app))
    readonly property var background: TaskManager.sorted(matching.filter(p => !p.app))
    // Headings and rows in one list: { heading } or a process.
    readonly property var model: (apps.length ? [{ heading: I18n.tr("Apps (%1)", apps.length) }].concat(apps) : [])
        .concat(background.length ? [{ heading: I18n.tr("Background processes (%1)", background.length) }].concat(background) : [])

    function endSelected(force) {
        if (selected && !selected.self)
            TaskManager.end(selected.pid, force);
    }

    readonly property Component tool: Row {
        spacing: Tokens.space2
        ToneButton {
            icon: "close"
            text: I18n.tr("End task")
            tone: "error"
            enabled: root.selected !== null && !root.selected.self
            opacity: enabled ? 1 : Tokens.disabledOpacity
            onClicked: root.endSelected(false)
        }
    }

    focus: true
    Keys.onDeletePressed: event => root.endSelected(event.modifiers & Qt.ShiftModifier)
    Keys.onUpPressed: list.decrementCurrentIndex()
    Keys.onDownPressed: list.incrementCurrentIndex()

    TableHeader {
        id: head
        x: Tokens.appPagePadding - Tokens.space4
        width: parent.width - x * 2
        columns: root.columns
        sortKey: TaskManager.sortKey
        descending: TaskManager.sortDescending
        onSort: key => TaskManager.sortBy(key)
    }

    ListView {
        id: list
        anchors.top: head.bottom
        anchors.bottom: parent.bottom
        x: head.x
        width: head.width
        clip: true
        model: root.model
        boundsBehavior: Flickable.StopAtBounds
        bottomMargin: Tokens.appPagePadding
        keyNavigationEnabled: true
        onCurrentIndexChanged: {
            const r = root.model[currentIndex];
            if (r && !r.heading)
                root.selectedPid = r.pid;
        }
        Accessible.role: Accessible.Table
        Accessible.name: I18n.tr("Processes")

        delegate: Loader {
            id: cell
            required property var modelData
            required property int index
            width: list.width
            sourceComponent: modelData.heading ? headingRow : processRow
            Component {
                id: headingRow
                StyledText {
                    topPadding: Tokens.space4
                    bottomPadding: Tokens.space1
                    leftPadding: Tokens.space4
                    style: "settingsSection"
                    color: Colors.on.surface
                    text: cell.modelData.heading
                    Accessible.role: Accessible.Heading
                }
            }
            Component {
                id: processRow
                ProcessRow {
                    width: list.width
                    process: cell.modelData
                    columns: root.columns
                    widthOf: head.widthOf
                    selected: cell.modelData.pid === root.selectedPid
                    onPicked: {
                        root.selectedPid = cell.modelData.pid;
                        root.forceActiveFocus();
                    }
                    onMenu: at => {
                        root.selectedPid = cell.modelData.pid;
                        menu.show(root.menuFor(cell.modelData), { at: mapToItem(menu, at.x, at.y) });
                    }
                }
            }
        }
    }

    function menuFor(p) {
        return [[
            { icon: "close", text: I18n.tr("End task"), enabled: !p.self, run: () => TaskManager.end(p.pid, false) },
            { icon: "dangerous", text: I18n.tr("End now"), danger: true, enabled: !p.self, run: () => TaskManager.end(p.pid, true) }
        ], [
            { icon: "content_copy", text: I18n.tr("Copy command"), run: () => Quickshell.execDetached(["wl-copy", "--", p.command]) },
            { icon: "tag", text: I18n.tr("Copy PID"), run: () => Quickshell.execDetached(["wl-copy", "--", String(p.pid)]) }
        ]];
    }

    EmptyState {
        anchors.centerIn: parent
        visible: root.model.length === 0 && TaskManager.processCount > 0
        icon: "search_off"
        text: I18n.tr("No processes match")
        tint: "primary"
    }

    ContextMenuPopup {
        id: menu
        parent: root.QsWindow.window?.contentItem ?? root
        anchors.fill: parent
        z: 100
    }
}
