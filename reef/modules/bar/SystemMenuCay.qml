import QtQuick
import qs.theme
import qs.services
import qs.components
import qs.modules

// System Menu cay: the home logo (Settings → Look → Home logo). A click (or Enter) opens the
// system menu, a context menu apart from the cay (Menus.system, opened by the bar): About
// this computer, Settings, Edit home · Lock, Sleep, Restart, Log out, Power off.
MenuCay {
    id: root
    owner: "menu"
    label: I18n.tr("System menu")

    HomeLogo {
        size: Tokens.iconSm
        color: root.hot ? Colors.primary : Colors.on.surface
    }
}
