import QtQuick
import qs.theme
import qs.services
import qs.components

// Clock → Timers: chips that start a timer straight away (1, 3, 5, 10, 15, 25 min) and
// Custom (hours, minutes and seconds, then Start), over the timers as cards (TimerCard) in
// a grid.
Flickable {
    id: root

    readonly property string subtitle: ""
    readonly property string actionText: ""
    function back() {
        if (!custom)
            return false;
        custom = false;
        return true;
    }

    property bool custom: false
    property int customH: 0
    property int customM: 5
    property int customS: 0

    contentHeight: column.height + Tokens.appPagePadding
    clip: true
    boundsBehavior: Flickable.StopAtBounds

    Column {
        id: column
        x: Tokens.appPagePadding
        width: root.width - Tokens.appPagePadding * 2
        spacing: Tokens.appGap

        Flow {
            width: parent.width
            spacing: Tokens.space2
            Repeater {
                model: [1, 3, 5, 10, 15, 25]
                ToneButton {
                    required property int modelData
                    text: I18n.tr("%1 min", modelData)
                    label: I18n.tr("Start a %1 minute timer", modelData)
                    onClicked: Countdown.start(modelData * 60, I18n.tr("Timer"))
                }
            }
            ToneButton {
                icon: "add"
                text: I18n.tr("Custom")
                tone: root.custom ? "secondary" : "primary"
                onClicked: root.custom = !root.custom
            }
        }

        // Custom: hours : minutes : seconds, then Start.
        Rectangle {
            visible: root.custom
            width: customRow.implicitWidth + Tokens.appCardPadding * 2
            height: customRow.implicitHeight + Tokens.appCardPadding * 2
            radius: Tokens.radiusXl
            color: Colors.surfaceContainerHigh
            Row {
                id: customRow
                anchors.centerIn: parent
                spacing: Tokens.space2
                SpinField {
                    label: I18n.tr("Hours")
                    from: 0
                    to: 23
                    value: root.customH
                    onMoved: v => root.customH = v
                }
                StyledText {
                    anchors.verticalCenter: parent.verticalCenter
                    style: "appNumeral"
                    text: ":"
                }
                SpinField {
                    label: I18n.tr("Minutes")
                    from: 0
                    to: 59
                    value: root.customM
                    onMoved: v => root.customM = v
                }
                StyledText {
                    anchors.verticalCenter: parent.verticalCenter
                    style: "appNumeral"
                    text: ":"
                }
                SpinField {
                    label: I18n.tr("Seconds")
                    from: 0
                    to: 59
                    value: root.customS
                    onMoved: v => root.customS = v
                }
                Item {
                    width: Tokens.space3
                    height: 1
                }
                ToneButton {
                    anchors.verticalCenter: parent.verticalCenter
                    icon: "play_arrow"
                    text: I18n.tr("Start")
                    tone: "accent"
                    enabled: root.customH + root.customM + root.customS > 0
                    opacity: enabled ? 1 : Tokens.disabledOpacity
                    onClicked: {
                        Countdown.start(root.customH * 3600 + root.customM * 60 + root.customS, I18n.tr("Timer"));
                        root.custom = false;
                    }
                }
            }
        }

        Flow {
            width: parent.width
            spacing: Tokens.space4
            Repeater {
                model: Countdown.timers
                TimerCard {
                    required property var modelData
                    timer: modelData
                }
            }
        }
    }

    // On the page itself, not in the scrolled content (which is only as tall as the list).
    EmptyState {
        parent: root
        visible: Countdown.timers.length === 0 && !root.custom
        anchors.centerIn: parent
        icon: "hourglass_top"
        text: I18n.tr("No timers")
    }
}
