import QtQuick
import qs.theme
import qs.services
import qs.components

// Sound cay: the volume icon; grows into the audio menu, and scrolling changes the volume.
MenuCay {
    id: root
    owner: "sound"
    menu: "audio"
    label: Audio.label
    onScrolled: direction => Audio.setVolume(Audio.volume + direction * 0.05)

    Icon {
        name: Audio.icon
        size: Tokens.iconSm
        color: root.hot ? Colors.on.surface : Colors.on.surfaceVariant
    }
}
