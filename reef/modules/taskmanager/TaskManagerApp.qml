import QtQuick
import Quickshell
import qs.theme
import qs.services
import qs.components

// The Task Manager app (SURFACES.md → Task Manager): Processes, Performance, Startup apps
// and Services on the window Reef's apps share (AppWindow), the way Windows' Task Manager
// splits them. The sidebar's search filters the page's list; the header shows the page's
// title, a line under it (counts, uptime) and its tools. Loaded only while open
// (shell.qml); TaskManager reads only while it is.
AppWindow {
    id: root

    title: I18n.tr("Task Manager")
    closeLabel: I18n.tr("Close Task Manager")
    searchPlaceholder: TaskManager.page === "performance" ? "" : I18n.tr("Search")

    onClosed: TaskManager.close()
    onCloseRequested: TaskManager.close()
    onPageRequested: index => {
        if (index < TaskManager.pages.length)
            TaskManager.page = TaskManager.pages[index];
    }
    onEscapePressed: {
        if (searchText !== "")
            searchText = "";
        else
            TaskManager.close();
    }

    readonly property var rows: [
        { id: "processes", icon: "view_list", text: I18n.tr("Processes"), count: TaskManager.processCount > 0 ? String(TaskManager.processCount) : "" },
        { id: "performance", icon: "monitoring", text: I18n.tr("Performance"), count: TaskManager.history.cpu.length > 0 ? Math.round(SystemStats.cpu * 100) + "%" : "" },
        { id: "startup", icon: "rocket_launch", text: I18n.tr("Startup apps"), count: I18n.tr("%1 on", TaskManager.startup.filter(s => s.enabled).length) },
        { id: "services", icon: "settings_applications", text: I18n.tr("Services"), count: I18n.tr("%1 running", TaskManager.services.filter(s => s.active === "active").length) }
    ]

    navItems: [
        Column {
            width: parent.width
            spacing: Tokens.spaceHalf
            Accessible.role: Accessible.Grouping
            Accessible.name: I18n.tr("Task Manager pages")
            Repeater {
                model: root.rows
                AppNavRow {
                    id: navRow
                    required property var modelData
                    required property int index
                    width: parent.width
                    icon: modelData.icon
                    text: modelData.text
                    first: index === 0
                    last: index === root.rows.length - 1
                    current: TaskManager.page === modelData.id
                    onClicked: TaskManager.page = modelData.id
                    StyledText {
                        visible: navRow.showLabel && text !== ""
                        style: "labelMd"
                        color: Colors.on.surfaceVariant
                        text: navRow.modelData.count
                    }
                }
            }
        }
    ]

    // ── header ──
    Item {
        id: header
        z: 1
        width: parent.width
        height: titleColumn.y + titleColumn.height + Tokens.space4
        readonly property real line: Tokens.space3 + Tokens.settingsClose / 2

        Column {
            id: titleColumn
            x: Tokens.appPagePadding
            y: header.line - title.height / 2
            width: tools.x - x - Tokens.space3
            StyledText {
                id: title
                width: parent.width
                elide: Text.ElideRight
                style: "settingsTitle"
                color: Colors.on.surface
                text: root.rows.find(r => r.id === TaskManager.page)?.text ?? ""
                Accessible.role: Accessible.Heading
            }
            StyledText {
                visible: text !== ""
                width: parent.width
                elide: Text.ElideRight
                style: "bodyLg"
                color: Colors.on.surfaceVariant
                text: pages.item?.subtitle ?? ""
            }
        }
        Row {
            id: tools
            anchors.right: parent.right
            anchors.rightMargin: Tokens.settingsClose + Tokens.space3 * 2
            y: header.line - height / 2
            spacing: Tokens.space2
            Loader {
                active: !!pages.item?.tool
                sourceComponent: pages.item?.tool ?? null
            }
        }
    }

    // ── the page ──
    Loader {
        id: pages
        anchors.top: header.bottom
        anchors.bottom: parent.bottom
        width: parent.width
        focus: true
        sourceComponent: ({ processes: processesPage, performance: performancePage, startup: startupPage, services: servicesPage })[TaskManager.page] ?? processesPage
    }
    Component {
        id: processesPage
        ProcessesPage { filter: root.searchText }
    }
    Component {
        id: performancePage
        PerformancePage {}
    }
    Component {
        id: startupPage
        StartupPage { filter: root.searchText }
    }
    Component {
        id: servicesPage
        ServicesPage { filter: root.searchText }
    }
}
