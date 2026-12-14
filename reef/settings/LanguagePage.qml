import QtQuick
import qs.theme
import qs.services
import qs.components

// Settings → Language (region.language): the system's language when Reef has it, or one
// picked here. Text changes at once (I18n).
Column {
    id: root

    spacing: Tokens.settingsGap

    SettingsSection {
        width: parent.width
        title: I18n.tr("Language")
        SegmentedButtons {
            width: parent.width
            label: I18n.tr("Language")
            options: [{ value: "system", label: I18n.tr("System") }].concat(I18n.languages.map(l => ({ value: l.code, label: l.name })))
            current: Config.options.region.language
            onSelected: v => Config.options.region.language = v
        }
    }
}
