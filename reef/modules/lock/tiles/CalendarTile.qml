import QtQuick
import qs.theme
import qs.services
import qs.components

// The calendar lock widget. Small: the weekday, the day (lock-tile-big) and the month, on
// primary-container. Wide: and the next event (or "No events today"). Large: the month,
// today on a primary circle.
LockTile {
    id: root

    readonly property date today: Time.now
    color: size === "large" ? Colors.surfaceContainerHigh : Colors.primaryContainer
    readonly property color ink: size === "large" ? Colors.on.surface : Colors.on.primaryContainer

    Accessible.role: Accessible.StaticText
    Accessible.name: Qt.formatDate(today, "dddd d MMMM") + (Calendar.next ? ", next " + Calendar.next.title : "")

    // Small and wide: the day.
    Column {
        visible: root.size !== "large"
        x: root.pad
        anchors.verticalCenter: parent.verticalCenter
        StyledText {
            style: "labelLg"
            color: root.ink
            text: Qt.formatDate(root.today, "dddd")
        }
        StyledText {
            style: "lockTileBig"
            color: root.ink
            text: Qt.formatDate(root.today, "d")
        }
        StyledText {
            style: "labelMd"
            color: root.ink
            opacity: Tokens.widgetSecondaryOpacity
            text: Qt.formatDate(root.today, "MMMM")
        }
    }
    // Wide: the next event.
    Rectangle {
        visible: root.size === "wide"
        anchors.right: parent.right
        anchors.rightMargin: Tokens.space2
        anchors.top: parent.top
        anchors.topMargin: Tokens.space2
        anchors.bottom: parent.bottom
        anchors.bottomMargin: Tokens.space2
        width: parent.width / 2 + Tokens.space2
        radius: root.radius - Tokens.space2
        color: Colors.surfaceContainerHigh
        Column {
            anchors.fill: parent
            anchors.margins: Tokens.space3
            spacing: Tokens.spaceHalf
            Icon {
                name: "event"
                size: Tokens.iconSm
                color: Colors.primary
            }
            StyledText {
                width: parent.width
                elide: Text.ElideRight
                maximumLineCount: 2
                wrapMode: Text.Wrap
                lineHeightMode: Text.ProportionalHeight
                lineHeight: 1
                style: "labelLg"
                text: Calendar.next ? Calendar.next.title : I18n.tr("No events")
            }
            StyledText {
                width: parent.width
                elide: Text.ElideRight
                style: "bodySm"
                color: Colors.on.surfaceVariant
                text: Calendar.next ? Calendar.describe(Calendar.next) : I18n.tr("Nothing coming up")
            }
        }
    }

    // Large: the month.
    Column {
        id: month
        visible: root.size === "large"
        x: root.pad
        y: root.pad
        width: root.innerW
        spacing: Tokens.space1
        readonly property date first: new Date(root.today.getFullYear(), root.today.getMonth(), 1)
        // Monday first.
        readonly property int lead: (first.getDay() + 6) % 7
        readonly property int days: new Date(root.today.getFullYear(), root.today.getMonth() + 1, 0).getDate()
        readonly property real cell: width / 7

        StyledText {
            style: "labelLg"
            text: Qt.formatDate(root.today, "MMMM yyyy")
        }
        Grid {
            columns: 7
            Repeater {
                model: ["M", "T", "W", "T", "F", "S", "S"]
                StyledText {
                    required property string modelData
                    width: month.cell
                    horizontalAlignment: Text.AlignHCenter
                    style: "calendarWeekday"
                    color: Colors.on.surfaceVariant
                    text: modelData
                }
            }
            Repeater {
                model: month.lead + month.days
                Item {
                    required property int index
                    readonly property int day: index - month.lead + 1
                    readonly property bool isToday: day === root.today.getDate()
                    width: month.cell
                    height: width * 0.8
                    Rectangle {
                        anchors.centerIn: parent
                        visible: parent.isToday
                        width: parent.height
                        height: width
                        radius: Tokens.pill(width)
                        color: Colors.primary
                    }
                    StyledText {
                        anchors.centerIn: parent
                        visible: parent.day > 0
                        style: "calendarDay"
                        color: parent.isToday ? Colors.on.primary : Colors.on.surface
                        text: parent.day
                    }
                }
            }
        }
    }
}
