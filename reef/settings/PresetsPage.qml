import QtQuick
import Quickshell
import qs.theme
import qs.services
import qs.components

// Settings → Presets: whole setups saved as one file each (Presets): save the current one under
// a name, then load, export or delete each saved one, or import one from a file. A preset holds
// the bars, widgets, colors, wallpaper (inside the file) and the rest of the shell's look and
// behavior; who you are, keys, links, folders and places stay as they are.
Column {
    id: root

    spacing: Tokens.settingsGap

    Component.onCompleted: Presets.refresh()
    property string name: ""
    // The preset whose Delete was pressed once (a second press deletes it).
    property string confirming: ""
    // The last result, as a line under the list ("" for none).
    property string note: ""
    Connections {
        target: Presets
        function onDone(action, r) {
            if (!r.ok)
                root.note = I18n.tr("Couldn't %1: %2", ({ save: I18n.tr("save"), load: I18n.tr("load"), import: I18n.tr("import"), export: I18n.tr("export"), delete: I18n.tr("delete") })[action] ?? action, r.error ?? "");
            else
                root.note = ({ save: I18n.tr("Saved"), load: I18n.tr("Loaded"), import: I18n.tr("Imported"), export: I18n.tr("Exported to %1", r.file ?? ""), delete: "" })[action] ?? "";
        }
    }

    SettingsSection {
        width: parent.width
        title: I18n.tr("Save this setup")
        TextFieldRow {
            width: parent.width
            text: I18n.tr("Name")
            placeholder: I18n.tr("My setup")
            value: root.name
            onEdited: v => root.name = v
            onCommitted: v => {
                Presets.save(v);
                root.name = "";
            }
        }
        Flow {
            width: parent.width
            spacing: Tokens.space2
            PillButton {
                height: Tokens.settingsButtonHeight
                accent: true
                text: I18n.tr("Save preset")
                onClicked: {
                    Presets.save(root.name);
                    root.name = "";
                }
            }
            PillButton {
                height: Tokens.settingsButtonHeight
                neutralColor: Colors.surfaceContainerHighest
                text: I18n.tr("Import a preset")
                onClicked: FilePicker.open({ title: I18n.tr("Choose a Reef preset (.reefpreset)") }, paths => {
                    if (paths.length > 0)
                        Presets.importFile(paths[0]);
                })
            }
        }
    }

    SettingsSection {
        width: parent.width
        title: I18n.tr("Saved presets")

        StyledText {
            visible: Presets.presets.length === 0
            width: parent.width
            style: "bodyMd"
            color: Colors.on.surfaceVariant
            wrapMode: Text.Wrap
            text: I18n.tr("No presets yet.")
        }

        Repeater {
            model: Presets.presets
            Item {
                id: row
                required property var modelData
                width: parent.width
                height: Math.max(Tokens.settingsPreviewHeight, rowText.implicitHeight + buttons.implicitHeight + Tokens.space2)

                Accessible.role: Accessible.Grouping
                Accessible.name: modelData.name

                // The wallpaper as its picture, when it's on this computer.
                ShapeImage {
                    id: thumb
                    width: Tokens.settingsPreviewWidth / 2
                    height: Tokens.settingsPreviewHeight / 2
                    anchors.verticalCenter: parent.verticalCenter
                    shape: "squircle"
                    source: row.modelData.wallpaperPath ? "file://" + row.modelData.wallpaperPath : ""
                    color: Colors.surfaceContainerHighest
                }
                Column {
                    x: thumb.width + Tokens.space3
                    width: parent.width - x
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: Tokens.space2
                    Column {
                        id: rowText
                        width: parent.width
                        StyledText {
                            width: parent.width
                            style: "rowLabel"
                            elide: Text.ElideRight
                            text: row.modelData.name
                        }
                        StyledText {
                            width: parent.width
                            style: "bodySm"
                            color: Colors.on.surfaceVariant
                            elide: Text.ElideRight
                            text: [row.modelData.created ? Qt.formatDateTime(new Date(row.modelData.created), "d MMM yyyy, hh:mm") : "",
                                row.modelData.wallpaperName].filter(t => t !== "").join(" · ")
                        }
                    }
                    Flow {
                        id: buttons
                        width: parent.width
                        spacing: Tokens.space2
                        PillButton {
                            height: Tokens.settingsButtonHeight
                            accent: true
                            text: I18n.tr("Load")
                            onClicked: Presets.load(row.modelData.file)
                        }
                        PillButton {
                            height: Tokens.settingsButtonHeight
                            neutralColor: Colors.surfaceContainerHighest
                            text: I18n.tr("Export")
                            onClicked: FilePicker.open({ title: I18n.tr("Choose where to save %1", row.modelData.name), directory: true }, paths => {
                                if (paths.length > 0)
                                    Presets.exportTo(row.modelData.file, paths[0]);
                            })
                        }
                        PillButton {
                            height: Tokens.settingsButtonHeight
                            neutralColor: root.confirming === row.modelData.file ? Colors.errorContainer : Colors.surfaceContainerHighest
                            text: root.confirming === row.modelData.file ? I18n.tr("Delete for good") : I18n.tr("Delete")
                            onClicked: {
                                if (root.confirming === row.modelData.file) {
                                    Presets.remove(row.modelData.file);
                                    root.confirming = "";
                                } else {
                                    root.confirming = row.modelData.file;
                                }
                            }
                        }
                    }
                }
            }
        }

        StyledText {
            visible: root.note !== ""
            width: parent.width
            style: "bodySm"
            color: Presets.error !== "" ? Colors.error : Colors.on.surfaceVariant
            wrapMode: Text.Wrap
            text: root.note
        }
    }
}
