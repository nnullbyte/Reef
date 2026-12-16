import QtQuick
import qs.theme
import qs.services
import qs.components

// Keyboard cay: the layout's code; a click switches to the next layout. Folds away with one
// layout.
MenuCay {
    id: root
    owner: "keyboard"
    label: I18n.tr("Keyboard layout %1", Keyboard.layout)
    empty: !(Keyboard.multiple && Keyboard.short !== "")
    onActivated: Keyboard.next()

    StyledText {
        style: "keyboardLayout"
        color: root.hot ? Colors.on.surface : Colors.on.surfaceVariant
        text: Keyboard.short
    }
}
