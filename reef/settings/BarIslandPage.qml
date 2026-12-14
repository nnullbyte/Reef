import QtQuick
import Quickshell
import Quickshell.Hyprland
import qs.theme
import qs.services
import qs.components
import qs.modules
import qs.modules.bar
import qs.modules.controlcenter

// Settings → Bars: the bars along the screen's edges (pick one, add one, its card), their
// cays and the Now Playing cay's sources.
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
        title: "Bars"
        // The components (BarLayout): pick one to edit it and its cays; add more from a preset.
        Column {
            width: parent.width
            spacing: Tokens.space2
            SegmentedButtons {
                width: parent.width
                label: "Bar to edit"
                options: BarLayout.ids.map(id => ({ value: id, label: BarLayout.nameOf(id) }))
                current: BarCays.targetId
                onSelected: v => BarCays.target = v
            }
            Flow {
                width: parent.width
                spacing: Tokens.space2
                Repeater {
                    model: BarLayout.presetOrder
                    PickChip {
                        required property string modelData
                        text: "Add " + BarLayout.presets[modelData].name
                        icon: "add"
                        onToggled: BarCays.target = BarLayout.add(modelData, "", "", Monitors.focused)
                    }
                }
            }
        }
        BarComponentCard {
            width: parent.width
            compId: BarCays.targetId
            screen: Monitors.focused
        }
        Column {
            width: parent.width
            spacing: Tokens.space3
            StyledText {
                style: "rowLabel"
                text: "Cays"
            }
            Flickable {
                width: parent.width
                height: order.implicitHeight + Tokens.spaceHalf * 2
                contentWidth: order.implicitWidth
                contentHeight: height
                clip: true
                flickableDirection: Flickable.HorizontalFlick
                boundsBehavior: Flickable.StopAtBounds
                CayOrder {
                    id: order
                    y: Tokens.spaceHalf
                    chipColor: Colors.surfaceContainerHighest
                    trayColor: Colors.surfaceContainerHigh
                    vertical: ["left", "right"].includes(BarLayout.component(Monitors.focused, BarCays.targetId)?.edge ?? "bottom")
                }
            }
            CayPicker {
                id: picker
                width: parent.width
                pillColor: Colors.surfaceContainerHighest
            }
        }
        SwitchRow {
            width: parent.width
            text: "List special workspaces"
            description: "While one is shown, the workspace numbers blur behind the special workspaces and their apps."
            checked: root.bar.specialWorkspaces
            onToggled: Config.options.bar.specialWorkspaces = !checked
        }
        SwitchRow {
            width: parent.width
            text: "Bluetooth in the Status cay"
            checked: root.bar.statusBluetooth
            onToggled: Config.options.bar.statusBluetooth = !checked
        }
        SwitchRow {
            width: parent.width
            text: "Status menus on hover"
            description: "Off: click a Status item to open its menu."
            checked: root.bar.statusMenusOnHover
            onToggled: Config.options.bar.statusMenusOnHover = !checked
        }
        SwitchRow {
            width: parent.width
            text: "Panels push the bar"
            // Kept as set, but off while a bar has no room to move aside (not dimmed, so the
            // warning keeps its contrast; toggling waits until there's room).
            description: BarCays.pushBlocked ? "Not enough room on the bar." : ""
            descriptionColor: Colors.error
            checked: root.bar.panelsPushBar && !BarCays.pushBlocked
            onToggled: if (!BarCays.pushBlocked) Config.options.bar.panelsPushBar = !checked
        }
        SliderRow {
            width: parent.width
            text: "Workspaces"
            icon: "grid_view"
            from: 1
            to: 10
            stepSize: 1
            value: root.bar.workspaceCount
            onMoved: v => Config.options.bar.workspaceCount = v
        }
        Column {
            width: parent.width
            spacing: Tokens.space2
            StyledText {
                style: "rowLabel"
                text: "Clock format"
            }
            SegmentedButtons {
                width: parent.width
                label: "Clock format"
                options: [{ value: "hh:mm", label: "24-hour" }, { value: "h:mm AP", label: "12-hour" }]
                current: root.bar.clockFormat
                onSelected: v => Config.options.bar.clockFormat = v
            }
        }
    }

    SettingsSection {
        width: parent.width
        title: "Cays"
        Column {
            width: parent.width
            spacing: Tokens.space2
            StyledText {
                style: "rowLabel"
                text: "Clock cay shows"
            }
            SegmentedButtons {
                width: parent.width
                label: "Clock cay shows"
                options: [{ value: "time", label: "Time" }, { value: "date", label: "Date" }, { value: "both", label: "Both" }]
                current: root.bar.clockShow
                onSelected: v => Config.options.bar.clockShow = v
            }
        }
        SwitchRow {
            width: parent.width
            text: "Window title in the Window cay"
            description: "Off: only the app's name."
            checked: root.bar.helmSecondary
            onToggled: Config.options.bar.helmSecondary = !checked
        }
        SwitchRow {
            width: parent.width
            text: "Magnify apps on hover"
            description: "In the Apps cay: the app under the pointer grows, and its neighbours a little."
            checked: root.bar.dockMagnify
            onToggled: Config.options.bar.dockMagnify = !checked
        }
        SwitchRow {
            width: parent.width
            text: "Charge beside the battery"
            description: "In the Battery cay."
            checked: root.bar.batteryPercent
            onToggled: Config.options.bar.batteryPercent = !checked
        }
        Column {
            width: parent.width
            spacing: Tokens.space2
            StyledText {
                style: "rowLabel"
                text: "Date format"
            }
            SegmentedButtons {
                width: parent.width
                label: "Date format"
                options: [{ value: "ddd d MMM", label: Qt.formatDate(Time.now, "ddd d MMM") }, { value: "d MMM", label: Qt.formatDate(Time.now, "d MMM") },
                    { value: "dddd d MMMM", label: Qt.formatDate(Time.now, "dddd d MMMM") }, { value: "dd/MM", label: Qt.formatDate(Time.now, "dd/MM") }]
                current: root.bar.dateFormat
                onSelected: v => Config.options.bar.dateFormat = v
            }
        }
        SliderRow {
            width: parent.width
            text: "Apps shown in the Tray"
            icon: "apps"
            from: 1
            to: 8
            stepSize: 1
            value: root.bar.flotsamVisible
            onMoved: v => Config.options.bar.flotsamVisible = v
        }
        Column {
            width: parent.width
            spacing: Tokens.space2
            StyledText {
                style: "rowLabel"
                text: "System Monitor shows"
            }
            Flow {
                width: parent.width
                spacing: Tokens.space2
                Repeater {
                    model: [["cpu", "CPU", "memory"], ["memory", "Memory", "memory_alt"], ["gpu", "GPU", "developer_board"], ["temperature", "Temperature", "thermostat"]]
                    PickChip {
                        required property var modelData
                        text: modelData[1]
                        icon: modelData[2]
                        on: root.bar.sonarMetrics.includes(modelData[0])
                        canTurnOn: root.bar.sonarMetrics.length < 4
                        onToggled: {
                            const l = root.toggleIn(root.bar.sonarMetrics, modelData[0], 4);
                            if (l.length > 0)
                                Config.options.bar.sonarMetrics = l;
                        }
                    }
                }
            }
        }
        Column {
            width: parent.width
            spacing: Tokens.space2
            StyledText {
                style: "rowLabel"
                text: "Toggles (up to five)"
            }
            Flow {
                width: parent.width
                spacing: Tokens.space2
                Repeater {
                    model: QuickTiles.all.filter(t => QuickTiles.available(t))
                    PickChip {
                        required property string modelData
                        text: QuickTiles.label(modelData)
                        icon: QuickTiles.icon(modelData)
                        on: root.bar.lagoonTiles.includes(modelData)
                        canTurnOn: root.bar.lagoonTiles.length < 5
                        onToggled: {
                            const l = root.toggleIn(root.bar.lagoonTiles, modelData, 5);
                            if (l.length > 0)
                                Config.options.bar.lagoonTiles = l;
                        }
                    }
                }
            }
        }
    }

    SettingsSection {
        width: parent.width
        title: "Now Playing"
        SwitchRow {
            width: parent.width
            text: "Media"
            checked: root.bar.spotlight.media
            onToggled: Config.options.bar.spotlight.media = !checked
        }
        SwitchRow {
            width: parent.width
            text: "Timer and stopwatch"
            checked: root.bar.spotlight.timers
            onToggled: Config.options.bar.spotlight.timers = !checked
        }
        SwitchRow {
            width: parent.width
            text: "Today's next event"
            checked: root.bar.spotlight.events
            onToggled: Config.options.bar.spotlight.events = !checked
        }
        Column {
            width: parent.width
            spacing: Tokens.space2
            StyledText {
                style: "rowLabel"
                text: "When nothing else is on"
            }
            SegmentedButtons {
                width: parent.width
                label: "When nothing else is on"
                options: [{ value: "weather", label: "Weather" }, { value: "system", label: "System" }, { value: "none", label: "Nothing" }]
                current: root.bar.spotlight.fallback
                onSelected: v => Config.options.bar.spotlight.fallback = v
            }
        }
        Column {
            width: parent.width
            spacing: Tokens.space2
            visible: root.bar.spotlight.fallback === "system"
            StyledText {
                style: "rowLabel"
                text: "System shows"
            }
            SegmentedButtons {
                width: parent.width
                label: "System shows"
                options: [{ value: "usage", label: "Usage" }, { value: "temperature", label: "Temperature" }]
                current: root.bar.spotlight.system
                onSelected: v => Config.options.bar.spotlight.system = v
            }
        }
    }





}
