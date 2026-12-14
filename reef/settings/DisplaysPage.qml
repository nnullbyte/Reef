import QtQuick
import Quickshell
import qs.theme
import qs.services
import qs.components

// Settings → Displays: per monitor (turned-off ones too), whether it's in use, which of
// Reef's surfaces it gets and where its bar sits; then Night light.
Column {
    id: root

    spacing: Tokens.settingsGap

    Component.onCompleted: Displays.refresh()

    Repeater {
        // Every output, the turned-off ones too (until Hyprland has answered, the screens
        // Quickshell knows).
        model: Displays.outputs.length > 0 ? Displays.outputs : Quickshell.screens.map(s => ({ name: s.name, model: s.model, width: s.width, height: s.height, disabled: false }))

        SettingsSection {
            id: screenSection
            required property var modelData
            readonly property string name: modelData.name
            readonly property var m: Config.monitor(name)
            readonly property bool inUse: !modelData.disabled && !m.disabled

            width: root.width
            title: [modelData.name, modelData.model, `${modelData.width} × ${modelData.height}`].filter(s => s).join(" · ")

            SwitchRow {
                width: parent.width
                text: "Use this display"
                description: !screenSection.inUse ? "Off: nothing is shown on it."
                    : !Displays.canDisable(screenSection.name) ? "The only display in use." : ""
                enabled: !screenSection.inUse || Displays.canDisable(screenSection.name)
                checked: screenSection.inUse
                onToggled: Displays.setEnabled(screenSection.name, !checked)
            }
            SwitchRow {
                width: parent.width
                visible: screenSection.inUse
                text: "Bar"
                checked: screenSection.m.showBar
                onToggled: Config.setMonitor(screenSection.name, "showBar", !checked)
            }
            Column {
                width: parent.width
                spacing: Tokens.space2
                visible: screenSection.inUse && screenSection.m.showBar
                StyledText {
                    style: "rowLabel"
                    text: "Bar position"
                }
                SegmentedButtons {
                    width: parent.width
                    label: "Bar position"
                    options: [{ value: "bottom", label: "Bottom" }, { value: "top", label: "Top" }, { value: "left", label: "Left" }, { value: "right", label: "Right" }]
                    // The main bar's edge on this monitor.
                    current: BarLayout.firstEdge(screenSection.name)
                    onSelected: v => { if (BarLayout.main) BarLayout.setEdgeOn(BarLayout.main.id, screenSection.name, v); }
                }
            }
            SwitchRow {
                width: parent.width
                visible: screenSection.inUse && Config.options.island.enabled
                text: "Island"
                checked: screenSection.m.showIsland
                onToggled: Config.setMonitor(screenSection.name, "showIsland", !checked)
            }
            Column {
                width: parent.width
                spacing: Tokens.space2
                visible: screenSection.inUse && screenSection.m.showIsland
                StyledText {
                    style: "rowLabel"
                    text: "Island style"
                }
                SegmentedButtons {
                    width: parent.width
                    label: "Island style"
                    options: [{ value: "island", label: "Island" }, { value: "notch", label: "Notch" }]
                    current: screenSection.m.islandStyle
                    onSelected: v => Config.setMonitor(screenSection.name, "islandStyle", v)
                }
            }
            Column {
                width: parent.width
                spacing: Tokens.space2
                visible: screenSection.inUse && screenSection.m.showIsland
                StyledText {
                    style: "rowLabel"
                    text: "Island position"
                }
                SegmentedButtons {
                    width: parent.width
                    label: "Island position"
                    options: [{ value: "left", label: "Left" }, { value: "center", label: "Center" }, { value: "right", label: "Right" }]
                    current: screenSection.m.islandPosition
                    onSelected: v => Config.setMonitor(screenSection.name, "islandPosition", v)
                }
            }
            SwitchRow {
                width: parent.width
                visible: screenSection.inUse
                text: "Home widgets"
                checked: screenSection.m.showWidgets
                onToggled: Config.setMonitor(screenSection.name, "showWidgets", !checked)
            }
            SwitchRow {
                width: parent.width
                visible: screenSection.inUse && screenSection.m.showBar
                text: "Visualizer under the bar"
                checked: screenSection.m.barVisualizer
                onToggled: Config.setMonitor(screenSection.name, "barVisualizer", !checked)
            }
            SwitchRow {
                width: parent.width
                visible: screenSection.inUse
                text: "Rounded screen corners"
                checked: screenSection.m.showCorners
                onToggled: Config.setMonitor(screenSection.name, "showCorners", !checked)
            }
        }
    }

    SettingsSection {
        width: parent.width
        title: "Night light"
        SwitchRow {
            width: parent.width
            text: "Night light"
            checked: NightLight.enabled
            onToggled: NightLight.toggle()
        }
        SliderRow {
            width: parent.width
            text: "Warmth"
            icon: "nightlight"
            // Warmer is lower kelvin: the slider runs from cool to warm.
            from: -6500
            to: -2500
            stepSize: 100
            value: -Config.options.nightLight.temperature
            format: v => `${-v} K`
            onMoved: v => Config.options.nightLight.temperature = -v
        }
    }
}
