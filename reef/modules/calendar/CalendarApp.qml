import QtQuick
import Quickshell
import qs.theme
import qs.services
import qs.components

// The Calendar app (SURFACES.md → Calendar; apps/Calendar) on the window Reef's apps share.
// The sidebar: Search events, New event, the views (Month, Week, Agenda; primary tint),
// then Calendars: Personal and each linked calendar, its icon circle in the calendar's
// color, a lock on read-only ones and a switch that shows or hides it (clicking the row
// opens its menu: color, and Remove for a linked one), and Add a calendar file. The
// content: the month and year (or the week's dates) with previous, Today and next, over
// the view; while searching, the matching events by day. Events open in EventDialog.
//
// Keys: Page Up / Page Down move by a month or a week, T goes to today, Ctrl+N makes an
// event, Ctrl+1…3 switch views, Ctrl+F searches; Escape closes a menu, the dialog, the
// search, then the window. Loaded only while open (shell.qml).
AppWindow {
    id: root

    title: I18n.tr("Calendar")
    closeLabel: I18n.tr("Close Calendar")
    searchPlaceholder: I18n.tr("Search events")
    actionText: I18n.tr("New event")
    actionIcon: "add"

    onClosed: Calendar.close()
    onCloseRequested: Calendar.close()
    onActionTriggered: newAt(Calendar.focusDate, null)
    onPageRequested: index => {
        if (index < Calendar.views.length)
            Calendar.view = Calendar.views[index];
    }
    onEscapePressed: {
        if (dialog.open)
            dialog.back();
        else if (calendarMenu.calendarId !== "")
            calendarMenu.calendarId = "";
        else if (searchText !== "")
            searchText = "";
        else
            Calendar.close();
    }

    readonly property bool searching: searchText.trim() !== ""

    Shortcut {
        sequence: "Ctrl+N"
        onActivated: root.newAt(Calendar.focusDate, null)
    }
    Shortcut {
        sequence: "PgUp"
        enabled: !dialog.open
        onActivated: root.shift(-1)
    }
    Shortcut {
        sequence: "PgDown"
        enabled: !dialog.open
        onActivated: root.shift(1)
    }
    Shortcut {
        sequence: "T"
        enabled: !dialog.open && !root.searchField.activeFocus
        onActivated: Calendar.focusDate = new Date()
    }

    // Previous or next month (Month) or week (Week, Agenda).
    function shift(n) {
        const f = Calendar.focusDate;
        if (Calendar.view === "month") {
            const last = new Date(f.getFullYear(), f.getMonth() + n + 1, 0).getDate();
            Calendar.focusDate = new Date(f.getFullYear(), f.getMonth() + n, Math.min(f.getDate(), last));
        } else
            Calendar.focusDate = new Date(f.getFullYear(), f.getMonth(), f.getDate() + 7 * n);
    }

    // A new event on a day: at the next hour today, else at 09:00.
    function newAt(day, from) {
        const now = new Date();
        const s = new Date(day.getFullYear(), day.getMonth(), day.getDate(),
            day.toDateString() === now.toDateString() ? Math.min(23, now.getHours() + 1) : 9);
        dialog.create(s, new Date(s.getTime() + Calendar.options.length * 60000), false, from);
    }

    readonly property string heading: {
        if (searching)
            return I18n.tr("Search");
        const f = Calendar.focusDate;
        if (Calendar.view === "month")
            return Qt.formatDate(f, "MMMM yyyy");
        if (Calendar.view === "agenda")
            return I18n.tr("Agenda");
        const s = new Date(f.getFullYear(), f.getMonth(), f.getDate() - (f.getDay() - Calendar.firstDay + 7) % 7);
        const e = new Date(s.getFullYear(), s.getMonth(), s.getDate() + 6);
        const year = e.getFullYear() !== new Date().getFullYear() ? " " + e.getFullYear() : "";
        return s.getMonth() === e.getMonth() ? `${s.getDate()} – ${Qt.formatDate(e, "d MMM")}${year}`
            : `${Qt.formatDate(s, "d MMM")} – ${Qt.formatDate(e, "d MMM")}${year}`;
    }
    readonly property string unit: Calendar.view === "month" ? "month" : "week"

    // ── sidebar ──
    readonly property var viewRows: [
        { id: "month", icon: "calendar_month", text: I18n.tr("Month") },
        { id: "week", icon: "view_week", text: I18n.tr("Week") },
        { id: "agenda", icon: "view_agenda", text: I18n.tr("Agenda") }
    ]
    navItems: [
        Column {
            width: parent.width
            spacing: Tokens.spaceHalf
            Accessible.role: Accessible.Grouping
            Accessible.name: I18n.tr("Views")
            Repeater {
                model: root.viewRows
                AppNavRow {
                    required property var modelData
                    required property int index
                    width: parent.width
                    icon: modelData.icon
                    text: modelData.text
                    tint: "primary"
                    first: index === 0
                    last: index === root.viewRows.length - 1
                    current: !root.searching && Calendar.view === modelData.id
                    onClicked: {
                        root.searchText = "";
                        Calendar.view = modelData.id;
                    }
                }
            }
        },
        StyledText {
            visible: !root.folded
            topPadding: Tokens.space3
            bottomPadding: Tokens.space1
            leftPadding: Tokens.space3
            style: "settingsSection"
            color: Colors.on.surfaceVariant
            text: I18n.tr("Calendars")
            Accessible.role: Accessible.Heading
        },
        Column {
            width: parent.width
            spacing: Tokens.spaceHalf
            Accessible.role: Accessible.Grouping
            Accessible.name: I18n.tr("Calendars")
            Repeater {
                model: Calendar.calendars
                AppNavRow {
                    id: calRow
                    required property var modelData
                    required property int index
                    readonly property var tone: Calendar.palette[modelData.color] ?? Calendar.palette[0]
                    readonly property bool hidden: { Calendar.options.hidden; return Calendar.isHidden(modelData.id); }
                    width: parent.width
                    icon: modelData.icon
                    text: modelData.name
                    tintFill: tone.fill
                    tintInk: tone.ink
                    first: index === 0
                    current: calendarMenu.calendarId === modelData.id
                    onClicked: calendarMenu.show(modelData.id, calRow)
                    Accessible.description: (modelData.readOnly ? I18n.tr("Read-only") : "") + (hidden ? ", hidden" : "") + (modelData.error ? ", " + modelData.error : "")
                    Icon {
                        visible: calRow.modelData.error !== undefined && calRow.modelData.error !== ""
                        anchors.verticalCenter: parent.verticalCenter
                        name: "error"
                        size: Tokens.iconSm
                        color: Colors.error
                    }
                    Icon {
                        visible: calRow.modelData.readOnly
                        anchors.verticalCenter: parent.verticalCenter
                        name: "lock"
                        size: Tokens.iconSm
                    }
                    Switch {
                        anchors.verticalCenter: parent.verticalCenter
                        label: I18n.tr("Show %1", calRow.modelData.name)
                        checked: !calRow.hidden
                        scale: 0.85
                        onToggled: Calendar.setHidden(calRow.modelData.id, !calRow.hidden)
                    }
                }
            }
            AppNavRow {
                width: parent.width
                icon: "add"
                text: I18n.tr("Add a calendar file")
                tintFill: Colors.surfaceContainerHighest
                tintInk: Colors.on.surfaceVariant
                last: true
                onClicked: FilePicker.open({ title: I18n.tr("Choose a calendar file (.ics) or a folder of them"), folder: Calendar.home }, paths => {
                    for (const p of paths)
                        Calendar.addSource(p);
                })
            }
        }
    ]

    // ── header ──
    Item {
        id: header
        width: parent.width
        height: Tokens.space3 + Tokens.settingsClose / 2 + titleText.height / 2 + Tokens.space4

        readonly property real line: Tokens.space3 + Tokens.settingsClose / 2

        StyledText {
            id: titleText
            x: Tokens.appPagePadding
            y: header.line - height / 2
            width: tools.x - x - Tokens.space3
            elide: Text.ElideRight
            style: "settingsTitle"
            color: Colors.on.surface
            text: root.heading
            Accessible.role: Accessible.Heading
        }

        Row {
            id: tools
            visible: !root.searching
            anchors.right: parent.right
            anchors.rightMargin: Tokens.settingsClose + Tokens.space3 * 2
            y: header.line - height / 2
            spacing: Tokens.space2
            ToneButton {
                icon: "chevron_left"
                label: root.unit === "month" ? I18n.tr("Previous month") : I18n.tr("Previous week")
                onClicked: root.shift(-1)
            }
            ToneButton {
                text: I18n.tr("Today")
                textStyle: "labelLg"
                onClicked: Calendar.focusDate = new Date()
            }
            ToneButton {
                icon: "chevron_right"
                label: root.unit === "month" ? I18n.tr("Next month") : I18n.tr("Next week")
                onClicked: root.shift(1)
            }
        }
    }

    // ── the view ──
    Loader {
        id: viewLoader
        anchors.top: header.bottom
        anchors.bottom: parent.bottom
        width: parent.width
        sourceComponent: root.searching ? searchView : ({ month: monthView, week: weekView, agenda: agendaView })[Calendar.view] ?? monthView
    }
    Component {
        id: monthView
        MonthView {
            onOpenEvent: (o, from) => dialog.edit(o, from)
            onNewEvent: (day, from) => root.newAt(day, from)
        }
    }
    Component {
        id: weekView
        WeekView {
            onOpenEvent: (o, from) => dialog.edit(o, from)
            onNewEvent: (s, e, from) => dialog.create(s, e, false, from)
        }
    }
    Component {
        id: agendaView
        AgendaView {
            onOpenEvent: (o, from) => dialog.edit(o, from)
        }
    }
    Component {
        id: searchView
        AgendaView {
            results: Calendar.search(root.searchText)
            onOpenEvent: (o, from) => dialog.edit(o, from)
        }
    }

    // ── a calendar's menu: its color, and Remove for a linked one ──
    MouseArea {
        anchors.fill: parent
        visible: calendarMenu.calendarId !== ""
        z: 25
        onClicked: calendarMenu.calendarId = ""
    }
    Rectangle {
        id: calendarMenu
        property string calendarId: ""
        readonly property var cal: calendarId !== "" ? Calendar.calendar(calendarId) : null
        function show(id, row) {
            if (calendarId === id) {
                calendarId = "";
                return;
            }
            calendarId = id;
            const p = row.mapToItem(root.contentItem, 0, 0);
            y = Math.max(Tokens.space2, Math.min(root.contentItem.height - height - Tokens.space2, p.y));
            Qt.callLater(() => swatches.itemAt(cal?.color ?? 0)?.forceActiveFocus());
        }
        visible: calendarId !== ""
        z: 26
        x: Tokens.space2
        width: menuColumn.implicitWidth + Tokens.space3 * 2
        height: menuColumn.implicitHeight + Tokens.space3 * 2
        radius: Tokens.radiusLg
        color: Colors.surfaceContainerHighest
        Accessible.role: Accessible.PopupMenu
        Accessible.name: I18n.tr("%1 calendar", cal?.name ?? "")

        Column {
            id: menuColumn
            x: Tokens.space3
            y: Tokens.space3
            spacing: Tokens.space2
            StyledText {
                style: "titleMd"
                text: calendarMenu.cal?.name ?? ""
            }
            StyledText {
                visible: (calendarMenu.cal?.source ?? "") !== ""
                width: Math.max(implicitWidth, 0)
                style: "bodySm"
                color: Colors.on.surfaceVariant
                text: (calendarMenu.cal?.source ?? "").replace(Calendar.home, "~")
            }
            Row {
                spacing: Tokens.space2
                Repeater {
                    id: swatches
                    model: Calendar.palette
                    Rectangle {
                        id: swatch
                        required property var modelData
                        required property int index
                        readonly property bool chosen: calendarMenu.cal?.color === index
                        width: Tokens.settingsNavIcon
                        height: width
                        radius: Tokens.pill(width)
                        color: modelData.fill
                        border.width: activeFocus || chosen ? 2 : 0
                        border.color: activeFocus ? Colors.primary : modelData.ink
                        activeFocusOnTab: true
                        Accessible.role: Accessible.RadioButton
                        Accessible.name: I18n.tr("Color %1", index + 1)
                        Accessible.checked: chosen
                        Keys.onReturnPressed: Calendar.setColor(calendarMenu.calendarId, index)
                        Keys.onSpacePressed: Calendar.setColor(calendarMenu.calendarId, index)
                        Keys.onLeftPressed: swatches.itemAt(Math.max(0, index - 1)).forceActiveFocus()
                        Keys.onRightPressed: swatches.itemAt(Math.min(5, index + 1)).forceActiveFocus()
                        Keys.onEscapePressed: calendarMenu.calendarId = ""
                        Icon {
                            anchors.centerIn: parent
                            visible: swatch.chosen
                            name: "check"
                            size: Tokens.iconSm
                            color: swatch.modelData.ink
                        }
                        MouseArea {
                            anchors.fill: parent
                            cursorShape: Qt.PointingHandCursor
                            onClicked: Calendar.setColor(calendarMenu.calendarId, swatch.index)
                        }
                    }
                }
            }
            ToneButton {
                visible: calendarMenu.cal?.readOnly ?? false
                tone: "error"
                icon: "link_off"
                text: I18n.tr("Remove from Reef")
                onClicked: {
                    Calendar.removeSource(calendarMenu.calendarId);
                    calendarMenu.calendarId = "";
                }
            }
        }
    }

    EventDialog {
        id: dialog
        onClosed: viewLoader.item?.clearSketch?.()
    }
}
