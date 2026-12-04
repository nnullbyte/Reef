import QtQuick
import Quickshell
import qs.theme
import qs.services
import qs.components
import qs.modules

// Audio output quick menu: volume, outputs (the current one on primary-container),
// Sound settings.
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
        text: "Sound"
    }

    ExpressiveSlider {
        width: parent.width
        icon: Audio.icon
        label: "Volume"
        value: Audio.muted ? 0 : Audio.volume
        onMoved: v => Audio.setVolume(v)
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

    Item {
        id: stretch
        width: 1
        height: Math.max(0, root.minHeight - root.natural - root.spacing)
        visible: height > 0
    }

    MenuButton {
        width: parent.width
        text: root.inSettings ? "Volume mixer" : "Sound settings"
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
