import QtQuick
import qs.theme
import qs.services
import qs.components

// One of a few, side by side and quiet (CoralQuiet buttons; they wrap when they don't fit): the Coral
// app's filters and model settings, where Settings would have SegmentedButtons.
//
//   CoralChoice { label: I18n.tr("Order"); options: [{ value, label }]; current: …; onSelected: v => … }
Flow {
    id: root

    property string label: ""
    property var options: []
    property string current: ""
    signal selected(string value)

    spacing: Tokens.spaceHalf
    Accessible.role: Accessible.Grouping
    Accessible.name: label

    Repeater {
        model: root.options
        CoralQuiet {
            required property var modelData
            text: modelData.label
            label: root.label + ": " + modelData.label
            active: root.current === modelData.value
            style: "labelMd"
            Accessible.role: Accessible.RadioButton
            Accessible.checked: active
            onClicked: root.selected(modelData.value)
        }
    }
}
