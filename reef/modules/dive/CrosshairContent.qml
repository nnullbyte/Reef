import QtQuick
import qs.theme
import qs.services
import qs.components

// Dive's Crosshair card: shape, color and size. The crosshair itself is drawn at the
// screen's center while the card is on, and stays after Dive closes when it's pinned.
Column {
    id: root
    width: parent?.width ?? 0
    spacing: Tokens.space3

    SegmentedButtons {
        width: parent.width
        label: "Crosshair shape"
        options: [{ value: "dot", label: "Dot" }, { value: "cross", label: "Cross" }, { value: "circle", label: "Circle" }, { value: "t", label: "T" }]
        current: Dive.crosshair.shape
        onSelected: v => Dive.setCrosshair({ shape: v })
    }
    Row {
        spacing: Tokens.space2
        Repeater {
            model: [["primary", "Accent", Colors.primary], ["white", "White", Colors.crosshairWhite], ["green", "Green", Colors.crosshairGreen], ["red", "Red", Colors.crosshairRed]]
            Rectangle {
                id: swatch
                required property var modelData
                readonly property bool on: Dive.crosshair.color === modelData[0]
                width: Tokens.appTool
                height: Tokens.appTool
                radius: Tokens.pill(width)
                color: modelData[2]
                border.width: on || activeFocus ? 3 : 1
                border.color: on || activeFocus ? Colors.on.surface : Colors.crosshairOutline
                activeFocusOnTab: true
                Accessible.role: Accessible.RadioButton
                Accessible.name: modelData[1]
                Accessible.checked: on
                Keys.onReturnPressed: Dive.setCrosshair({ color: modelData[0] })
                Keys.onSpacePressed: Dive.setCrosshair({ color: modelData[0] })
                Icon {
                    anchors.centerIn: parent
                    visible: swatch.on
                    name: "check"
                    size: Tokens.iconSm
                    color: Colors.crosshairOutline
                }
                MouseArea {
                    anchors.fill: parent
                    cursorShape: Qt.PointingHandCursor
                    onClicked: Dive.setCrosshair({ color: swatch.modelData[0] })
                }
            }
        }
    }
    SliderRow {
        width: parent.width
        text: "Size"
        icon: "filter_center_focus"
        from: 0.5
        to: 3
        stepSize: 0.25
        value: Dive.crosshair.scale
        format: v => Math.round(v * 100) + "%"
        onMoved: v => Dive.setCrosshair({ scale: v })
    }
}
