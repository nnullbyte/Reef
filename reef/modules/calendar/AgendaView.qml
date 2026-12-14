import QtQuick
import Quickshell
import qs.theme
import qs.services
import qs.components

// Calendar → Agenda (apps/Calendar), and the search's results: days as groups ("Today",
// "Tomorrow", "Thu 10 Dec"), each a card of rows with the event's color bar, its time,
// title and place. An empty day shows only when it's today ("Nothing planned").
//
// The agenda runs eight weeks from the selected day; with `results` set (the search) it
// lists those instead.
Item {
    id: root

    signal openEvent(var occurrence, Item from)

    property var results: null                  // occurrences to list instead (the search)
    readonly property date from: {
        const f = Calendar.focusDate;
        return new Date(f.getFullYear(), f.getMonth(), f.getDate());
    }
    readonly property var groups: {
        Calendar.events;
        Calendar.options.hidden;
        Calendar.now;
        const list = results ?? Calendar.between(from, new Date(from.getFullYear(), from.getMonth(), from.getDate() + 56));
        const out = [];
        const byDay = {};
        const today = new Date();
        today.setHours(0, 0, 0, 0);
        // An event lists under each of its days (from the first shown one).
        for (const o of list) {
            const first = new Date(o.start);
            first.setHours(0, 0, 0, 0);
            const startDay = results ? first : new Date(Math.max(first.getTime(), from.getTime()));
            for (let d = new Date(startDay); d < o.end || d.getTime() === startDay.getTime(); d.setDate(d.getDate() + 1)) {
                if (!results && d.getTime() >= from.getTime() + 56 * 86400000)
                    break;
                const k = d.getTime();
                if (!byDay[k]) {
                    byDay[k] = { day: new Date(k), items: [] };
                    out.push(byDay[k]);
                }
                byDay[k].items.push(o);
                if (results)
                    break;
            }
        }
        if (!results && !byDay[today.getTime()] && today.getTime() >= from.getTime() && today.getTime() < from.getTime() + 56 * 86400000)
            out.push({ day: today, items: [] });
        return out.sort((a, b) => a.day - b.day);
    }

    function dayName(d) {
        const t = new Date();
        t.setHours(0, 0, 0, 0);
        const n = Math.round((d.getTime() - t.getTime()) / 86400000);
        if (n === 0)
            return I18n.tr("Today");
        if (n === 1)
            return I18n.tr("Tomorrow");
        if (n === -1)
            return I18n.tr("Yesterday");
        return Qt.formatDate(d, d.getFullYear() === t.getFullYear() ? "ddd d MMM" : "ddd d MMM yyyy");
    }

    ListView {
        id: list
        anchors.fill: parent
        anchors.leftMargin: Tokens.appPagePadding
        anchors.rightMargin: Tokens.appPagePadding
        bottomMargin: Tokens.appPagePadding
        clip: true
        spacing: Tokens.space4
        boundsBehavior: Flickable.StopAtBounds
        model: root.groups
        activeFocusOnTab: false
        Accessible.role: Accessible.List
        Accessible.name: root.results ? I18n.tr("Events found") : I18n.tr("Agenda")

        delegate: Column {
            id: group
            required property var modelData
            width: list.width
            spacing: Tokens.space2

            StyledText {
                leftPadding: Tokens.space2
                style: "settingsSection"
                color: Colors.on.surfaceVariant
                text: root.dayName(group.modelData.day)
                Accessible.role: Accessible.Heading
            }
            Rectangle {
                width: parent.width
                height: rows.implicitHeight + Tokens.space2 * 2
                radius: Tokens.radiusXl
                color: Colors.surfaceContainerHigh

                Column {
                    id: rows
                    x: Tokens.space2
                    y: Tokens.space2
                    width: parent.width - Tokens.space2 * 2
                    spacing: Tokens.spaceHalf

                    StyledText {
                        visible: group.modelData.items.length === 0
                        leftPadding: Tokens.space3
                        topPadding: Tokens.space2
                        bottomPadding: Tokens.space2
                        style: "bodyLg"
                        color: Colors.on.surfaceVariant
                        text: I18n.tr("Nothing planned")
                    }
                    Repeater {
                        model: group.modelData.items
                        Item {
                            id: row
                            required property var modelData
                            readonly property var tone: Calendar.colorOf(modelData.calendar)
                            width: rows.width
                            height: Math.max(Tokens.settingsRowHeight, info.implicitHeight + Tokens.space2 * 2)
                            activeFocusOnTab: true
                            Accessible.role: Accessible.Button
                            Accessible.name: modelData.title + ", " + Calendar.spanText(modelData, group.modelData.day) + (modelData.location ? ", " + modelData.location : "")
                            Keys.onReturnPressed: root.openEvent(modelData, row)
                            Keys.onSpacePressed: root.openEvent(modelData, row)

                            Rectangle {
                                anchors.fill: parent
                                radius: Tokens.radiusLg
                                color: Colors.on.surface
                                opacity: rowMouse.pressed ? Tokens.statePressedOpacity : rowMouse.containsMouse ? Tokens.stateHoverOpacity : 0
                            }
                            Rectangle {
                                anchors.fill: parent
                                radius: Tokens.radiusLg
                                color: "transparent"
                                border.width: row.activeFocus ? 2 : 0
                                border.color: Colors.primary
                            }
                            Rectangle {
                                id: colorBar
                                x: Tokens.space3
                                anchors.verticalCenter: parent.verticalCenter
                                width: Tokens.space1
                                height: parent.height - Tokens.space2 * 2
                                radius: Tokens.pill(width)
                                color: row.tone.fill
                            }
                            StyledText {
                                id: time
                                anchors.left: colorBar.right
                                anchors.leftMargin: Tokens.space3
                                anchors.verticalCenter: parent.verticalCenter
                                width: Tokens.calendarFieldLabel * 1.4
                                elide: Text.ElideRight
                                style: "bodyMd"
                                color: Colors.on.surfaceVariant
                                text: Calendar.spanText(row.modelData, group.modelData.day)
                            }
                            Column {
                                id: info
                                anchors.left: time.right
                                anchors.leftMargin: Tokens.space3
                                anchors.right: parent.right
                                anchors.rightMargin: Tokens.space3
                                anchors.verticalCenter: parent.verticalCenter
                                StyledText {
                                    width: parent.width
                                    elide: Text.ElideRight
                                    style: "titleMd"
                                    color: Colors.on.surface
                                    text: row.modelData.title
                                }
                                StyledText {
                                    visible: text !== ""
                                    width: parent.width
                                    elide: Text.ElideRight
                                    style: "bodyMd"
                                    color: Colors.on.surfaceVariant
                                    text: row.modelData.location
                                }
                            }
                            MouseArea {
                                id: rowMouse
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: root.openEvent(row.modelData, row)
                            }
                        }
                    }
                }
            }
        }
    }

    EmptyState {
        visible: list.count === 0
        anchors.centerIn: parent
        icon: root.results ? "search_off" : "event_available"
        tint: "primary"
        text: root.results ? I18n.tr("No events match") : I18n.tr("Nothing planned")
    }
}
