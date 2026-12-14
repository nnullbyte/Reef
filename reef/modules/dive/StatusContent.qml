import QtQuick
import Quickshell.Services.UPower
import qs.theme
import qs.services
import qs.components

// Dive's Status card: the clock, play time, and the battery of a controller and a headset
// (UPower), each a small label over its value.
Row {
    id: root
    width: parent?.width ?? 0
    spacing: Tokens.space5

    function level(d) {
        return Math.round(d.percentage > 1 ? d.percentage : d.percentage * 100) + "%";
    }
    readonly property var controller: UPower.devices.values.find(d => d.type === UPowerDeviceType.GamingInput) ?? null
    readonly property var headset: UPower.devices.values.find(d => d.type === UPowerDeviceType.Headset || d.type === UPowerDeviceType.Headphones) ?? null
    readonly property var items: [
        { label: I18n.tr("Clock"), icon: "", value: Time.time },
        { label: I18n.tr("Play time"), icon: "", value: Dive.playStart > 0 ? Dive.formatPlayed(Dive.now - Dive.playStart) : "–" },
        root.controller ? { label: I18n.tr("Controller"), icon: "stadia_controller", value: level(root.controller) } : null,
        root.headset ? { label: I18n.tr("Headset"), icon: "headphones", value: level(root.headset) } : null
    ].filter(i => i)

    Repeater {
        model: root.items
        Column {
            required property var modelData
            Accessible.role: Accessible.StaticText
            Accessible.name: modelData.label + " " + modelData.value
            StyledText {
                style: "labelMd"
                color: Colors.on.surfaceVariant
                text: parent.modelData.label
            }
            Row {
                spacing: Tokens.space1
                Icon {
                    anchors.verticalCenter: parent.verticalCenter
                    visible: name !== ""
                    name: parent.parent.modelData.icon
                    size: Tokens.iconMd
                }
                StyledText {
                    anchors.verticalCenter: parent.verticalCenter
                    style: "titleMd"
                    text: parent.parent.modelData.value
                }
            }
        }
    }
}
