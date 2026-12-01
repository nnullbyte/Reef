import QtQuick
import qs.theme
import qs.components

// A group of settings: an optional label in settings-section, then a
// surface-container-high radius-xl card holding the rows (settings-card-padding inside,
// settings-card-gap apart).
//
//   SettingsSection { title: "Island"; SwitchRow { … } SwitchRow { … } }
Column {
    id: root

    property string title: ""
    default property alias content: rows.data

    spacing: Tokens.space3

    StyledText {
        visible: root.title !== ""
        style: "settingsSection"
        text: root.title
        Accessible.role: Accessible.Heading
    }

    Rectangle {
        width: parent.width
        height: rows.implicitHeight + Tokens.settingsCardPadding * 2
        radius: Tokens.radiusXl
        color: Colors.surfaceContainerHigh

        Column {
            id: rows
            x: Tokens.settingsCardPadding
            y: Tokens.settingsCardPadding
            width: parent.width - Tokens.settingsCardPadding * 2
            spacing: Tokens.settingsCardGap
        }
    }
}
