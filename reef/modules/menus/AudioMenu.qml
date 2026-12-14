import QtQuick
import Quickshell
import qs.theme
import qs.services
import qs.components
import qs.modules

// Audio quick menu: volume, outputs and microphones (the current ones on
// primary-container), Sound settings. A Bluetooth headset's microphone reads "Headset mode"
// while choosing it would switch the headset over (Audio.setInput).
Column {
    id: root

    // Inside Settings → Sound the button opens the mixer instead of Settings.
    property bool inSettings: false
    // Stretches a taller menu (minHeight) so the button sits at its bottom.
    property real minHeight: 0
    readonly property real natural: {
        let h = 0, n = 0;
        for (const c of children)
            if (c !== stretch && c.visible) {
                h += c.height;
                n++;
            }
        return h + Math.max(0, n - 1) * spacing;
    }

    width: Tokens.menuWifiWidth - Tokens.space4 * 2
    spacing: Tokens.space2_5

    StyledText {
        style: "cardTitle"
        text: I18n.tr("Sound")
    }

    ExpressiveSlider {
        width: parent.width
        icon: Audio.icon
        label: I18n.tr("Volume")
        value: Audio.muted ? 0 : Audio.volume
        onMoved: v => Audio.setVolume(v)
    }

    StyledText {
        style: "labelMd"
        color: Colors.on.surfaceVariant
        text: I18n.tr("Output")
    }

    Column {
        width: parent.width
        spacing: Tokens.spaceHalf

        Repeater {
            model: Audio.outputs
            ListRow {
                required property var modelData
                width: root.width
                icon: Audio.outputName(modelData).toLowerCase().includes("hdmi") || Audio.outputName(modelData).toLowerCase().includes("displayport") ? "tv"
                    : modelData.properties?.["device.api"] === "bluez5" ? "headphones" : "speaker"
                title: Audio.outputName(modelData)
                selected: Audio.sink === modelData
                trailingIcon: selected ? "check" : ""
                onClicked: Audio.setOutput(modelData)
            }
        }
    }

    StyledText {
        visible: Audio.inputs.length + Audio.silentHeadsets.length > 0
        style: "labelMd"
        color: Colors.on.surfaceVariant
        text: I18n.tr("Input")
    }

    Column {
        width: parent.width
        spacing: Tokens.spaceHalf

        Repeater {
            model: Audio.inputs
            ListRow {
                required property var modelData
                readonly property bool bt: Audio.isBluetooth(modelData)
                width: root.width
                icon: bt ? "headset_mic" : "mic"
                title: Audio.outputName(modelData)
                subtitle: bt ? (Audio.inHeadsetMode(Audio.deviceOf(modelData)) ? I18n.tr("Headset mode") : I18n.tr("Switches to headset mode")) : ""
                selected: Audio.source === modelData
                trailingIcon: selected ? "check" : ""
                onClicked: Audio.setInput(modelData)
            }
        }
        // Headsets whose mic isn't listed while they play music.
        Repeater {
            model: Audio.silentHeadsets
            ListRow {
                required property var modelData
                width: root.width
                icon: "headset_mic"
                title: Audio.outputName(modelData.node)
                subtitle: I18n.tr("Switches to headset mode")
                onClicked: Audio.useHeadsetMic(modelData.device)
            }
        }
    }

    Item {
        id: stretch
        width: 1
        height: Math.max(0, root.minHeight - root.natural - root.spacing)
        visible: height > 0
    }

    MenuButton {
        width: parent.width
        text: root.inSettings ? I18n.tr("Volume mixer") : I18n.tr("Sound settings")
        onClicked: {
            // Act first: closing unloads this menu, and its handler with it.
            if (root.inSettings)
                Quickshell.execDetached(["pavucontrol"]);
            else
                Actions.openSettings("sound");
            PanelState.closeAll();
        }
    }
}
