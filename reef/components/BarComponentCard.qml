import QtQuick
import qs.theme
import qs.services

// One bar component's options (BarLayout), as rows of segmented buttons: Edge, Height, Width, Align,
// Attach, Style, Surface, Visibility, then Reserve space and Remove. Options that don't apply
// stay in place, dimmed (Align for a full-width one, Attach without a backdrop), so the card
// never jumps. Settings → Bar & Island, and edit mode's Bars section. Changes apply live.
//
//   BarComponentCard { compId: "main"; screen: Monitors.focused }
Column {
    id: root

    property string compId: ""
    property string screen: ""
    readonly property var comp: BarLayout.component(screen, compId)
    readonly property bool isMain: BarLayout.isMain(compId)

    spacing: Tokens.space3

    function set(key, value) {
        BarLayout.update(compId, key, value, screen);
    }

    readonly property var rows: comp ? [
        { key: "edge", label: I18n.tr("Edge"), on: true, options: [{ value: "bottom", label: I18n.tr("Bottom") }, { value: "top", label: I18n.tr("Top") }, { value: "left", label: I18n.tr("Left") }, { value: "right", label: I18n.tr("Right") }] },
        { key: "height", label: I18n.tr("Height"), on: true, options: [{ value: "compact", label: I18n.tr("Compact") }, { value: "regular", label: I18n.tr("Regular") }, { value: "large", label: I18n.tr("Large") }] },
        { key: "width", label: I18n.tr("Width"), on: true, options: [{ value: "full", label: I18n.tr("Full") }, { value: "fit", label: I18n.tr("Fit") }] },
        { key: "align", label: I18n.tr("Align"), on: comp.width === "fit", options: [{ value: "start", label: ["left", "right"].includes(comp.edge) ? I18n.tr("Top") : I18n.tr("Left") }, { value: "center", label: I18n.tr("Center") }, { value: "end", label: ["left", "right"].includes(comp.edge) ? I18n.tr("Bottom") : I18n.tr("Right") }] },
        { key: "style", label: I18n.tr("Style"), on: true, options: [{ value: "separate", label: I18n.tr("Separate") }, { value: "unified", label: I18n.tr("Unified") }, { value: "dock", label: I18n.tr("Dock") }] },
        { key: "attach", label: I18n.tr("Attach"), on: comp.style !== "separate", options: [{ value: "floating", label: I18n.tr("Floating") }, { value: "attached", label: I18n.tr("Attached") }] },
        { key: "surface", label: I18n.tr("Surface"), on: true, options: [{ value: "theme", label: I18n.tr("Theme") }, { value: "solid", label: I18n.tr("Solid") }, { value: "frosted", label: I18n.tr("Frosted") }, { value: "clear", label: I18n.tr("Clear") }] },
        { key: "visibility", label: I18n.tr("Visibility"), on: true, options: [{ value: "always", label: I18n.tr("Always") }, { value: "windows", label: I18n.tr("Over windows") }, { value: "auto", label: I18n.tr("Auto-hide") }] }
    ] : []

    Repeater {
        model: root.rows
        Column {
            required property var modelData
            width: root.width
            spacing: Tokens.space2
            enabled: modelData.on
            opacity: modelData.on ? 1 : Tokens.disabledOpacity
            StyledText {
                style: "rowLabel"
                text: modelData.label
            }
            SegmentedButtons {
                width: parent.width
                label: modelData.label
                options: modelData.options
                current: root.comp?.[modelData.key] ?? ""
                onSelected: v => root.set(modelData.key, v)
            }
        }
    }
    SwitchRow {
        width: root.width
        visible: root.comp !== null
        text: I18n.tr("Reserve space")
        description: root.comp?.visibility === "always" ? "" : I18n.tr("Only while it's always shown.")
        checked: root.comp?.reserve ?? false
        onToggled: root.set("reserve", !checked)
    }
    PillButton {
        visible: root.comp !== null
        text: I18n.tr("Remove %1", BarLayout.nameOf(root.compId))
        onClicked: BarLayout.remove(root.compId)
    }
}
