import QtQuick
import Quickshell
import qs.theme
import qs.services
import qs.components

// An alarm (SURFACES.md → Clock → Alarms; apps/Clock): a surface-container-high radius-xl
// card with the time in app-numeral (on-surface-variant when off), its label or days under
// it, the seven day circles and a switch. Clicking it grows it in place (spatial-default)
// into its editor: hour and minute, the label, the sound, the snooze, Delete and Done.
//
//   AlarmCard { alarm: modelData; open: page.editing === modelData.id; onOpenRequested: … }
Item {
    id: root

    required property var alarm
    property bool open: false
    signal openRequested
    signal closeRequested

    readonly property bool on: alarm.on
    readonly property real pad: Tokens.appCardPadding

    height: heightSpring.value
    clip: true
    Spring {
        id: heightSpring
        spec: Motion.spatialDefault
        target: summary.height + root.pad * 2 + (root.open ? editor.implicitHeight + Tokens.space4 : 0)
    }

    Rectangle {
        anchors.fill: parent
        radius: Tokens.radiusXl
        color: Colors.surfaceContainerHigh
        border.width: summary.activeFocus ? 2 : 0
        border.color: Colors.primary
        Rectangle {
            anchors.fill: parent
            radius: parent.radius
            color: Colors.on.surface
            opacity: !root.open && cardMouse.containsMouse ? Tokens.stateHoverOpacity : 0
        }
    }
    MouseArea {
        id: cardMouse
        anchors.fill: parent
        hoverEnabled: true
        cursorShape: root.open ? Qt.ArrowCursor : Qt.PointingHandCursor
        onClicked: if (!root.open) root.openRequested()
    }

    // ── the alarm ──
    Item {
        id: summary
        x: root.pad
        y: root.pad
        width: root.width - root.pad * 2
        height: Math.max(timeCol.implicitHeight, Tokens.appDayChip)
        activeFocusOnTab: true
        Accessible.role: Accessible.Button
        Accessible.name: I18n.tr("Alarm %1, %2, %3", Clock.timeText(root.alarm.hour, root.alarm.minute), root.alarm.label || Clock.daysText(root.alarm.days), root.on ? I18n.tr("on") : I18n.tr("off")) + ". " + (root.open ? I18n.tr("Close") : I18n.tr("Edit"))
        Keys.onReturnPressed: root.open ? root.closeRequested() : root.openRequested()
        Keys.onSpacePressed: root.open ? root.closeRequested() : root.openRequested()

        Column {
            id: timeCol
            anchors.verticalCenter: parent.verticalCenter
            StyledText {
                style: "appNumeral"
                color: root.on ? Colors.on.surface : Colors.on.surfaceVariant
                text: Clock.timeText(root.alarm.hour, root.alarm.minute)
            }
            StyledText {
                style: "bodyLg"
                color: Colors.on.surfaceVariant
                text: root.alarm.label || Clock.daysText(root.alarm.days)
            }
        }

        Row {
            anchors.right: toggle.left
            anchors.rightMargin: Tokens.space6
            anchors.verticalCenter: parent.verticalCenter
            spacing: Tokens.space1 + Tokens.spaceHalf
            // Hidden for a once-only alarm (unless it's being edited), and when the window is
            // too narrow for them (the label says the days).
            visible: (root.open || (root.alarm.days ?? []).some(v => v)) && summary.width - timeCol.width - toggle.width > width + Tokens.space6 * 2
            Repeater {
                model: 7
                Rectangle {
                    id: day
                    required property int index
                    readonly property bool dayOn: !!root.alarm.days?.[index]
                    width: Tokens.appDayChip
                    height: width
                    radius: Tokens.pill(width)
                    color: dayOn ? Colors.primaryContainer : Colors.surfaceContainerHighest
                    border.width: activeFocus ? 2 : 0
                    border.color: Colors.primary
                    activeFocusOnTab: true
                    Accessible.role: Accessible.CheckBox
                    Accessible.name: ["Monday", "Tuesday", "Wednesday", "Thursday", "Friday", "Saturday", "Sunday"][index]
                    Accessible.checked: dayOn
                    function flip() {
                        const d = (root.alarm.days ?? [false, false, false, false, false, false, false]).slice();
                        d[index] = !d[index];
                        Clock.setAlarm(root.alarm.id, { days: d });
                    }
                    Keys.onSpacePressed: flip()
                    Keys.onReturnPressed: flip()
                    StyledText {
                        anchors.centerIn: parent
                        style: "labelLg"
                        color: day.dayOn ? Colors.on.primaryContainer : Colors.on.surfaceVariant
                        text: "MTWTFSS"[day.index]
                    }
                    MouseArea {
                        anchors.fill: parent
                        cursorShape: Qt.PointingHandCursor
                        onClicked: day.flip()
                    }
                }
            }
        }

        Switch {
            id: toggle
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            checked: root.on
            label: I18n.tr("%1 at %2", root.alarm.label || I18n.tr("Alarm"), Clock.timeText(root.alarm.hour, root.alarm.minute))
            onToggled: Clock.toggleAlarm(root.alarm.id)
        }
    }

    // ── the editor ──
    Grid {
        id: editor
        x: root.pad
        y: summary.y + summary.height + Tokens.space4
        width: root.width - root.pad * 2
        columns: 2
        columnSpacing: Tokens.space6
        rowSpacing: Tokens.space4
        verticalItemAlignment: Grid.AlignVCenter
        visible: heightSpring.value > summary.height + root.pad * 2 + 1
        opacity: root.open ? 1 : 0
        enabled: root.open
        Behavior on opacity {
            MotionAnimation {
                spec: Motion.effectsFast
            }
        }
        readonly property real fieldX: Math.max(timeLabel.implicitWidth, labelLabel.implicitWidth, soundLabel.implicitWidth) + columnSpacing

        // Time
        StyledText {
            id: timeLabel
            style: "labelLg"
            color: Colors.on.surfaceVariant
            text: I18n.tr("Time")
        }
        Row {
            spacing: Tokens.space2
            readonly property int h12: root.alarm.hour % 12 === 0 ? 12 : root.alarm.hour % 12
            SpinField {
                id: hourField
                label: I18n.tr("Hour")
                from: Clock.twelveHour ? 1 : 0
                to: Clock.twelveHour ? 12 : 23
                value: Clock.twelveHour ? parent.h12 : root.alarm.hour
                onMoved: v => Clock.setAlarm(root.alarm.id, { hour: Clock.twelveHour ? (v % 12) + (root.alarm.hour >= 12 ? 12 : 0) : v })
            }
            StyledText {
                anchors.verticalCenter: parent.verticalCenter
                style: "appNumeral"
                text: ":"
            }
            SpinField {
                label: I18n.tr("Minute")
                from: 0
                to: 59
                value: root.alarm.minute
                onMoved: v => Clock.setAlarm(root.alarm.id, { minute: v })
            }
            SegmentedButtons {
                visible: Clock.twelveHour
                anchors.verticalCenter: parent.verticalCenter
                width: Tokens.appDayChip * 4
                label: I18n.tr("AM or PM")
                options: [{ value: "am", label: I18n.tr("AM") }, { value: "pm", label: I18n.tr("PM") }]
                current: root.alarm.hour >= 12 ? "pm" : "am"
                onSelected: v => Clock.setAlarm(root.alarm.id, { hour: (root.alarm.hour % 12) + (v === "pm" ? 12 : 0) })
            }
        }

        // Label
        StyledText {
            id: labelLabel
            style: "labelLg"
            color: Colors.on.surfaceVariant
            text: I18n.tr("Label")
        }
        Rectangle {
            width: Math.min(Tokens.clockLabelWidth, editor.width - editor.fieldX)
            height: Tokens.appTool + Tokens.space2
            radius: Tokens.radiusMd
            color: Colors.surfaceContainerHighest
            border.width: labelInput.activeFocus ? 2 : 0
            border.color: Colors.primary
            TextInput {
                TypingSounds {}
                id: labelInput
                anchors.fill: parent
                anchors.leftMargin: Tokens.space4
                anchors.rightMargin: Tokens.space4
                verticalAlignment: TextInput.AlignVCenter
                font: Type.font("bodyLg", undefined, QsWindow.window?.textScale ?? 1)
                color: Colors.on.surface
                selectionColor: Colors.primary
                selectedTextColor: Colors.on.primary
                clip: true
                text: root.alarm.label
                activeFocusOnTab: true
                Accessible.role: Accessible.EditableText
                Accessible.name: I18n.tr("Label")
                onEditingFinished: if (text !== root.alarm.label) Clock.setAlarm(root.alarm.id, { label: text.trim() })
                StyledText {
                    anchors.verticalCenter: parent.verticalCenter
                    visible: parent.text === ""
                    style: "bodyLg"
                    color: Colors.on.surfaceVariant
                    text: I18n.tr("Alarm")
                }
            }
        }

        // Sound and snooze
        StyledText {
            id: soundLabel
            style: "labelLg"
            color: Colors.on.surfaceVariant
            text: I18n.tr("Sound")
        }
        Flow {
            width: editor.width - editor.fieldX
            spacing: Tokens.space2
            Repeater {
                model: Sounds.alarmSounds.concat([{ value: "file", label: soundIsFile ? fileName : I18n.tr("A file…") }])
                readonly property bool soundIsFile: String(root.alarm.sound).startsWith("/")
                readonly property string fileName: String(root.alarm.sound).split("/").pop()
                ToneButton {
                    required property var modelData
                    readonly property bool chosen: modelData.value === "file" ? String(root.alarm.sound).startsWith("/") : root.alarm.sound === modelData.value
                    icon: chosen ? "music_note" : ""
                    text: modelData.label
                    label: I18n.tr("Sound: %1", modelData.label)
                    tone: chosen ? "secondary" : "neutral"
                    neutralColor: Colors.surfaceContainerHighest
                    onClicked: {
                        if (modelData.value === "file") {
                            FilePicker.open({ title: I18n.tr("Choose an alarm sound") }, paths => {
                                if (paths.length > 0)
                                    Clock.setAlarm(root.alarm.id, { sound: paths[0] });
                            });
                        } else {
                            Clock.setAlarm(root.alarm.id, { sound: modelData.value });
                            Sounds.playAlarm(modelData.value, Config.options.clock.volume);
                        }
                    }
                }
            }
        }

        StyledText {
            style: "labelLg"
            color: Colors.on.surfaceVariant
            text: I18n.tr("Snooze")
        }
        SegmentedButtons {
            width: Math.min(Tokens.clockLabelWidth, editor.width - editor.fieldX)
            label: I18n.tr("Snooze")
            options: [{ value: "5", label: I18n.tr("5 min") }, { value: "10", label: I18n.tr("10 min") }, { value: "15", label: I18n.tr("15 min") }]
            current: String(root.alarm.snooze || Config.options.clock.snoozeMinutes)
            onSelected: v => Clock.setAlarm(root.alarm.id, { snooze: Number(v) })
        }

        Item {
            width: 1
            height: 1
        }
        Item {
            width: editor.width - editor.fieldX
            height: Tokens.appTool
            ToneButton {
                icon: "delete"
                text: I18n.tr("Delete")
                tone: "error"
                onClicked: Clock.removeAlarm(root.alarm.id)
            }
            ToneButton {
                anchors.right: parent.right
                text: I18n.tr("Done")
                tone: "primary"
                onClicked: root.closeRequested()
            }
        }
    }
}
