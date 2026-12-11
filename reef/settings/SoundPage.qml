import QtQuick
import qs.theme
import qs.services
import qs.components
import qs.modules.menus

// Settings → Sound: volume, outputs and inputs (the audio quick menu), the microphone (mute,
// each Bluetooth headset's headset mode, switching headsets for their mic), and Reef's
// own sounds (a master toggle, their volume, one switch per category; turning one on
// plays it once).
Column {
    id: root

    spacing: Tokens.settingsGap

    SettingsSection {
        width: parent.width
        AudioMenu {
            width: parent.width
            inSettings: true
        }
    }
    SettingsSection {
        width: parent.width
        title: "Microphone"
        SwitchRow {
            width: parent.width
            text: "Mute microphone"
            checked: Audio.micMuted
            onToggled: Audio.toggleMicMute()
        }
        // One per Bluetooth headset connected: music mode or headset mode (its mic on).
        Repeater {
            model: Audio.headsets
            SwitchRow {
                required property var modelData
                width: parent.width
                text: `Headset mode: ${Audio.outputName(modelData.node)}`
                description: "Turns the headset's microphone on; sound drops to call quality"
                checked: modelData.headset
                onToggled: {
                    if (checked)
                        Audio.restoreHeadset(modelData.device);
                    else
                        Audio.setHeadsetMode(modelData.device, true);
                }
            }
        }
        SwitchRow {
            width: parent.width
            text: "Switch headsets for their microphone"
            description: "Choosing a Bluetooth headset as the input turns on headset mode, and choosing another input turns it off"
            checked: Config.options.audio.headsetSwitch
            onToggled: Config.options.audio.headsetSwitch = !checked
        }
    }
    SettingsSection {
        width: parent.width
        title: "Sounds"
        SwitchRow {
            width: parent.width
            text: "Sounds"
            checked: root.sounds.enabled
            onToggled: Config.options.sounds.enabled = !checked
        }
        SliderRow {
            width: parent.width
            visible: root.sounds.enabled
            text: "Sound volume"
            icon: "volume_down"
            from: 0
            to: 100
            stepSize: 5
            value: Math.round(root.sounds.volume * 100)
            format: v => `${v}%`
            onMoved: v => Config.options.sounds.volume = v / 100
        }
        Repeater {
            model: root.sounds.enabled ? root.categories : []
            SwitchRow {
                required property var modelData
                width: parent.width
                text: modelData.label
                checked: root.sounds[modelData.key]
                onToggled: {
                    const on = !checked;
                    Config.options.sounds[modelData.key] = on;
                    if (on)
                        Sounds.play(modelData.sample);
                }
            }
        }
    }

    readonly property var sounds: Config.options.sounds
    readonly property var categories: [
        { key: "lock", label: "Lock and unlock", sample: "lock" },
        { key: "power", label: "Power actions", sample: "power" },
        { key: "island", label: "Island opens", sample: "island" },
        { key: "shelf", label: "Added to the Shelf", sample: "shelf" },
        { key: "coralListen", label: "Coral listening", sample: "listen" },
        { key: "coralReply", label: "Coral replied", sample: "reply" },
        { key: "notification", label: "Notifications", sample: "notification" },
        { key: "clicks", label: "Clicks", sample: "click-1" },
        { key: "typing", label: "Typing", sample: "keystroke-1" }
    ]
}
