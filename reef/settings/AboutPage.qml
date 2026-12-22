import QtQuick
import Quickshell
import Quickshell.Io
import qs.theme
import qs.services
import qs.components

// Settings → About: the Reef lockup (DESIGN.md §7: the mark plus the wordmark at 0.9× its
// height, half its width apart), then Reef's version, the system and where the settings live,
// then Reset: the whole shell or one part of it back to its defaults (Config.reset; each
// button asks for a second press, then the shell reloads).
Column {
    id: root

    spacing: Tokens.settingsGap

    // Reef's version (reef/VERSION, which `reef version` reads too).
    FileView {
        id: versionFile
        path: Quickshell.shellPath("VERSION")
        blockLoading: true
    }

    property string versions: ""
    Process {
        running: true
        command: ["sh", "-c", "qs --version 2>/dev/null | head -1 | cut -d'(' -f1; hyprctl version 2>/dev/null | head -1 | cut -d' ' -f1-2"]
        stdout: StdioCollector {
            onStreamFinished: root.versions = text.trim()
        }
    }

    Row {
        spacing: Tokens.greeterLogo / 2
        Logo {
            anchors.verticalCenter: parent.verticalCenter
            size: Tokens.greeterLogo
            color: Colors.primary
        }
        StyledText {
            anchors.verticalCenter: parent.verticalCenter
            style: "greeterWordmark"
            text: I18n.tr("Reef")
        }
    }

    SettingsSection {
        width: parent.width
        Repeater {
            model: [
                ["Reef", versionFile.text().trim()],
                [I18n.tr("System"), OsInfo.prettyName],
                [I18n.tr("Shell"), root.versions.split("\n")[0] ?? ""],
                [I18n.tr("Compositor"), root.versions.split("\n")[1] ?? ""],
                [I18n.tr("Settings file"), Config.path]
            ]
            Item {
                required property var modelData
                width: parent.width
                height: value.implicitHeight
                visible: modelData[1] !== ""
                StyledText {
                    style: "rowLabel"
                    color: Colors.on.surfaceVariant
                    text: modelData[0]
                }
                StyledText {
                    id: value
                    anchors.right: parent.right
                    width: Math.min(implicitWidth, parent.width * 2 / 3)
                    horizontalAlignment: Text.AlignRight
                    elide: Text.ElideMiddle
                    style: "rowLabel"
                    text: modelData[1]
                }
            }
        }
        PillButton {
            height: Tokens.settingsButtonHeight
            neutralColor: Colors.surfaceContainerHighest
            text: I18n.tr("Open the settings folder")
            onClicked: Quickshell.execDetached(["xdg-open", Config.dir])
        }
        // The welcome and its tour again (services/FirstRun), over the desktop.
        PillButton {
            height: Tokens.settingsButtonHeight
            neutralColor: Colors.surfaceContainerHighest
            text: I18n.tr("Show the introduction again")
            onClicked: FirstRun.welcome()
        }
    }

    // The Reset button pressed once (a second press resets), by its row's title.
    property string confirming: ""

    SettingsSection {
        width: parent.width
        title: I18n.tr("Reset")
        Repeater {
            model: [
                { title: I18n.tr("Everything"), detail: I18n.tr("Your name, accounts and places stay"), groups: ["all"] },
                { title: I18n.tr("Look"), detail: I18n.tr("Colors, wallpaper, theme and scale"), groups: ["look", "scale", "appTheme"] },
                { title: I18n.tr("Bars and Control Center"), groups: ["bar", "controlCenter"] },
                { title: I18n.tr("Widgets"), groups: ["home"] },
                { title: I18n.tr("Island"), groups: ["island"] },
                { title: I18n.tr("Lock screen"), groups: ["lock"] },
                { title: I18n.tr("Notifications"), groups: ["notifications", "osd", "toasts"] },
                { title: I18n.tr("Sounds"), groups: ["sounds"] }
            ]
            Item {
                id: resetRow
                required property var modelData
                readonly property bool armed: root.confirming === modelData.title
                width: parent.width
                height: Math.max(resetButton.height, labels.implicitHeight)
                Column {
                    id: labels
                    anchors.verticalCenter: parent.verticalCenter
                    width: parent.width - resetButton.width - Tokens.space3
                    StyledText {
                        width: parent.width
                        style: "rowLabel"
                        elide: Text.ElideRight
                        text: resetRow.modelData.title
                    }
                    StyledText {
                        visible: text !== ""
                        width: parent.width
                        style: "bodySm"
                        color: Colors.on.surfaceVariant
                        elide: Text.ElideRight
                        text: resetRow.modelData.detail ?? ""
                    }
                }
                PillButton {
                    id: resetButton
                    anchors.right: parent.right
                    anchors.verticalCenter: parent.verticalCenter
                    height: Tokens.settingsButtonHeight
                    enabled: !Config.resetting
                    neutralColor: resetRow.armed ? Colors.errorContainer : Colors.surfaceContainerHighest
                    text: resetRow.armed ? I18n.tr("Reset for good") : I18n.tr("Reset")
                    Accessible.name: (resetRow.armed ? I18n.tr("Reset for good: ") : I18n.tr("Reset ")) + resetRow.modelData.title
                    onClicked: {
                        if (resetRow.armed)
                            Config.reset(resetRow.modelData.groups);
                        else
                            root.confirming = resetRow.modelData.title;
                    }
                }
            }
        }
    }
}
