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
                text: I18n.tr("Use this display")
                description: !screenSection.inUse ? I18n.tr("Off: nothing is shown on it.")
                    : !Displays.canDisable(screenSection.name) ? I18n.tr("The only display in use.") : ""
                enabled: !screenSection.inUse || Displays.canDisable(screenSection.name)
                checked: screenSection.inUse
                onToggled: Displays.setEnabled(screenSection.name, !checked)
            }
            SwitchRow {
                width: parent.width
                visible: screenSection.inUse
                text: I18n.tr("Bar")
                checked: screenSection.m.showBar
                onToggled: Config.setMonitor(screenSection.name, "showBar", !checked)
            }
            Column {
                width: parent.width
                spacing: Tokens.space2
                visible: screenSection.inUse && screenSection.m.showBar
                StyledText {
                    style: "rowLabel"
                    text: I18n.tr("Bar position")
                }
                SegmentedButtons {
                    width: parent.width
                    label: I18n.tr("Bar position")
                    options: [{ value: "bottom", label: I18n.tr("Bottom") }, { value: "top", label: I18n.tr("Top") }, { value: "left", label: I18n.tr("Left") }, { value: "right", label: I18n.tr("Right") }]
                    // The main bar's edge on this monitor.
                    current: BarLayout.firstEdge(screenSection.name)
                    onSelected: v => { if (BarLayout.main) BarLayout.setEdgeOn(BarLayout.main.id, screenSection.name, v); }
                }
            }
            SwitchRow {
                width: parent.width
                visible: screenSection.inUse && Config.options.island.enabled
                text: I18n.tr("Island")
                checked: screenSection.m.showIsland
                onToggled: Config.setMonitor(screenSection.name, "showIsland", !checked)
            }
            Column {
                width: parent.width
                spacing: Tokens.space2
                visible: screenSection.inUse && screenSection.m.showIsland
                StyledText {
                    style: "rowLabel"
                    text: I18n.tr("Island style")
                }
                SegmentedButtons {
                    width: parent.width
                    label: I18n.tr("Island style")
                    options: [{ value: "island", label: I18n.tr("Island") }, { value: "notch", label: I18n.tr("Notch") }]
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
                    text: I18n.tr("Island position")
                }
                SegmentedButtons {
                    width: parent.width
                    label: I18n.tr("Island position")
                    options: [{ value: "left", label: I18n.tr("Left") }, { value: "center", label: I18n.tr("Center") }, { value: "right", label: I18n.tr("Right") }]
                    current: screenSection.m.islandPosition
                    onSelected: v => Config.setMonitor(screenSection.name, "islandPosition", v)
                }
            }
            SwitchRow {
                width: parent.width
                visible: screenSection.inUse
                text: I18n.tr("Home widgets")
                checked: screenSection.m.showWidgets
                onToggled: Config.setMonitor(screenSection.name, "showWidgets", !checked)
            }
            SwitchRow {
                width: parent.width
                visible: screenSection.inUse && screenSection.m.showBar
                text: I18n.tr("Visualizer under the bar")
                checked: screenSection.m.barVisualizer
                onToggled: Config.setMonitor(screenSection.name, "barVisualizer", !checked)
            }
            SwitchRow {
                width: parent.width
                visible: screenSection.inUse
                text: I18n.tr("Rounded screen corners")
                checked: screenSection.m.showCorners
                onToggled: Config.setMonitor(screenSection.name, "showCorners", !checked)
            }
        }
    }

    SettingsSection {
        width: parent.width
        title: I18n.tr("Night light")
        SwitchRow {
            width: parent.width
            text: I18n.tr("Night light")
            checked: NightLight.enabled
            onToggled: NightLight.toggle()
        }
        SliderRow {
            width: parent.width
            text: I18n.tr("Warmth")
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
