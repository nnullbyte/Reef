import QtQuick
import qs.theme
import qs.services
import qs.components

// System Menu cay: the home logo (Settings → Look → Home logo); grows into the system menu
// (About, Settings, Edit home, then Lock, Sleep, Restart, Log out, Power off).
MenuCay {
    id: root
    owner: "menu"
    menu: "system"
    label: "System menu"

    HomeLogo {
        size: Tokens.iconSm
        color: root.hot ? Colors.primary : Colors.on.surface
    }
}
