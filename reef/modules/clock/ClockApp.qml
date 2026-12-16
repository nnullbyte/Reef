import QtQuick
import Quickshell
import qs.theme
import qs.services
import qs.components

// The Clock app (SURFACES.md → Clock; apps/Clock): Alarms, Timers, Stopwatch and World
// clock on the window Reef's apps share (AppWindow). The sidebar is one group of four rows
// in the tertiary tint (timers are tertiary), Alarms and Timers counting what's on; the
// content is the page's header (its title in settings-title, an optional line under it and
// its tools) over the page. Loaded only while open (shell.qml); the alarms, timers and
// stopwatch keep running in their services when it closes.
AppWindow {
    id: root

    title: I18n.tr("Clock")
    closeLabel: I18n.tr("Close Clock")

    onClosed: Clock.close()
    onCloseRequested: Clock.close()
    onPageRequested: index => {
        if (index < Clock.pages.length)
            Clock.page = Clock.pages[index];
    }
    // Escape: a page's own (an open editor, the city search), then the window.
    onEscapePressed: {
        if (!(pages.item?.back?.() ?? false))
            Clock.close();
    }

    readonly property var rows: [
        { id: "alarms", icon: "alarm", text: I18n.tr("Alarms"), count: Clock.alarmsOn > 0 ? I18n.tr("%1 on", Clock.alarmsOn) : "" },
        { id: "timers", icon: "hourglass_top", text: I18n.tr("Timers"), count: Countdown.runningCount > 0 ? I18n.tr("%1 running", Countdown.runningCount) : "" },
        { id: "stopwatch", icon: "timer", text: I18n.tr("Stopwatch"), count: Stopwatch.running ? I18n.tr("Running") : "" },
        { id: "world", icon: "public", text: I18n.tr("World clock"), count: "" }
    ]

    navItems: [
        Column {
            width: parent.width
            spacing: Tokens.spaceHalf
            Accessible.role: Accessible.Grouping
            Accessible.name: I18n.tr("Clock pages")
            Repeater {
                model: root.rows
                AppNavRow {
                    id: navRow
                    required property var modelData
                    required property int index
                    width: parent.width
                    icon: modelData.icon
                    text: modelData.text
                    tint: "tertiary"
                    first: index === 0
                    last: index === root.rows.length - 1
                    current: Clock.page === modelData.id
                    onClicked: Clock.page = modelData.id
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
    // The title and the page's tools sit on the window close button's line.
    Item {
        id: header
        z: 1    // the city search's results open over the page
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
                text: root.rows.find(r => r.id === Clock.page)?.text ?? ""
                Accessible.role: Accessible.Heading
            }
            StyledText {
                id: subtitle
                visible: text !== ""
                width: parent.width
                elide: Text.ElideRight
                style: "bodyLg"
                color: Colors.on.surfaceVariant
                text: pages.item?.subtitle ?? ""
            }
        }

        // The page's tools, clear of the window's close button: its action, or a tool of
        // its own (World clock's Add city, which grows into the city search).
        Row {
            id: tools
            anchors.right: parent.right
            anchors.rightMargin: Tokens.settingsClose + Tokens.space3 * 2
            y: header.line - height / 2
            spacing: Tokens.space2
            ToneButton {
                visible: !pages.item?.tool && (pages.item?.actionText ?? "") !== ""
                icon: "add"
                text: pages.item?.actionText ?? ""
                tone: "accent"
                onClicked: pages.item.action()
            }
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
        sourceComponent: ({ alarms: alarmsPage, timers: timersPage, stopwatch: stopwatchPage, world: worldPage })[Clock.page] ?? alarmsPage
    }
    Component {
        id: alarmsPage
        AlarmsPage {}
    }
    Component {
        id: timersPage
        TimersPage {}
    }
    Component {
        id: stopwatchPage
        StopwatchPage {}
    }
    Component {
        id: worldPage
        WorldPage {}
    }
}
