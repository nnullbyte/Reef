import QtQuick
import qs.theme
import qs.services
import qs.components

// Settings → Keyboard & shortcuts: the keyboard layouts (Super+Space cycles them; the
// Status cay and the lock screen show the current one) and Reef's shortcuts (bound in
// hypr/reef.lua and hypr/config/reef/binds.lua).
Column {
    id: root

    spacing: Tokens.settingsGap

    Component.onCompleted: Keyboard.loadCatalog()

    // The layouts in use: the configured list, or what Hyprland has until it's edited.
    readonly property var layouts: Keyboard.configured.length > 0 ? Keyboard.configured
        : Keyboard.codes.map(c => ({ layout: c, variant: "" }))
    property string filter: ""
    readonly property var matches: {
        const f = filter.trim().toLowerCase();
        if (f.length < 2)
            return [];
        return Keyboard.catalog.filter(l => l.name.toLowerCase().includes(f) || l.code === f || (l.variant !== "" && l.variant.includes(f))).slice(0, 8);
    }

    // A small round icon button (move, remove).
    component RowIcon: Item {
        id: rowIcon
        property string icon
        property string label
        signal clicked
        width: Tokens.cayButton
        height: Tokens.cayButton
        activeFocusOnTab: enabled
        opacity: enabled ? 1 : Tokens.disabledOpacity
        Accessible.role: Accessible.Button
        Accessible.name: label
        Keys.onReturnPressed: clicked()
        Keys.onSpacePressed: clicked()
        Rectangle {
            anchors.fill: parent
            radius: Tokens.pill(width)
            color: Colors.on.surface
            opacity: iconMouse.pressed ? Tokens.statePressedOpacity : iconMouse.containsMouse ? Tokens.stateHoverOpacity : 0
            border.width: rowIcon.activeFocus ? 2 : 0
            border.color: Colors.primary
        }
        Icon {
            anchors.centerIn: parent
            name: rowIcon.icon
            size: Tokens.iconMd
            color: Colors.on.surfaceVariant
        }
        MouseArea {
            id: iconMouse
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: rowIcon.clicked()
        }
    }

    SettingsSection {
        width: parent.width
        title: I18n.tr("Keyboard layouts")

        Repeater {
            model: root.layouts

            Item {
                id: layoutRow
                required property var modelData
                required property int index
                readonly property bool active: Keyboard.index === index
                width: parent.width
                height: Tokens.editRowHeight

                Row {
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: Tokens.space3
                    Rectangle {
                        anchors.verticalCenter: parent.verticalCenter
                        width: code.implicitWidth + Tokens.space2_5 * 2
                        height: Tokens.chipHeight
                        radius: Tokens.pill(height)
                        color: layoutRow.active ? Colors.primaryContainer : Colors.surfaceContainerHighest
                        StyledText {
                            id: code
                            anchors.centerIn: parent
                            style: "keyboardLayout"
                            color: layoutRow.active ? Colors.on.primaryContainer : Colors.on.surface
                            text: (layoutRow.modelData.layout ?? "").toUpperCase()
                        }
                    }
                    StyledText {
                        anchors.verticalCenter: parent.verticalCenter
                        style: "rowLabel"
                        text: Keyboard.nameOf(layoutRow.modelData.layout, layoutRow.modelData.variant)
                    }
                }
                Row {
                    anchors.right: parent.right
                    anchors.verticalCenter: parent.verticalCenter
                    RowIcon {
                        icon: "arrow_upward"
                        label: I18n.tr("Move up")
                        enabled: layoutRow.index > 0
                        onClicked: Keyboard.move(layoutRow.index, -1)
                    }
                    RowIcon {
                        icon: "arrow_downward"
                        label: I18n.tr("Move down")
                        enabled: layoutRow.index < root.layouts.length - 1
                        onClicked: Keyboard.move(layoutRow.index, 1)
                    }
                    RowIcon {
                        icon: "close"
                        label: I18n.tr("Remove %1", Keyboard.nameOf(layoutRow.modelData.layout, layoutRow.modelData.variant))
                        enabled: root.layouts.length > 1
                        onClicked: Keyboard.remove(layoutRow.index)
                    }
                }
            }
        }

        TextFieldRow {
            width: parent.width
            text: I18n.tr("Add a layout")
            placeholder: I18n.tr("Spanish, German, us…")
            onCommitted: v => root.filter = v
            onEdited: v => root.filter = v
        }

        Repeater {
            model: root.matches
            ListRow {
                required property var modelData
                width: parent.width
                icon: "add"
                title: modelData.name
                subtitle: modelData.code + (modelData.variant ? " · " + modelData.variant : "")
                onClicked: {
                    Keyboard.add(modelData.code, modelData.variant);
                    root.filter = "";
                }
            }
        }

        SwitchRow {
            width: parent.width
            text: I18n.tr("Show the layout in the bar")
            description: I18n.tr("With more than one layout.")
            checked: Config.options.bar.statusKeyboard
            onToggled: Config.options.bar.statusKeyboard = !checked
        }
    }

    SettingsSection {
        width: parent.width
        title: I18n.tr("Shortcuts")
        Repeater {
            model: [
                ["Super", "Search"],
                ["Hold Super", "Show the workspaces in the bar"],
                ["Super + H", "Home"],
                ["Super + O  or  Tab", "Workspace overview"],
                ["Super + N  or  A", "Control center"],
                ["Ctrl + Super + N", "Customize the control center"],
                ["Super + Shift + N", "Do not disturb"],
                ["Super + C", "Coral"],
                ["Super + Shift + C", "The Coral app"],
                ["Super + ,", "Settings"],
                ["Super + /", "Keyboard shortcuts"],
                ["Super + Space", "Next keyboard layout"],
                ["Super + I", "Open the Island"],
                ["Super + Shift + I", "Swap the Island's activities"],
                ["Super + V", "Clipboard"],
                ["Super + Shift + V", "Shelf"],
                ["Super + T", "Tools"],
                ["Super + .", "Emoji"],
                ["Super + Shift + P", "Pick a color"],
                ["Super + Shift + E", "Edit home"],
                ["Super + B", "Move into the bar"],
                ["Super + Shift + S", "Screenshot of a region"],
                ["Print / Alt + Print", "Screenshot of the screen / window"],
                ["Super + R", "Record the screen (again to stop)"],
                ["Super + Alt + R", "Record with sound"],
                ["Super + L", "Lock"],
                ["Super + Escape", "Power actions"],
                ["Alt + Tab", "Switch windows"],
                ["Super + Return", "Terminal"],
                ["Super + E", "Files"],
                ["Super + W", "Browser"],
                ["Super + Q", "Close the window"]
            ]
            Item {
                required property var modelData
                width: parent.width
                height: Tokens.chipHeight
                Accessible.role: Accessible.StaticText
                Accessible.name: `${modelData[1]}: ${modelData[0]}`

                StyledText {
                    anchors.verticalCenter: parent.verticalCenter
                    style: "rowLabel"
                    text: modelData[1]
                }
                Rectangle {
                    anchors.right: parent.right
                    anchors.verticalCenter: parent.verticalCenter
                    width: keys.implicitWidth + Tokens.space3 * 2
                    height: Tokens.chipHeight
                    radius: Tokens.radiusSm
                    color: Colors.surfaceContainerHighest
                    StyledText {
                        id: keys
                        anchors.centerIn: parent
                        style: "monoMd"
                        text: modelData[0]
                    }
                }
            }
        }
    }
}
