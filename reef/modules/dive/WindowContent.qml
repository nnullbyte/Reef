import QtQuick
import Quickshell
import Quickshell.Hyprland
import qs.theme
import qs.services
import qs.components

// Dive's Pin a window card: any open window can float over the game (pinned on every
// workspace) at a chosen opacity; Unpin puts it back to normal.
Column {
    id: root
    width: parent?.width ?? 0
    spacing: Tokens.space2

    readonly property var windows: Hyprland.toplevels.values.filter(t => (t.lastIpcObject?.class ?? "") !== "" && t.lastIpcObject?.address !== undefined && (t.lastIpcObject.class !== Dive.gameId))
    Component.onCompleted: Hyprland.refreshToplevels()

    StyledText {
        visible: root.windows.length === 0
        style: "bodySm"
        color: Colors.on.surfaceVariant
        text: I18n.tr("No other windows are open")
    }

    Repeater {
        model: root.windows
        Column {
            id: win
            required property var modelData
            readonly property var info: modelData.lastIpcObject ?? ({})
            readonly property string address: String(info.address ?? "")
            readonly property bool pinned: info.pinned ?? false
            readonly property var entry: DesktopEntries.heuristicLookup(info.class ?? "")
            property real opacityValue: Dive.windowOpacity[address] ?? 1
            width: root.width
            spacing: Tokens.space1

            Row {
                width: parent.width
                spacing: Tokens.space2
                AppIcon {
                    anchors.verticalCenter: parent.verticalCenter
                    implicitSize: Tokens.diveAppIcon
                    source: Quickshell.iconPath(win.entry?.icon ?? (win.info.class ?? "").toLowerCase(), true)
                }
                StyledText {
                    anchors.verticalCenter: parent.verticalCenter
                    width: parent.width - Tokens.diveAppIcon - pin.width - parent.spacing * 2
                    elide: Text.ElideRight
                    style: "bodySm"
                    text: win.modelData.title || win.entry?.name || win.info.class
                }
                ToneButton {
                    id: pin
                    anchors.verticalCenter: parent.verticalCenter
                    height: Tokens.chipHeight
                    textStyle: "labelSm"
                    text: win.pinned ? I18n.tr("Unpin") : I18n.tr("Pin")
                    label: (win.pinned ? I18n.tr("Unpin ") : I18n.tr("Pin ")) + (win.modelData.title || win.info.class)
                    tone: win.pinned ? "primary" : "neutral"
                    onClicked: win.pinned ? Dive.unpinWindow(win.address) : Dive.pinWindow(win.address, win.opacityValue)
                }
            }
            SliderRow {
                visible: win.pinned
                width: parent.width
                text: I18n.tr("Opacity")
                icon: "opacity"
                from: 0.2
                to: 1
                stepSize: 0.05
                value: win.opacityValue
                format: v => Math.round(v * 100) + "%"
                onMoved: v => Dive.setWindowOpacity(win.address, v)
            }
        }
    }
}
