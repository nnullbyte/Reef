import QtQuick
import qs.theme
import qs.services

// The Island's options in edit mode's Bars section (a click on the Island): Style, Position
// and Move out of the way, as in Settings → Island. Changes apply live.
Column {
    id: root

    readonly property var island: Config.options.island
    spacing: Tokens.space3

    Repeater {
        model: [
            { key: "style", label: "Style", options: [{ value: "island", label: "Island" }, { value: "notch", label: "Notch" }] },
            { key: "position", label: "Position", options: [{ value: "left", label: "Left" }, { value: "center", label: "Center" }, { value: "right", label: "Right" }] }
        ]
        Column {
            required property var modelData
            width: root.width
            spacing: Tokens.space2
            StyledText {
                style: "rowLabel"
                text: modelData.label
            }
            SegmentedButtons {
                width: parent.width
                label: "Island " + modelData.label.toLowerCase()
                options: modelData.options
                current: root.island[modelData.key]
                onSelected: v => Config.options.island[modelData.key] = v
            }
        }
    }
    SwitchRow {
        width: root.width
        text: "Move out of the way"
        checked: root.island.avoid
        onToggled: Config.options.island.avoid = !checked
    }
}
