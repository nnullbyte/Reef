import QtQuick
import qs.theme
import qs.services
import qs.components

// Settings → You: how you appear on the lock screen (user.*): your picture and its shape,
// your name, and whether @login shows under it. Empty picture and name fall back to the
// account's (AccountsService or ~/.face, and the full name in /etc/passwd).
Column {
    id: root

    spacing: Tokens.settingsGap

    readonly property var user: Config.options.user

    function choosePicture() {
        const p = root.user.picture;
        FilePicker.open({ title: I18n.tr("Choose your picture"), images: true, folder: p ? p.slice(0, p.lastIndexOf("/")) : "" },
            paths => Config.options.user.picture = paths[0]);
    }

    // ── you, as the lock screen shows you ──
    Rectangle {
        width: parent.width
        height: youRow.implicitHeight + Tokens.settingsCardPadding * 2
        radius: Tokens.radiusXl
        color: Colors.surfaceContainerHigh

        Row {
            id: youRow
            x: Tokens.settingsCardPadding
            y: Tokens.settingsCardPadding
            width: parent.width - Tokens.settingsCardPadding * 2
            spacing: Tokens.space6

            ShapeImage {
                id: picture
                anchors.verticalCenter: parent.verticalCenter
                width: Tokens.lockAvatar
                height: Tokens.lockAvatar
                shape: root.user.shape
                source: Lock.avatar
                icon: "person"
                iconSize: Tokens.lockAvatar / 2
                color: Colors.primaryContainer
                iconColor: Colors.on.primaryContainer
            }

            Column {
                anchors.verticalCenter: parent.verticalCenter
                width: parent.width - picture.width - parent.spacing
                spacing: Tokens.space2

                StyledText {
                    width: parent.width
                    elide: Text.ElideRight
                    style: "lockWindowName"
                    text: Lock.displayName
                    Accessible.role: Accessible.Heading
                }
                StyledText {
                    visible: root.user.handle
                    style: "bodyLg"
                    color: Colors.on.surfaceVariant
                    text: "@" + Lock.userName
                }
                Item {
                    width: 1
                    height: Tokens.space2
                }
                Row {
                    spacing: Tokens.space2
                    PillButton {
                        accent: true
                        text: I18n.tr("Choose picture")
                        onClicked: root.choosePicture()
                    }
                    PillButton {
                        visible: root.user.picture !== ""
                        text: I18n.tr("Use the account's")
                        onClicked: Config.options.user.picture = ""
                    }
                }
            }
        }
    }

    Column {
        width: parent.width
        spacing: Tokens.space2
        StyledText {
            style: "settingsSection"
            text: I18n.tr("Picture shape")
        }
        Flow {
            width: parent.width
            spacing: Tokens.space2
            Accessible.role: Accessible.Grouping
            Accessible.name: I18n.tr("Picture shape")

            Repeater {
                model: Shapes.choices
                OptionCard {
                    id: shapeCard
                    required property var modelData
                    width: Tokens.settingsPaletteCard
                    text: modelData.label
                    selected: root.user.shape === modelData.value
                    onClicked: Config.options.user.shape = modelData.value
                    ShapeItem {
                        anchors.centerIn: parent
                        width: Tokens.settingsOptionGlyph
                        height: Tokens.settingsOptionGlyph
                        radii: Shapes.sample(shapeCard.modelData.value, width, height)
                        color: shapeCard.selected ? Colors.primary : Colors.on.surfaceVariant
                    }
                }
            }
        }
    }

    SettingsSection {
        width: parent.width
        title: I18n.tr("Name")
        TextFieldRow {
            width: parent.width
            text: I18n.tr("Name")
            value: root.user.name
            placeholder: Lock.realName !== "" ? Lock.realName : Lock.userName
            onCommitted: v => Config.options.user.name = v.trim()
        }
        SwitchRow {
            width: parent.width
            text: I18n.tr("Show your login")
            description: I18n.tr("@%1 under your name.", Lock.userName)
            checked: root.user.handle
            onToggled: Config.options.user.handle = !root.user.handle
        }
    }
}
