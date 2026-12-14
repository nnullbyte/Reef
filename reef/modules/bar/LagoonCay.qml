import QtQuick
import qs.theme
import qs.services
import qs.components
import qs.modules
import qs.modules.controlcenter

// Lagoon cay (parts/Cays-New → Lagoon): 3 to 5 of the control center's quick toggles
// (bar.lagoonTiles), as cay-button toggles: on, a primary-container circle; off, a squircle
// that only shows on hover; switching morphs one into the other (spatial-fast), as the tiles
// do. Click toggles; right-click opens the tile's menu where it has one (Wi-Fi, Bluetooth).
// The tiles' looks and actions are QuickTiles', so they always match the control center's.
// On a side edge they stack.
Cay {
    id: root

    required property string screenName

    readonly property var tiles: Array.from(Config.options.bar.lagoonTiles).filter(t => QuickTiles.all.includes(t) && QuickTiles.available(t)).slice(0, 5)

    empty: tiles.length === 0
    leftPadding: vertical ? Tokens.cayPaddingTight : Tokens.space1
    rightPadding: vertical ? Tokens.cayPaddingTight : Tokens.space1

    Accessible.role: Accessible.ToolBar
    Accessible.name: I18n.tr("Quick toggles")

    Grid {
        x: root.vertical ? (parent.width - width) / 2 : 0
        y: root.vertical ? 0 : (parent.height - height) / 2
        columns: root.vertical ? 1 : 99
        spacing: Tokens.spaceHalf

        Repeater {
            model: root.tiles

            Item {
                id: toggle
                required property string modelData
                readonly property bool on: QuickTiles.checked(modelData)
                width: Tokens.cayButton
                height: Tokens.cayButton

                activeFocusOnTab: true
                Accessible.role: Accessible.CheckBox
                Accessible.name: QuickTiles.label(modelData)
                Accessible.checkable: true
                Accessible.checked: on
                Keys.onReturnPressed: QuickTiles.toggle(modelData)
                Keys.onSpacePressed: QuickTiles.toggle(modelData)
                Keys.onMenuPressed: QuickTiles.openMenu(modelData)

                ColorSpring {
                    id: fill
                    spec: Motion.effectsFast
                    target: toggle.on ? Colors.primaryContainer
                        : mouse.containsMouse ? Colors.surfaceContainerHighest : Qt.alpha(Colors.surfaceContainerHighest, 0)
                }
                Spring {
                    id: corner
                    spec: Motion.spatialFast
                    target: mouse.pressed ? Tokens.radiusSm : toggle.on ? Tokens.pill(toggle.height) : Tokens.radiusMd
                }
                Rectangle {
                    anchors.fill: parent
                    radius: Math.min(corner.value, height / 2)
                    color: fill.value
                    border.width: toggle.activeFocus ? 2 : 0
                    border.color: Colors.primary
                }
                Icon {
                    anchors.centerIn: parent
                    name: QuickTiles.icon(toggle.modelData)
                    filled: toggle.on
                    size: Tokens.iconMd
                    color: toggle.on ? Colors.on.primaryContainer : Colors.on.surfaceVariant
                }
                MouseArea {
                    id: mouse
                    anchors.fill: parent
                    hoverEnabled: true
                    acceptedButtons: Qt.LeftButton | Qt.RightButton
                    cursorShape: Qt.PointingHandCursor
                    onClicked: event => event.button === Qt.RightButton ? QuickTiles.openMenu(toggle.modelData) : QuickTiles.toggle(toggle.modelData)
                }
            }
        }
    }
}
