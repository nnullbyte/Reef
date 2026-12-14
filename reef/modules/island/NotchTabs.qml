import QtQuick
import qs.theme
import qs.services
import qs.components

// The expanded Notch's header (Island style → Notch): the Island's tabs as a row of pills
// along its top, in the notch's own line, instead of the circles beside the Island. The
// current tab is a pill on island-container-high with its icon (filled, in the accent) and
// its name; the others are icon circles that grow into pills while pointed at. At the far
// end, a gear opens Settings → Bar & Island.
Item {
    id: root

    implicitHeight: Tokens.notchTabHeight

    Row {
        id: row
        height: parent.height
        spacing: Tokens.space1

        Repeater {
            model: IslandState.tabs

            Item {
                id: tab
                required property var modelData
                readonly property bool current: IslandState.tab === modelData.id
                readonly property bool named: current || mouse.containsMouse || activeFocus

                // Icon circle, plus the name while it's named.
                readonly property real openWidth: Tokens.notchTabHeight + (named ? label.implicitWidth + Tokens.space3 : 0)
                Spring {
                    id: widthSpring
                    spec: Motion.spatialDefault
                    target: tab.openWidth
                }
                width: widthSpring.value
                height: Tokens.notchTabHeight

                activeFocusOnTab: true
                Accessible.role: Accessible.PageTab
                Accessible.name: modelData.label
                Accessible.selected: current
                Keys.onReturnPressed: IslandState.open(modelData.id)
                Keys.onSpacePressed: IslandState.open(modelData.id)

                Rectangle {
                    anchors.fill: parent
                    radius: Tokens.pill(height)
                    color: bg.value
                    border.width: tab.activeFocus ? 2 : 0
                    border.color: Colors.islandAccent
                    ColorSpring {
                        id: bg
                        spec: Motion.effectsFast
                        target: tab.current ? Colors.islandContainerHigh : mouse.containsMouse ? Colors.islandContainer : Qt.alpha(Colors.islandContainer, 0)
                    }
                }

                Item {
                    anchors.fill: parent
                    clip: true

                    Icon {
                        x: (Tokens.notchTabHeight - width) / 2
                        anchors.verticalCenter: parent.verticalCenter
                        visible: tab.modelData.icon !== ""
                        name: tab.modelData.icon
                        size: Tokens.iconSm
                        filled: tab.current
                        color: tab.current ? Colors.islandAccent : Colors.on.islandVariant
                    }
                    // Coral's glyph is a ring.
                    Rectangle {
                        x: (Tokens.notchTabHeight - width) / 2
                        anchors.verticalCenter: parent.verticalCenter
                        visible: tab.modelData.icon === ""
                        width: Tokens.coralRing
                        height: Tokens.coralRing
                        radius: Tokens.pill(width)
                        color: "transparent"
                        border.width: Tokens.spaceHalf
                        border.color: tab.current ? Colors.islandAccent : Colors.on.islandVariant
                    }
                    StyledText {
                        id: label
                        x: Tokens.notchTabHeight - Tokens.space1
                        anchors.verticalCenter: parent.verticalCenter
                        style: "chipLabel"
                        color: tab.current ? Colors.on.island : Colors.on.islandVariant
                        text: tab.modelData.label
                        opacity: tab.named ? 1 : 0
                        Behavior on opacity { MotionAnimation { spec: Motion.effectsFast } }
                    }
                }

                MouseArea {
                    id: mouse
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: IslandState.open(tab.modelData.id)
                }
            }
        }
    }

    IslandButton {
        anchors.right: parent.right
        anchors.verticalCenter: parent.verticalCenter
        width: Tokens.notchTabHeight
        height: Tokens.notchTabHeight
        color: "transparent"
        icon: "settings"
        iconSize: Tokens.iconSm
        filled: false
        contentColor: Colors.on.islandVariant
        label: I18n.tr("Bar and Island settings")
        onClicked: {
            IslandState.close();
            Actions.openSettings("island");
        }
    }
}
