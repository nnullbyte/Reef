import QtQuick
import qs.theme
import qs.services
import qs.components
import qs.modules

// Notifications cay: the bell (filled with notifications, crossed out with Do not disturb).
// A click opens the control center.
MenuCay {
    id: root
    owner: "notifications"
    label: I18n.tr("Notifications, %1", Notifications.count) + (Notifications.dnd ? I18n.tr(", do not disturb") : "")
    onActivated: PanelState.toggle("controlCenter", screenName)

    Icon {
        name: Notifications.dnd ? "notifications_off" : Notifications.count > 0 ? "notifications_unread" : "notifications"
        filled: Notifications.count > 0
        size: Tokens.iconSm
        color: root.hot || (Notifications.count > 0 && !Notifications.dnd) ? Colors.on.surface : Colors.on.surfaceVariant
    }
}
