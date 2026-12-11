import QtQuick
import qs.theme
import qs.services
import qs.components

// Clock cay: the time, the date (bar.dateFormat, "Wed 10 Dec"), or both, the date first in
// bar-subtitle (bar.clockShow). Placed right before Status in the same zone it's docked
// instead, drawn inside the Status cay (BarCays.dockedIn), and this cay isn't built. On a side
// edge the time is 09 over 41 in narrowed numerals and the date the weekday over the day.
// Resting on it (or clicking it, with Status menus on hover off) grows it into the calendar
// menu (MenuCay).
MenuCay {
    id: root

    owner: "clock"
    menu: "calendar"
    readonly property string show: Config.options.bar.clockShow
    readonly property bool showTime: show !== "date"
    readonly property bool showDate: show !== "time"
    label: (showTime ? Time.time : "") + (showTime && showDate ? ", " : "") + (showDate ? Qt.formatDate(Time.now, "dddd d MMMM") : "") + ". Calendar"

    // (A hidden face has no size: the cay measures its children.)
    Row {
        visible: !root.vertical
        width: visible ? implicitWidth : 0
        height: visible ? implicitHeight : 0
        spacing: Tokens.barClockDateGap
        StyledText {
            visible: root.showDate
            anchors.verticalCenter: parent.verticalCenter
            // Alone, the date is the cay's title.
            style: root.showTime ? "barSubtitle" : "barTitle"
            color: root.showTime ? Colors.on.surfaceVariant : Colors.on.surface
            text: Qt.formatDate(Time.now, Config.options.bar.dateFormat)
        }
        StyledText {
            visible: root.showTime
            anchors.verticalCenter: parent.verticalCenter
            style: "barTitle"
            text: Time.time
        }
    }
    // 09 over 41, and the weekday over the day.
    Column {
        visible: root.vertical
        width: visible ? implicitWidth : 0
        height: visible ? implicitHeight : 0
        spacing: Tokens.spaceHalf
        Column {
            visible: root.showDate
            anchors.horizontalCenter: parent.horizontalCenter
            StyledText {
                anchors.horizontalCenter: parent.horizontalCenter
                style: "barSubtitle"
                color: Colors.on.surfaceVariant
                text: Qt.formatDate(Time.now, "ddd")
            }
            StyledText {
                anchors.horizontalCenter: parent.horizontalCenter
                style: root.showTime ? "barSubtitle" : "barClockVertical"
                wdth: 75
                text: Qt.formatDate(Time.now, "d")
            }
        }
        Repeater {
            model: root.vertical && root.showTime ? Time.time.split(/[:.\s]/).slice(0, 2) : []
            StyledText {
                required property string modelData
                anchors.horizontalCenter: parent.horizontalCenter
                style: "barClockVertical"
                wdth: 75
                text: modelData
            }
        }
    }
}
