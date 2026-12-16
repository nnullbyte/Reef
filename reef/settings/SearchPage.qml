import QtQuick
import Quickshell
import Quickshell.Hyprland
import qs.theme
import qs.services
import qs.components
import qs.modules
import qs.modules.bar
import qs.modules.controlcenter

// Settings → Search & tools: clipboard history, what search finds and runs, and focus sessions.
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
        title: I18n.tr("Tools")
        SliderRow {
            width: parent.width
            text: I18n.tr("Clipboard history")
            icon: "content_paste"
            from: 50
            to: 1000
            stepSize: 50
            value: Config.options.clipboard.limit
            format: v => I18n.trn("%1 item", "%1 items", v)
            onMoved: v => Config.options.clipboard.limit = v
        }
        Column {
            width: parent.width
            spacing: Tokens.space2
            StyledText {
                style: "rowLabel"
                text: I18n.tr("Search position")
            }
            SegmentedButtons {
                width: parent.width
                label: I18n.tr("Search position")
                options: [{ value: "navigator", label: I18n.tr("From the bar") }, { value: "center", label: I18n.tr("Center") }]
                current: Config.options.search.position
                onSelected: v => Config.options.search.position = v
            }
        }
        SwitchRow {
            width: parent.width
            text: I18n.tr("Search files")
            description: I18n.tr("Search looks for files in your home folder.")
            checked: Config.options.search.files
            onToggled: Config.options.search.files = !checked
        }
        SwitchRow {
            width: parent.width
            text: I18n.tr("Calculator in search")
            description: I18n.tr("Math is worked out as you type; start with = for units and functions (qalc).")
            checked: Config.options.search.calculator
            onToggled: Config.options.search.calculator = !checked
        }
        SwitchRow {
            width: parent.width
            text: I18n.tr("Run commands from search")
            description: I18n.tr("Start with > to run a command.")
            checked: Config.options.search.run
            onToggled: Config.options.search.run = !checked
        }
        SwitchRow {
            width: parent.width
            text: I18n.tr("Commands in search")
            description: I18n.tr("Matching commands appear with every search; / lists them all.")
            checked: Config.options.search.commands
            onToggled: Config.options.search.commands = !checked
        }
        SliderRow {
            width: parent.width
            text: I18n.tr("Focus session")
            icon: "self_improvement"
            from: 5
            to: 90
            stepSize: 5
            value: Config.options.focus.focusMinutes
            format: v => I18n.tr("%1 min", v)
            onMoved: v => Config.options.focus.focusMinutes = v
        }
        SliderRow {
            width: parent.width
            text: I18n.tr("Break")
            icon: "coffee"
            from: 1
            to: 30
            stepSize: 1
            value: Config.options.focus.breakMinutes
            format: v => I18n.tr("%1 min", v)
            onMoved: v => Config.options.focus.breakMinutes = v
        }
    }
}
