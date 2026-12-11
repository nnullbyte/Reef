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
        { key: "edge", label: "Edge", on: true, options: [{ value: "bottom", label: "Bottom" }, { value: "top", label: "Top" }, { value: "left", label: "Left" }, { value: "right", label: "Right" }] },
        { key: "height", label: "Height", on: true, options: [{ value: "compact", label: "Compact" }, { value: "regular", label: "Regular" }, { value: "large", label: "Large" }] },
        { key: "width", label: "Width", on: true, options: [{ value: "full", label: "Full" }, { value: "fit", label: "Fit" }] },
        { key: "align", label: "Align", on: comp.width === "fit", options: [{ value: "start", label: ["left", "right"].includes(comp.edge) ? "Top" : "Left" }, { value: "center", label: "Center" }, { value: "end", label: ["left", "right"].includes(comp.edge) ? "Bottom" : "Right" }] },
        { key: "style", label: "Style", on: true, options: [{ value: "separate", label: "Separate" }, { value: "unified", label: "Unified" }, { value: "dock", label: "Dock" }] },
        { key: "attach", label: "Attach", on: comp.style !== "separate", options: [{ value: "floating", label: "Floating" }, { value: "attached", label: "Attached" }] },
        { key: "surface", label: "Surface", on: true, options: [{ value: "theme", label: "Theme" }, { value: "solid", label: "Solid" }, { value: "frosted", label: "Frosted" }, { value: "clear", label: "Clear" }] },
        { key: "visibility", label: "Visibility", on: true, options: [{ value: "always", label: "Always" }, { value: "windows", label: "Over windows" }, { value: "auto", label: "Auto-hide" }] }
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
        text: "Reserve space"
        description: root.comp?.visibility === "always" ? "" : "Only while it's always shown."
        checked: root.comp?.reserve ?? false
        onToggled: root.set("reserve", !checked)
    }
    PillButton {
        visible: root.comp !== null
        text: "Remove " + BarLayout.nameOf(root.compId)
        onClicked: BarLayout.remove(root.compId)
    }
}
