import QtQuick
import qs.theme
import qs.services
import qs.components

// Dive's Timer card: the running timer (its name, time left, pause and cancel), or quick
// timers to start one.
Item {
    id: root
    width: parent?.width ?? 0
    height: Countdown.active ? running.implicitHeight : quick.implicitHeight

    Row {
        id: running
        visible: Countdown.active
        width: parent.width
        spacing: Tokens.space3
        Column {
            anchors.verticalCenter: parent.verticalCenter
            width: parent.width - buttons.width - parent.spacing
            StyledText {
                style: "labelMd"
                color: Colors.on.surfaceVariant
                text: Countdown.label
            }
            StyledText {
                style: "headlineSm"
                text: Countdown.text
                Accessible.role: Accessible.StaticText
                Accessible.name: Countdown.label + ", " + I18n.tr("%1 left", Countdown.text)
            }
        }
        Row {
            id: buttons
            anchors.verticalCenter: parent.verticalCenter
            spacing: Tokens.space1
            ToneButton {
                icon: Countdown.paused ? "play_arrow" : "pause"
                label: Countdown.paused ? I18n.tr("Resume the timer") : I18n.tr("Pause the timer")
                filled: true
                onClicked: Countdown.toggle()
            }
            ToneButton {
                icon: "close"
                label: I18n.tr("Cancel the timer")
                onClicked: Countdown.cancel()
            }
        }
    }

    Row {
        id: quick
        visible: !Countdown.active
        width: parent.width
        spacing: Tokens.space2
        Repeater {
            model: [5, 10, 15, 30]
            ToneButton {
                required property int modelData
                width: (quick.width - quick.spacing * 3) / 4
                text: I18n.tr("%1 min", modelData)
                label: I18n.tr("Start a %1 minute timer", modelData)
                onClicked: Countdown.start(modelData * 60, I18n.tr("Timer"))
            }
        }
    }
}
