import QtQuick
import qs.theme
import qs.services

// An M3 Expressive connected button group (screens/Settings: Colorfulness, Theme).
// Equal widths, space-half apart. The ends are rounded fully on the outside and radius-sm
// inside; the selected one becomes a full primary pill with a check (spatial-fast for the
// shape, effects-default for the color). Left/Right move the selection. When the labels
// don't fit side by side they wrap into rows of equal buttons (each row its own group,
// space-half apart), never squeezing a label.
//
//   SegmentedButtons { options: [{ value: "auto", label: "Auto" }, …]; current: …; onSelected: v => … }
Item {
    id: root

    property var options: []                  // [{ value, label }]
    property string current: ""
    property string label: ""                 // for screen readers
    signal selected(string value)

    readonly property real spacing: Tokens.spaceHalf
    // The widest label, as the selected (emphasized, with its check) one draws it.
    readonly property real labelWidth: {
        let w = 0;
        for (let i = 0; i < measure.count; i++)
            w = Math.max(w, measure.itemAt(i)?.implicitWidth ?? 0);
        return w;
    }
    // Room a label needs: wrapping happens only when the labels themselves don't fit; the
    // selected one's check shows only where there's room for it too.
    readonly property real need: labelWidth + Tokens.space2 * 2
    readonly property bool roomForCheck: cell >= labelWidth + Tokens.iconXs + Tokens.cayPaddingTight + Tokens.space2 * 2
    readonly property int count: options.length
    readonly property int columns: Math.max(1, Math.min(count, Math.floor((width + spacing) / Math.max(1, need + spacing))))
    readonly property int rows: Math.ceil(count / columns)
    readonly property real cell: (width - spacing * (columns - 1)) / columns

    implicitWidth: count * (need + Tokens.iconXs) + spacing * Math.max(0, count - 1)
    implicitHeight: rows * Tokens.settingsSegmentHeight + (rows - 1) * spacing

    Repeater {
        id: measure
        model: root.options
        StyledText {
            required property var modelData
            visible: false
            style: "segmentLabelEmphasized"
            text: modelData.label
        }
    }

    Accessible.role: Accessible.Grouping
    Accessible.name: label

    Repeater {
        model: root.options

        Item {
            id: seg
            required property var modelData
            required property int index
            readonly property bool on: modelData.value === root.current
            readonly property int column: index % root.columns
            readonly property bool first: column === 0
            readonly property bool last: column === root.columns - 1 || index === root.count - 1

            x: column * (root.cell + root.spacing)
            y: Math.floor(index / root.columns) * (Tokens.settingsSegmentHeight + root.spacing)
            width: root.cell
            height: Tokens.settingsSegmentHeight

            activeFocusOnTab: true
            Accessible.role: Accessible.RadioButton
            Accessible.name: modelData.label
            Accessible.checked: on
            Keys.onReturnPressed: root.selected(modelData.value)
            Keys.onSpacePressed: root.selected(modelData.value)
            Keys.onLeftPressed: root.selected(root.options[Math.max(0, index - 1)].value)
            Keys.onRightPressed: root.selected(root.options[Math.min(root.options.length - 1, index + 1)].value)

            readonly property real full: Tokens.pill(height)
            readonly property real inner: segMouse.pressed ? Tokens.radiusXs : Tokens.radiusSm
            Spring { id: rl; spec: Motion.spatialFast; target: seg.on || seg.first ? seg.full : seg.inner }
            Spring { id: rr; spec: Motion.spatialFast; target: seg.on || seg.last ? seg.full : seg.inner }
            ColorSpring { id: fill; target: seg.on ? Colors.primary : Colors.surfaceContainerHighest }

            Rectangle {
                anchors.fill: parent
                color: fill.value
                topLeftRadius: rl.value
                bottomLeftRadius: rl.value
                topRightRadius: rr.value
                bottomRightRadius: rr.value
                border.width: seg.activeFocus ? 2 : 0
                border.color: seg.on ? Colors.on.surface : Colors.primary

                Rectangle {
                    anchors.fill: parent
                    topLeftRadius: parent.topLeftRadius
                    bottomLeftRadius: parent.bottomLeftRadius
                    topRightRadius: parent.topRightRadius
                    bottomRightRadius: parent.bottomRightRadius
                    color: seg.on ? Colors.on.primary : Colors.on.surface
                    opacity: segMouse.pressed ? Tokens.statePressedOpacity : segMouse.containsMouse ? Tokens.stateHoverOpacity : 0
                }
            }

            Row {
                anchors.centerIn: parent
                spacing: Tokens.cayPaddingTight
                Icon {
                    anchors.verticalCenter: parent.verticalCenter
                    visible: seg.on && root.roomForCheck
                    name: "check"
                    size: Tokens.iconXs
                    color: Colors.on.primary
                }
                StyledText {
                    anchors.verticalCenter: parent.verticalCenter
                    style: seg.on ? "segmentLabelEmphasized" : "segmentLabel"
                    color: seg.on ? Colors.on.primary : Colors.on.surface
                    text: seg.modelData.label
                }
            }

            MouseArea {
                id: segMouse
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: {
                    Sounds.tick();
                    root.selected(seg.modelData.value);
                }
            }
        }
    }
}
