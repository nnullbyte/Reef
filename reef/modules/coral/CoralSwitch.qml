import QtQuick
import qs.theme
import qs.components

// The switch at the size of the Coral app's other controls.
Switch {
    scale: (Tokens.coralAppTool - Tokens.space1) / Tokens.switchHeight
    transformOrigin: Item.Right
}
