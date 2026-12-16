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
            { key: "style", label: I18n.tr("Style"), options: [{ value: "island", label: I18n.tr("Island") }, { value: "notch", label: I18n.tr("Notch") }] },
            { key: "position", label: I18n.tr("Position"), options: [{ value: "left", label: I18n.tr("Left") }, { value: "center", label: I18n.tr("Center") }, { value: "right", label: I18n.tr("Right") }] }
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
                label: I18n.tr("Island %1", modelData.label.toLowerCase())
                options: modelData.options
                current: root.island[modelData.key]
                onSelected: v => Config.options.island[modelData.key] = v
            }
        }
    }
    SwitchRow {
        width: root.width
        text: I18n.tr("Move out of the way")
        checked: root.island.avoid
        onToggled: Config.options.island.avoid = !checked
    }
}
