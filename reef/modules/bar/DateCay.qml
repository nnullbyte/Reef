import QtQuick
import qs.theme
import qs.services
import qs.components

// Date cay: the date (bar.dateFormat, "Wed 10 Dec"); on a side edge the weekday over the
// day. Grows into the calendar menu, as the Clock cay does.
MenuCay {
    id: root
    owner: "date"
    menu: "calendar"
    label: Qt.formatDate(Time.now, "dddd d MMMM") + ". Calendar"

    // (A hidden face has no size: the cay measures its children.)
    Item {
        visible: !root.vertical
        width: visible ? flat.implicitWidth : 0
        height: visible ? flat.implicitHeight : 0
        StyledText {
            id: flat
            style: "barTitle"
            text: Qt.formatDate(Time.now, Config.options.bar.dateFormat)
        }
    }
    Column {
        visible: root.vertical
        width: visible ? implicitWidth : 0
        height: visible ? implicitHeight : 0
        StyledText {
            anchors.horizontalCenter: parent.horizontalCenter
            style: "barSubtitle"
            color: Colors.on.surfaceVariant
            text: Qt.formatDate(Time.now, "ddd")
        }
        StyledText {
            anchors.horizontalCenter: parent.horizontalCenter
            style: "barClockVertical"
            wdth: 75
            text: Qt.formatDate(Time.now, "d")
        }
    }
}
