import QtQuick
import Quickshell
import qs.theme
import qs.services
import qs.components

// Calendar → Month (apps/Calendar): a card with the weekday labels and six rows of days,
// starting on the first day of the week (Settings, or the locale's). Today's number sits
// on a primary circle; other months' days are on-surface-variant on no fill; the selected
// day has a primary ring. A day lists two events as calendar-event chips (three when the
// cells are tall enough): all-day ones filled in their calendar's color, timed ones a dot
// in it and the title. Then "+2 more", which opens that day's week.
//
// Click a day to select it; double-click (or Enter) makes an event on it; click an event
// to open it. Arrows move the selection (across months too).
Item {
    id: root

    signal openEvent(var occurrence, Item from)
    signal newEvent(date day, Item from)

    readonly property date selected: Calendar.focusDate
    readonly property date first: new Date(selected.getFullYear(), selected.getMonth(), 1)
    // The grid's first day: the week's first day on or before the 1st.
    readonly property date gridStart: new Date(first.getFullYear(), first.getMonth(), 1 - (first.getDay() - Calendar.firstDay + 7) % 7)
    readonly property date gridEnd: new Date(gridStart.getFullYear(), gridStart.getMonth(), gridStart.getDate() + 42)
    readonly property var occurrences: {
        Calendar.events;            // rebuilt when anything changes
        Calendar.options.hidden;
        return Calendar.between(gridStart, gridEnd);
    }

    function move(days) {
        const s = selected;
        Calendar.focusDate = new Date(s.getFullYear(), s.getMonth(), s.getDate() + days);
    }

    Rectangle {
        id: card
        anchors.fill: parent
        anchors.leftMargin: Tokens.appPagePadding
        anchors.rightMargin: Tokens.appPagePadding
        anchors.bottomMargin: Tokens.appPagePadding
        radius: Tokens.radiusXl
        color: Colors.surfaceContainerHigh

        Row {
            id: weekdays
            x: Tokens.space3
            y: Tokens.space3
            width: parent.width - Tokens.space3 * 2
            height: Tokens.calendarWeekdayHeight
            Repeater {
                model: 7
                StyledText {
                    required property int index
                    width: weekdays.width / 7
                    anchors.verticalCenter: parent.verticalCenter
                    leftPadding: Tokens.space2
                    style: "calendarWeekday"
                    color: Colors.on.surfaceVariant
                    // 2023-01-01 was a Sunday.
                    text: Qt.formatDate(new Date(2023, 0, 1 + (Calendar.firstDay + index) % 7), "ddd")
                }
            }
        }

        Grid {
            id: grid
            x: Tokens.space3
            anchors.top: weekdays.bottom
            anchors.bottom: parent.bottom
            anchors.bottomMargin: Tokens.space3
            width: parent.width - Tokens.space3 * 2
            columns: 7
            spacing: Tokens.space1
            readonly property real cellWidth: (width - spacing * 6) / 7
            readonly property real cellHeight: (height - spacing * 5) / 6
            // Chips that fit under the day's number: two, or three when tall enough.
            readonly property int fits: Math.max(0, Math.min(3, Math.floor((cellHeight - Tokens.calendarDay - Tokens.space1 * 2) / (Tokens.calendarEvent + Tokens.spaceHalf))))

            activeFocusOnTab: true
            Accessible.role: Accessible.Table
            Accessible.name: Qt.formatDate(root.first, "MMMM yyyy")
            Keys.onLeftPressed: root.move(-1)
            Keys.onRightPressed: root.move(1)
            Keys.onUpPressed: root.move(-7)
            Keys.onDownPressed: root.move(7)
            Keys.onReturnPressed: root.newEvent(root.selected, cells.itemAt(Math.round((root.selected - root.gridStart) / 86400000)) ?? grid)

            Repeater {
                id: cells
                model: 42
                Rectangle {
                    id: cell
                    required property int index
                    readonly property date day: new Date(root.gridStart.getFullYear(), root.gridStart.getMonth(), root.gridStart.getDate() + index)
                    readonly property bool inMonth: day.getMonth() === root.first.getMonth()
                    readonly property bool isToday: { Calendar.now; return day.toDateString() === new Date().toDateString(); }
                    readonly property bool isSelected: day.toDateString() === root.selected.toDateString()
                    readonly property var list: {
                        const d0 = day.getTime(), d1 = new Date(day.getFullYear(), day.getMonth(), day.getDate() + 1).getTime();
                        return root.occurrences.filter(o => o.start.getTime() < d1 && o.end.getTime() > d0);
                    }
                    readonly property int shown: list.length > grid.fits ? Math.max(0, grid.fits - 1) : list.length

                    width: grid.cellWidth
                    height: grid.cellHeight
                    radius: Tokens.radiusMd
                    color: inMonth ? Colors.surfaceContainer : "transparent"
                    border.width: isSelected ? 2 : 0
                    border.color: Colors.primary
                    clip: true

                    Accessible.role: Accessible.Cell
                    Accessible.name: Qt.formatDate(day, "dddd d MMMM") + (isToday ? ", today" : "")
                        + (list.length > 0 ? ", " + list.length + (list.length === 1 ? " event" : " events") : "")
                    Accessible.selected: isSelected

                    Rectangle {
                        id: hover
                        anchors.fill: parent
                        radius: parent.radius
                        color: Colors.on.surface
                        opacity: dayMouse.containsMouse ? Tokens.stateHoverOpacity : 0
                    }
                    MouseArea {
                        id: dayMouse
                        anchors.fill: parent
                        hoverEnabled: true
                        onClicked: {
                            Calendar.focusDate = cell.day;
                            grid.forceActiveFocus();
                        }
                        onDoubleClicked: root.newEvent(cell.day, cell)
                    }

                    Column {
                        x: Tokens.space1 + Tokens.spaceHalf
                        y: Tokens.space1 + Tokens.spaceHalf
                        width: parent.width - x * 2
                        spacing: Tokens.spaceHalf

                        Item {
                            width: Tokens.calendarDay
                            height: Tokens.calendarDay - Tokens.space1
                            Rectangle {
                                anchors.centerIn: parent
                                visible: cell.isToday
                                width: parent.height
                                height: parent.height
                                radius: Tokens.pill(width)
                                color: Colors.primary
                            }
                            StyledText {
                                anchors.centerIn: parent
                                style: "bodyLg"
                                weight: cell.isToday ? 700 : Type.spec("bodyLg").weight
                                color: cell.isToday ? Colors.on.primary : cell.inMonth ? Colors.on.surface : Colors.on.surfaceVariant
                                text: cell.day.getDate()
                            }
                        }
                        Repeater {
                            model: cell.list.slice(0, cell.shown)
                            Item {
                                id: chip
                                required property var modelData
                                readonly property var tone: Calendar.colorOf(modelData.calendar)
                                readonly property bool filled: modelData.allDay
                                width: parent.width
                                height: Tokens.calendarEvent
                                activeFocusOnTab: true
                                Accessible.role: Accessible.Button
                                Accessible.name: modelData.title + ", " + Calendar.spanText(modelData, cell.day)
                                Keys.onReturnPressed: root.openEvent(modelData, chip)
                                Keys.onSpacePressed: root.openEvent(modelData, chip)

                                Rectangle {
                                    anchors.fill: parent
                                    radius: Tokens.radiusSm
                                    color: chip.filled ? chip.tone.fill : Colors.on.surface
                                    opacity: chip.filled ? 1 : chipMouse.containsMouse ? Tokens.stateHoverOpacity : 0
                                    border.width: chip.activeFocus ? 2 : 0
                                    border.color: Colors.primary
                                }
                                Row {
                                    x: Tokens.space1 + Tokens.spaceHalf
                                    width: parent.width - x * 2
                                    anchors.verticalCenter: parent.verticalCenter
                                    spacing: Tokens.space1 + Tokens.spaceHalf
                                    Rectangle {
                                        visible: !chip.filled
                                        anchors.verticalCenter: parent.verticalCenter
                                        width: Tokens.eventDot * 2
                                        height: width
                                        radius: Tokens.pill(width)
                                        color: chip.tone.fill
                                    }
                                    StyledText {
                                        anchors.verticalCenter: parent.verticalCenter
                                        width: parent.width - (chip.filled ? 0 : Tokens.eventDot * 2 + parent.spacing)
                                        elide: Text.ElideRight
                                        style: "labelMd"
                                        weight: chip.filled ? 600 : Type.spec("labelMd").weight
                                        color: chip.filled ? chip.tone.ink : Colors.on.surface
                                        text: chip.modelData.title
                                    }
                                }
                                MouseArea {
                                    id: chipMouse
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    cursorShape: Qt.PointingHandCursor
                                    onClicked: root.openEvent(chip.modelData, chip)
                                }
                            }
                        }
                        StyledText {
                            visible: cell.list.length > cell.shown
                            leftPadding: Tokens.space1 + Tokens.spaceHalf
                            style: "labelSm"
                            color: Colors.on.surfaceVariant
                            text: I18n.tr("+%1 more", cell.list.length - cell.shown)
                            MouseArea {
                                anchors.fill: parent
                                cursorShape: Qt.PointingHandCursor
                                Accessible.role: Accessible.Button
                                Accessible.name: "Show all of " + Qt.formatDate(cell.day, "dddd d MMMM")
                                onClicked: {
                                    Calendar.focusDate = cell.day;
                                    Calendar.view = "week";
                                }
                            }
                        }
                    }
                }
            }
        }
    }
}
