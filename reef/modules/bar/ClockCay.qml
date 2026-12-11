import QtQuick
import qs.theme
import qs.services
import qs.components

// Clock cay (parts/Cays-New → Clock): the time, and with bar.clockDate the date before it.
// Placed right before Status in the same zone it's docked instead, drawn inside the Status cay
// (BarCays.clockDocked), and this cay isn't built. On a side edge it's 09 over 41 in narrowed
// numerals, as the docked clock is. Resting on it (or clicking it, with Status menus on hover
// off) grows it into the calendar menu (MenuCay).
MenuCay {
    id: root

    owner: "clock"
    menu: "calendar"
    label: `${Time.time}${Config.options.bar.clockDate ? ", " + Qt.formatDate(Time.now, "dddd d MMMM") : ""}. Calendar`

    // (A hidden face has no size: the cay measures its children.)
    Row {
        visible: !root.vertical
        width: visible ? implicitWidth : 0
        height: visible ? implicitHeight : 0
        spacing: Tokens.barClockDateGap
        StyledText {
            visible: Config.options.bar.clockDate
            anchors.verticalCenter: parent.verticalCenter
            style: "barSubtitle"
            color: Colors.on.surfaceVariant
            text: Qt.formatDate(Time.now, "ddd d MMM")
        }
        StyledText {
            anchors.verticalCenter: parent.verticalCenter
            style: "barTitle"
            text: Time.time
        }
    }
    // 09 over 41
    Column {
        visible: root.vertical
        width: visible ? implicitWidth : 0
        height: visible ? implicitHeight : 0
        Repeater {
            model: root.vertical ? Time.time.split(/[:.\s]/).slice(0, 2) : []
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
