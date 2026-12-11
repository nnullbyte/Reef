import QtQuick
import qs.theme
import qs.services
import qs.components
import qs.modules

// System Menu cay: the home logo (Settings → Look → Home logo). A click (or Enter) opens the
// system menu as a list card apart from the cay (the bar's AppMenu, showList): About this
// computer, Settings, Edit home, then Lock, Sleep, Restart, Log out and Power off.
MenuCay {
    id: root
    owner: "menu"
    label: "System menu"

    readonly property var items: [
        { icon: "info", text: "About this computer", run: () => Actions.openSettings("about") },
        { icon: "settings", text: "Settings", run: () => Actions.openSettings("") },
        { icon: "edit", text: "Edit home", run: () => Actions.run("editMode") },
        { separator: true },
        { icon: "lock", text: "Lock", run: () => Session.lock() },
        { icon: "bedtime", text: "Sleep", run: () => Session.suspend() },
        { icon: "restart_alt", text: "Restart", run: () => Session.reboot() },
        { icon: "logout", text: "Log out", run: () => Session.logout() },
        { icon: "power_settings_new", text: "Power off", danger: true, run: () => Session.poweroff() }
    ]

    HomeLogo {
        size: Tokens.iconSm
        color: root.hot ? Colors.primary : Colors.on.surface
    }
}
