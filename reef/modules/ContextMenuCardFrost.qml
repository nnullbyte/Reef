import QtQuick
import Quickshell
import qs.theme
import qs.components

// One group card's blur in ContextMenuHost (a file of its own: an inline component inside the
// host's window failed to register as a type).
FrostRegion {
    required property int index
    required property Item popup
    required property var host
    readonly property rect r: popup.card.cardRects[index] ?? Qt.rect(0, 0, 0, 0)
    bounds: Qt.rect(0, 0, host.width, host.height)
    shown: popup.open && r.width > 0
    area: Qt.rect(popup.card.x + r.x, popup.card.y + r.y, r.width, r.height)
    cornerRadius: Tokens.contextMenuRadius
}
