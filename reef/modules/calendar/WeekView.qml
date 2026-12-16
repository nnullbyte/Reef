import QtQuick
import Quickshell
import qs.theme
import qs.services
import qs.components

// Calendar → Week (apps/Calendar): seven columns of hours (calendar-hour tall; the hours
// Settings shows, opening scrolled to 07:00), all-day and multi-day events as bars on top,
// timed events as blocks in their calendar's color (radius-md; overlapping ones side by
// side), and a primary line at now.
//
// Drag on empty hours to sketch an event (15-minute steps; the dialog grows from the
// sketch); double-click an hour for one of the default length. Drag a Personal event to
// move it (to another day too) and its bottom edge to resize it; a repeating event's
// occurrence moves on its own. Linked calendars' events don't move. Click an event to open it.
Item {
    id: root

    signal openEvent(var occurrence, Item from)
    signal newEvent(date start, date end, Item from)

    readonly property date weekStart: {
        const f = Calendar.focusDate;
        return new Date(f.getFullYear(), f.getMonth(), f.getDate() - (f.getDay() - Calendar.firstDay + 7) % 7);
    }
    readonly property date weekEnd: new Date(weekStart.getFullYear(), weekStart.getMonth(), weekStart.getDate() + 7)
    readonly property int fromHour: Math.max(0, Math.min(23, Calendar.options.weekFrom))
    readonly property int toHour: Math.max(fromHour + 1, Math.min(24, Calendar.options.weekTo))
    readonly property real hour: Tokens.calendarHour
    readonly property var occurrences: {
        Calendar.events;
        Calendar.options.hidden;
        return Calendar.between(weekStart, weekEnd);
    }
    // All-day and multi-day events go on top.
    readonly property var topEvents: occurrences.filter(o => o.allDay || o.end - o.start >= 86400000)
    readonly property var timed: occurrences.filter(o => !(o.allDay || o.end - o.start >= 86400000))

    function dayOf(i) {
        return new Date(weekStart.getFullYear(), weekStart.getMonth(), weekStart.getDate() + i);
    }
    function colOf(t) {
        return Math.floor((new Date(t).setHours(0, 0, 0, 0) - weekStart.getTime()) / 86400000 + 0.01);
    }
    // ms → y in the hours' column of its day
    function yOf(date) {
        return ((date.getHours() - fromHour) * 60 + date.getMinutes()) / 60 * hour;
    }
    function snap(min) {
        return Math.round(min / 15) * 15;
    }

    // The top bars, in lanes.
    readonly property var lanes: {
        const out = [];
        const ends = [];
        for (const o of topEvents) {
            const a = Math.max(0, colOf(o.start)), b = Math.min(6, colOf(new Date(o.end.getTime() - 1)));
            let lane = ends.findIndex(e => e < a);
            if (lane < 0) {
                lane = ends.length;
                ends.push(b);
            } else
                ends[lane] = b;
            out.push({ o: o, a: a, b: b, lane: lane });
        }
        return { bars: out, count: ends.length };
    }

    // A day's blocks with their column among overlapping ones: { o, top, bottom, col, cols }.
    function blocksOf(i) {
        const d0 = dayOf(i).getTime(), d1 = d0 + 86400000;
        const list = timed.filter(o => o.start.getTime() < d1 && o.end.getTime() > d0).map(o => {
            const s = new Date(Math.max(o.start.getTime(), d0)), e = new Date(Math.min(o.end.getTime(), d1));
            const top = Math.max(0, yOf(s));
            const bottom = e.getTime() === d1 ? (24 - fromHour) * hour : yOf(e);
            return { o: o, top: top, bottom: Math.min((toHour - fromHour) * hour, Math.max(bottom, top + hour / 4)), col: 0, cols: 1 };
        }).filter(b => b.bottom > 0 && b.top < (toHour - fromHour) * hour);
        // Clusters of overlapping blocks share the width.
        let cluster = [], clusterEnd = -1;
        const close = () => {
            const n = Math.max(...cluster.map(b => b.col)) + 1;
            for (const b of cluster)
                b.cols = n;
            cluster = [];
        };
        for (const b of list) {
            if (cluster.length > 0 && b.top >= clusterEnd)
                close();
            const used = cluster.filter(c => c.bottom > b.top).map(c => c.col);
            let c = 0;
            while (used.includes(c))
                c++;
            b.col = c;
            cluster.push(b);
            clusterEnd = Math.max(clusterEnd, b.bottom);
        }
        if (cluster.length > 0)
            close();
        return list;
    }

    // The block being sketched: { col, from, to } in minutes from midnight, or null.
    property var sketch: null
    readonly property Item sketchItem: sketchBlock
    function clearSketch() {
        sketch = null;
    }

    function scrollToMorning() {
        hours.contentY = Math.max(0, Math.min(hours.contentHeight - hours.height, (Math.max(fromHour, 7) - fromHour) * hour));
    }
    Component.onCompleted: Qt.callLater(scrollToMorning)

    Rectangle {
        id: card
        anchors.fill: parent
        anchors.leftMargin: Tokens.appPagePadding
        anchors.rightMargin: Tokens.appPagePadding
        anchors.bottomMargin: Tokens.appPagePadding
        radius: Tokens.radiusXl
        color: Colors.surfaceContainerHigh
        clip: true

        readonly property real colWidth: (width - Tokens.space3 * 2 - Tokens.calendarGutter) / 7

        // ── the days ──
        Row {
            id: dayLabels
            x: Tokens.space3 + Tokens.calendarGutter
            y: Tokens.space3
            height: Tokens.calendarWeekdayHeight
            Repeater {
                model: 7
                Item {
                    required property int index
                    readonly property date day: root.dayOf(index)
                    readonly property bool isToday: { Calendar.now; return day.toDateString() === new Date().toDateString(); }
                    width: card.colWidth
                    height: parent.height
                    Rectangle {
                        visible: parent.isToday
                        x: Tokens.space1
                        anchors.verticalCenter: parent.verticalCenter
                        width: label.implicitWidth + Tokens.space2 * 2
                        height: label.implicitHeight + Tokens.spaceHalf * 2
                        radius: Tokens.pill(height)
                        color: Colors.primary
                    }
                    StyledText {
                        id: label
                        x: Tokens.space1 + Tokens.space2
                        anchors.verticalCenter: parent.verticalCenter
                        width: Math.min(implicitWidth, parent.width - x)
                        elide: Text.ElideRight
                        style: "labelLg"
                        color: parent.isToday ? Colors.on.primary : Colors.on.surfaceVariant
                        text: I18n.date(parent.day, "ddd d")
                        Accessible.role: Accessible.ColumnHeader
                        Accessible.name: I18n.date(parent.day, "dddd d MMMM") + (parent.isToday ? ", " + I18n.tr("today") : "")
                    }
                }
            }
        }

        // ── all-day bars ──
        Item {
            id: topBars
            x: Tokens.space3 + Tokens.calendarGutter
            anchors.top: dayLabels.bottom
            anchors.topMargin: root.lanes.count > 0 ? Tokens.space1 : 0
            width: card.colWidth * 7
            height: root.lanes.count * (Tokens.calendarAllDay + Tokens.space1)
            Repeater {
                model: root.lanes.bars
                Rectangle {
                    id: bar
                    required property var modelData
                    readonly property var tone: Calendar.colorOf(modelData.o.calendar)
                    x: modelData.a * card.colWidth + Tokens.spaceHalf
                    y: modelData.lane * (Tokens.calendarAllDay + Tokens.space1)
                    width: (modelData.b - modelData.a + 1) * card.colWidth - Tokens.spaceHalf * 2
                    height: Tokens.calendarAllDay
                    radius: Tokens.radiusSm
                    color: tone.fill
                    border.width: activeFocus ? 2 : 0
                    border.color: Colors.primary
                    activeFocusOnTab: true
                    Accessible.role: Accessible.Button
                    Accessible.name: modelData.o.title + ", " + (modelData.o.allDay ? "all day" : Calendar.describe(modelData.o))
                    Keys.onReturnPressed: root.openEvent(modelData.o, bar)
                    StyledText {
                        x: Tokens.space2
                        width: parent.width - Tokens.space2 * 2
                        anchors.verticalCenter: parent.verticalCenter
                        elide: Text.ElideRight
                        style: "labelMd"
                        weight: 600
                        color: bar.tone.ink
                        text: bar.modelData.o.title
                    }
                    MouseArea {
                        anchors.fill: parent
                        cursorShape: Qt.PointingHandCursor
                        onClicked: root.openEvent(bar.modelData.o, bar)
                    }
                }
            }
        }

        // ── the hours ──
        Flickable {
            id: hours
            anchors.top: topBars.bottom
            anchors.topMargin: Tokens.space2
            anchors.bottom: parent.bottom
            x: Tokens.space3
            width: parent.width - Tokens.space3 * 2
            contentHeight: (root.toHour - root.fromHour) * root.hour + Tokens.space2
            boundsBehavior: Flickable.StopAtBounds
            clip: true
            interactive: !root.dragging
            activeFocusOnTab: true
            Accessible.role: Accessible.Table
            Accessible.name: I18n.tr("Hours")
            Keys.onUpPressed: contentY = Math.max(0, contentY - root.hour)
            Keys.onDownPressed: contentY = Math.min(contentHeight - height, contentY + root.hour)

            Item {
                width: hours.width
                height: hours.contentHeight

                // Hour labels
                Repeater {
                    model: root.toHour - root.fromHour
                    StyledText {
                        required property int index
                        visible: index > 0
                        width: Tokens.calendarGutter - Tokens.space2
                        y: index * root.hour - height / 2
                        horizontalAlignment: Text.AlignRight
                        style: "labelMd"
                        color: Colors.on.surfaceVariant
                        text: Calendar.twelveHour ? I18n.date(new Date(2000, 0, 1, root.fromHour + index), "h AP") : ("0" + (root.fromHour + index)).slice(-2)
                    }
                }

                Repeater {
                    model: 7
                    Item {
                        id: column
                        required property int index
                        readonly property date day: root.dayOf(index)
                        readonly property bool isToday: { Calendar.now; return day.toDateString() === new Date().toDateString(); }
                        x: Tokens.calendarGutter + index * card.colWidth
                        width: card.colWidth
                        height: (root.toHour - root.fromHour) * root.hour

                        Rectangle {
                            width: 1
                            height: parent.height
                            color: Colors.outlineVariant
                        }

                        // Sketching an event on empty hours.
                        MouseArea {
                            id: sketchArea
                            anchors.fill: parent
                            property real pressMin: 0
                            property bool moved: false
                            function minAt(y) {
                                return Math.max(root.fromHour * 60, Math.min(root.toHour * 60, root.fromHour * 60 + y / root.hour * 60));
                            }
                            onPressed: mouse => {
                                pressMin = Math.floor(minAt(mouse.y) / 15) * 15;
                                moved = false;
                            }
                            onPositionChanged: mouse => {
                                const m = root.snap(minAt(mouse.y));
                                if (!moved && Math.abs(m - pressMin) < 15)
                                    return;
                                moved = true;
                                root.sketch = { col: column.index, from: Math.min(pressMin, m), to: Math.max(pressMin + 15, m) };
                            }
                            onReleased: {
                                if (!moved || !root.sketch)
                                    return;
                                const d = column.day;
                                root.newEvent(new Date(d.getFullYear(), d.getMonth(), d.getDate(), 0, root.sketch.from),
                                    new Date(d.getFullYear(), d.getMonth(), d.getDate(), 0, root.sketch.to), sketchBlock);
                            }
                            onDoubleClicked: mouse => {
                                const d = column.day, m = Math.floor(minAt(mouse.y) / 30) * 30;
                                root.sketch = { col: column.index, from: m, to: m + Calendar.options.length };
                                root.newEvent(new Date(d.getFullYear(), d.getMonth(), d.getDate(), 0, m),
                                    new Date(d.getFullYear(), d.getMonth(), d.getDate(), 0, m + Calendar.options.length), sketchBlock);
                            }
                        }

                        Repeater {
                            model: root.blocksOf(column.index)
                            EventBlock {
                                required property var modelData
                                block: modelData
                                view: root
                                columnWidth: card.colWidth
                                dayIndex: column.index
                            }
                        }

                        // Now
                        Rectangle {
                            readonly property real at: { Calendar.now; return root.yOf(new Date()); }
                            visible: column.isToday && at >= 0 && at <= parent.height
                            y: at - height / 2
                            x: -Tokens.space1
                            width: parent.width + Tokens.space1
                            height: Tokens.spaceHalf
                            radius: Tokens.pill(height)
                            color: Colors.primary
                            z: 5
                        }
                    }
                }

                // The sketched block (the new event's dialog grows from it).
                Rectangle {
                    id: sketchBlock
                    readonly property var tone: Calendar.colorOf("personal")
                    visible: root.sketch !== null
                    x: Tokens.calendarGutter + (root.sketch?.col ?? 0) * card.colWidth + Tokens.spaceHalf * 2
                    y: ((root.sketch?.from ?? 0) - root.fromHour * 60) / 60 * root.hour
                    width: card.colWidth - Tokens.spaceHalf * 4
                    height: Math.max(root.hour / 4, ((root.sketch?.to ?? 0) - (root.sketch?.from ?? 0)) / 60 * root.hour)
                    radius: Tokens.radiusMd
                    color: tone.fill
                    border.width: 2
                    border.color: Colors.primary
                    z: 6
                    StyledText {
                        x: Tokens.space2
                        y: Tokens.space1
                        width: parent.width - Tokens.space2 * 2
                        elide: Text.ElideRight
                        style: "labelMd"
                        color: sketchBlock.tone.ink
                        text: root.sketch ? Calendar.timeText(new Date(2000, 0, 1, 0, root.sketch.from)) + " – " + Calendar.timeText(new Date(2000, 0, 1, 0, root.sketch.to)) : ""
                    }
                }
            }
        }
    }

    // An event block is being dragged (the hours stop scrolling under it).
    property bool dragging: false
}
