import QtQuick
import Quickshell.Hyprland
import qs.theme
import qs.services
import qs.components

// Settings → Island: its style, color and behavior, and which live activities it shows.
Column {
    id: root

    spacing: Tokens.settingsGap

    readonly property var bar: Config.options.bar
    readonly property var island: Config.options.island

    // A pill that is on or off, for picking several of a list (Sonar metrics, Lagoon tiles).
    component PickChip: Item {
        id: pick
        property string text: ""
        property string icon: ""
        property bool on: false
        property bool canTurnOn: true
        signal toggled
        width: pickRow.implicitWidth + Tokens.space3 * 2
        height: Tokens.chipHeight
        opacity: on || canTurnOn ? 1 : 0.5
        activeFocusOnTab: true
        Accessible.role: Accessible.CheckBox
        Accessible.checked: on
        Accessible.name: text
        Keys.onReturnPressed: if (on || canTurnOn) toggled()
        Keys.onSpacePressed: if (on || canTurnOn) toggled()
        Rectangle {
            anchors.fill: parent
            radius: Tokens.pill(height)
            color: pick.on ? Colors.secondaryContainer : pickMouse.containsMouse ? Qt.tint(Colors.surfaceContainerHighest, Qt.alpha(Colors.on.surface, Tokens.stateHoverOpacity)) : Colors.surfaceContainerHighest
            border.width: pick.activeFocus ? 2 : 0
            border.color: Colors.primary
            Behavior on color { ColorAnimation { duration: Motion.duration(Motion.effectsFast) } }
        }
        Row {
            id: pickRow
            anchors.centerIn: parent
            spacing: Tokens.space1
            Icon {
                anchors.verticalCenter: parent.verticalCenter
                name: pick.on ? "check" : pick.icon
                size: Tokens.iconXs
                color: pick.on ? Colors.on.secondaryContainer : Colors.on.surfaceVariant
            }
            StyledText {
                anchors.verticalCenter: parent.verticalCenter
                style: "chipLabel"
                color: pick.on ? Colors.on.secondaryContainer : Colors.on.surface
                text: pick.text
            }
        }
        MouseArea {
            id: pickMouse
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: pick.on || pick.canTurnOn ? Qt.PointingHandCursor : Qt.ArrowCursor
            onClicked: if (pick.on || pick.canTurnOn) pick.toggled()
        }
    }
    function toggleIn(list, id, max) {
        const l = Array.from(list);
        const i = l.indexOf(id);
        if (i >= 0)
            l.splice(i, 1);
        else if (l.length < max)
            l.push(id);
        return l;
    }

    SettingsSection {
        width: parent.width
        title: I18n.tr("Island")
        SwitchRow {
            width: parent.width
            text: I18n.tr("Island")
            description: I18n.tr("Off: notifications come as toasts, and the Island's tabs aren't shown.")
            checked: root.island.enabled
            onToggled: Config.options.island.enabled = !checked
        }
        Column {
            visible: root.island.enabled
            width: parent.width
            spacing: Tokens.space2
            StyledText {
                style: "rowLabel"
                text: I18n.tr("Style")
            }
            SegmentedButtons {
                width: parent.width
                label: I18n.tr("Island style")
                options: [{ value: "island", label: I18n.tr("Island") }, { value: "notch", label: I18n.tr("Notch") }]
                current: root.island.style
                onSelected: v => Config.options.island.style = v
            }
        }
        Column {
            visible: root.island.enabled
            width: parent.width
            spacing: Tokens.space2
            StyledText {
                style: "rowLabel"
                text: I18n.tr("Position")
            }
            SegmentedButtons {
                width: parent.width
                label: I18n.tr("Island position")
                options: [{ value: "left", label: I18n.tr("Left") }, { value: "center", label: I18n.tr("Center") }, { value: "right", label: I18n.tr("Right") }]
                current: root.island.position
                onSelected: v => Config.options.island.position = v
            }
        }
        SwitchRow {
            visible: root.island.enabled
            width: parent.width
            text: I18n.tr("Move out of the way")
            description: I18n.tr("When something is where it rests, it moves to another place, or below as a last resort.")
            checked: root.island.avoid
            onToggled: Config.options.island.avoid = !checked
        }
        Column {
            visible: root.island.enabled
            width: parent.width
            spacing: Tokens.space2
            StyledText {
                style: "rowLabel"
                text: I18n.tr("Island color")
            }
            SegmentedButtons {
                width: parent.width
                label: I18n.tr("Island color")
                options: Tokens.islandToneIds.map(id => ({ value: id, label: ({ black: I18n.tr("Black"), graphite: I18n.tr("Graphite"), tinted: I18n.tr("Tinted"), light: I18n.tr("Light") })[id] ?? id }))
                current: root.island.color
                onSelected: v => Config.options.island.color = v
            }
        }
        SwitchRow {
            visible: root.island.enabled
            width: parent.width
            text: I18n.tr("Island peek")
            description: I18n.tr("Point at the Island to see the current activity.")
            checked: root.island.peek
            onToggled: Config.options.island.peek = !checked
        }
        SwitchRow {
            visible: root.island.enabled
            width: parent.width
            text: I18n.tr("Hide the Island over apps")
            description: I18n.tr("It drops back in when you point at the top center.")
            checked: Config.options.motion.islandHoverReveal
            onToggled: Config.options.motion.islandHoverReveal = !checked
        }
        SwitchRow {
            visible: root.island.enabled
            width: parent.width
            text: I18n.tr("Detect screen recording")
            checked: root.island.detectRecording
            onToggled: Config.options.island.detectRecording = !checked
        }
        SwitchRow {
            visible: root.island.enabled
            width: parent.width
            text: I18n.tr("Drop onto the Island to keep on the Shelf")
            checked: root.island.dropToShelf
            onToggled: Config.options.island.dropToShelf = !checked
        }
    }

    SettingsSection {
        visible: root.island.enabled
        width: parent.width
        title: I18n.tr("Activities")
        Repeater {
            model: [
                ["alarm", I18n.tr("Alarms and finished timers")], ["recording", I18n.tr("Screen recording")], ["screenShare", I18n.tr("Screen sharing")], ["micCamera", I18n.tr("Microphone and camera in use")],
                ["battery", I18n.tr("Low battery and charging")], ["bluetooth", I18n.tr("Bluetooth device connected")], ["timer", I18n.tr("Timer")],
                ["stopwatch", I18n.tr("Stopwatch")], ["media", I18n.tr("Media")], ["keepAwake", I18n.tr("Keep awake")],
                ["progress", I18n.tr("Progress from notifications")], ["event", I18n.tr("Upcoming event")], ["focus", I18n.tr("Focus session")],
                ["coral", "Coral"]
            ]
            SwitchRow {
                required property var modelData
                width: parent.width
                text: modelData[1]
                checked: Config.options.island.activities[modelData[0]]
                onToggled: Config.options.island.activities[modelData[0]] = !checked
            }
        }
    }

}
