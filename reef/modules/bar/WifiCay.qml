import QtQuick
import qs.theme
import qs.services
import qs.components

// Wi-Fi cay: the network icon (wired too); grows into the Wi-Fi menu.
MenuCay {
    id: root
    owner: "wifi"
    menu: "wifi"
    label: Network.label

    Icon {
        name: Network.icon
        size: Tokens.iconSm
        color: root.hot ? Colors.on.surface : Colors.on.surfaceVariant
    }
}
