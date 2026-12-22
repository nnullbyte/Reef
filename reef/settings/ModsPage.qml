import QtQuick
import Quickshell
import qs.theme
import qs.services
import qs.components
import qs.modules

// Settings → Mods (screens/Mods): every mod in Mods.dir with its switch; opened, what it may
// do, its folder and Remove. Then unsigned mods and safe mode.
Column {
    id: root

    spacing: Tokens.settingsGap
    Component.onCompleted: Mods.refresh()
    // The mod that's opened, and the one whose Remove was pressed once.
    property string openId: ""
    property string confirming: ""

    SettingsSection {
        visible: Mods.safe
        width: parent.width
        title: I18n.tr("Safe mode: every mod is off")
        PillButton {
            height: Tokens.settingsButtonHeight
            accent: true
            text: I18n.tr("Turn mods back on")
            onClicked: Mods.safe = false
        }
    }

    ToneButton {
        icon: "storefront"
        text: I18n.tr("Open the Store")
        tone: "primary"
        onClicked: Store.open("mod")
    }

    SettingsSection {
        width: parent.width
        title: I18n.tr("Installed")

        StyledText {
            visible: Mods.found.length === 0
            style: "bodyMd"
            color: Colors.on.surfaceVariant
            text: I18n.tr("No mods yet")
        }

        Repeater {
            model: ScriptModel {
                values: Mods.found.map(m => m.id)
            }
            Column {
                id: mod
                required property string modelData
                readonly property var info: Mods.byId(modelData) ?? ({ manifest: {}, problem: "" })
                readonly property string name: info.manifest.name ?? modelData
                readonly property string trouble: Mods.errors[modelData] ? I18n.tr("Stopped after an error: %1", Mods.errors[modelData]) : Mods.blocked(info)
                readonly property bool on: Mods.enabled.includes(modelData)
                readonly property bool open: root.openId === modelData
                width: parent.width
                spacing: Tokens.space3

                Item {
                    width: parent.width
                    height: Math.max(Tokens.settingsNavIcon, words.implicitHeight)

                    Rectangle {
                        id: disc
                        anchors.verticalCenter: parent.verticalCenter
                        width: Tokens.settingsNavIcon
                        height: width
                        radius: Tokens.pill(width)
                        color: mod.trouble !== "" ? Colors.errorContainer : Colors.tertiaryContainer
                        Icon {
                            anchors.centerIn: parent
                            name: mod.trouble !== "" ? "error" : mod.info.manifest.icon ?? "extension"
                            size: Tokens.iconMd
                            color: mod.trouble !== "" ? Colors.on.errorContainer : Colors.on.tertiaryContainer
                        }
                    }
                    Column {
                        id: words
                        anchors.verticalCenter: parent.verticalCenter
                        x: disc.width + Tokens.space3
                        width: toggle.x - more.width - Tokens.space2 * 2 - x
                        StyledText {
                            width: parent.width
                            style: "rowLabel"
                            elide: Text.ElideRight
                            text: mod.name
                        }
                        StyledText {
                            width: parent.width
                            style: "bodySm"
                            color: mod.trouble !== "" ? Colors.error : Colors.on.surfaceVariant
                            wrapMode: Text.Wrap
                            text: mod.trouble || [mod.info.manifest.version, mod.info.manifest.author, Mods.adds(mod.info.manifest)].join(" · ")
                        }
                    }
                    ToneButton {
                        id: more
                        anchors.verticalCenter: parent.verticalCenter
                        x: toggle.x - width - Tokens.space2
                        icon: mod.open ? "expand_less" : "expand_more"
                        label: I18n.tr("More about %1", mod.name)
                        onClicked: root.openId = mod.open ? "" : mod.modelData
                    }
                    Switch {
                        id: toggle
                        anchors.right: parent.right
                        anchors.verticalCenter: parent.verticalCenter
                        enabled: mod.on || Mods.blocked(mod.info) === ""
                        opacity: enabled ? 1 : Tokens.disabledOpacity
                        label: mod.name
                        checked: mod.on
                        onToggled: Mods.setEnabled(mod.modelData, !mod.on)
                    }
                }

                Flow {
                    visible: mod.open && permissions.count > 0
                    x: disc.width + Tokens.space3
                    width: parent.width - x
                    spacing: Tokens.space1
                    Repeater {
                        id: permissions
                        model: mod.open ? Mods.permissions(mod.info.manifest) : []
                        Row {
                            required property var modelData
                            rightPadding: Tokens.space3
                            spacing: Tokens.space1
                            Icon {
                                anchors.verticalCenter: parent.verticalCenter
                                name: parent.modelData.icon
                                size: Tokens.iconSm
                                color: Colors.on.surfaceVariant
                            }
                            StyledText {
                                anchors.verticalCenter: parent.verticalCenter
                                style: "bodySm"
                                color: Colors.on.surfaceVariant
                                text: parent.modelData.text
                            }
                        }
                    }
                }
                Row {
                    visible: mod.open
                    x: disc.width + Tokens.space3
                    spacing: Tokens.space2
                    PillButton {
                        visible: mod.modelData in Config.options.mods.made
                        height: Tokens.settingsButtonHeight
                        neutralColor: Colors.surfaceContainerHighest
                        text: I18n.tr("Change it")
                        onClicked: {
                            Maker.change(mod.modelData);
                            PanelState.edit(Maker.section);
                        }
                    }
                    PillButton {
                        height: Tokens.settingsButtonHeight
                        neutralColor: Colors.surfaceContainerHighest
                        text: I18n.tr("Open folder")
                        onClicked: Quickshell.execDetached(["xdg-open", mod.info.dir])
                    }
                    PillButton {
                        readonly property bool sure: root.confirming === mod.modelData
                        height: Tokens.settingsButtonHeight
                        neutralColor: sure ? Colors.errorContainer : Colors.surfaceContainerHighest
                        text: sure ? I18n.tr("Delete for good") : I18n.tr("Remove")
                        onClicked: {
                            if (sure)
                                Mods.remove(mod.modelData);
                            root.confirming = sure ? "" : mod.modelData;
                        }
                    }
                }
            }
        }
    }

    SettingsSection {
        width: parent.width
        title: I18n.tr("Make your own")
        SwitchRow {
            width: parent.width
            text: I18n.tr("Make widgets and cays with Coral")
            description: I18n.tr("In edit mode, with the widgets and the cays")
            checked: Config.options.mods.maker
            onToggled: Config.options.mods.maker = !checked
        }
    }

    SettingsSection {
        width: parent.width
        title: I18n.tr("Safety")
        SwitchRow {
            width: parent.width
            text: I18n.tr("Allow unsigned mods")
            description: I18n.tr("Mods the Store hasn't checked. A mod can do anything you can")
            checked: Config.options.mods.allowUnsigned
            onToggled: Config.options.mods.allowUnsigned = !checked
        }
        SwitchRow {
            width: parent.width
            text: I18n.tr("Safe mode")
            description: I18n.tr("Every mod off until Reef restarts")
            checked: Mods.safe
            onToggled: Mods.safe = !checked
        }
    }

    SettingsSection {
        width: parent.width
        title: I18n.tr("Store")
        StyledText {
            style: "rowLabel"
            text: I18n.tr("Save wallpapers to")
        }
        Chip {
            text: Config.options.store.wallpaperFolder
            onClicked: FilePicker.open({ title: I18n.tr("Save wallpapers to"), directory: true }, paths => {
                if (paths.length > 0)
                    Config.options.store.wallpaperFolder = paths[0];
            })
        }
        SwitchRow {
            width: parent.width
            text: I18n.tr("Ratings")
            description: I18n.tr("Read from GitHub when the Store opens")
            checked: Config.options.store.ratings
            onToggled: Config.options.store.ratings = !checked
        }
    }
}
