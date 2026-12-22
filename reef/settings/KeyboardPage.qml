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
            // Reef's actions on the keys the config binds (KeyBinds); the apps' keys come from
            // variables.lua's own table.
            model: [
                { action: "search", label: I18n.tr("Search") },
                { keys: I18n.tr("Hold Super"), label: I18n.tr("Show the workspaces in the bar") },
                { action: "home", label: I18n.tr("Home") },
                { action: "overview", label: I18n.tr("Workspace overview") },
                { action: "controlCenter", label: I18n.tr("Control center") },
                { action: "controlCenterEdit", label: I18n.tr("Customize the control center") },
                { action: "dnd", label: I18n.tr("Do not disturb") },
                { action: "coral", label: I18n.tr("Coral") },
                { action: "coralApp", label: I18n.tr("The Coral app") },
                { action: "dictate", label: I18n.tr("Dictation") },
                { action: "settings", label: I18n.tr("Settings") },
                { action: "shortcuts", label: I18n.tr("Keyboard shortcuts") },
                { action: "keyboardNext", label: I18n.tr("Next keyboard layout") },
                { action: "island", label: I18n.tr("Open the Island") },
                { action: "islandSwap", label: I18n.tr("Swap the Island's activities") },
                { action: "clipboard", label: I18n.tr("Clipboard") },
                { action: "shelf", label: I18n.tr("Shelf") },
                { action: "tools", label: I18n.tr("Tools") },
                { action: "emoji", label: I18n.tr("Emoji") },
                { action: "colorPicker", label: I18n.tr("Pick a color") },
                { action: "editMode", label: I18n.tr("Edit home") },
                { action: "focusBar", label: I18n.tr("Move into the bar") },
                { action: "dive", label: I18n.tr("Game overlay") },
                { action: "screenshot", label: I18n.tr("Screenshot of a region") },
                { action: "screenshotScreen", label: I18n.tr("Screenshot of the screen") },
                { action: "screenshotWindow", label: I18n.tr("Screenshot of a window") },
                { action: "record", label: I18n.tr("Record the screen (again to stop)") },
                { action: "recordSound", label: I18n.tr("Record with sound") },
                { action: "lock", label: I18n.tr("Lock") },
                { action: "power", label: I18n.tr("Power actions") },
                { action: "switcher", label: I18n.tr("Switch windows") },
                { keys: "Super + Return", label: I18n.tr("Terminal") },
                { keys: "Super + E", label: I18n.tr("Files") },
                { keys: "Super + W", label: I18n.tr("Browser") },
                { keys: "Super + Q", label: I18n.tr("Close the window") }
            ].map(r => r.action ? Object.assign({}, r, { keys: KeyBinds.all(r.action) }) : r).filter(r => r.keys !== "")
            Item {
                required property var modelData
                width: parent.width
                height: Tokens.chipHeight
                Accessible.role: Accessible.StaticText
                Accessible.name: modelData.label + ": " + modelData.keys

                StyledText {
                    anchors.verticalCenter: parent.verticalCenter
                    style: "rowLabel"
                    text: modelData.label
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
                        text: modelData.keys
                    }
                }
            }
        }
    }
}
