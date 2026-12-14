import QtQuick
import qs.theme
import qs.services
import qs.components
import qs.modules

// Power cay: the power icon; a click opens the power actions.
MenuCay {
    id: root
    owner: "power"
    label: I18n.tr("Power")
    onActivated: PanelState.toggle("power", screenName)

    Icon {
        name: "power_settings_new"
        size: Tokens.iconSm
        color: root.hot ? Colors.on.surface : Colors.on.surfaceVariant
    }
}
