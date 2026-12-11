import QtQuick
import qs.theme
import qs.services
import qs.components

// Battery cay: the battery icon and (bar.batteryPercent) the charge beside it, under it on a
// side edge; in `error` when low. Grows into the battery menu. Folds away without a battery.
MenuCay {
    id: root
    owner: "battery"
    menu: "battery"
    label: Battery.label
    empty: !Battery.present

    readonly property bool percent: Config.options.bar.batteryPercent
    readonly property color ink: Battery.low ? Colors.error : root.hot ? Colors.on.surface : Colors.on.surfaceVariant

    Grid {
        columns: root.vertical ? 1 : 2
        columnSpacing: Tokens.space1
        rowSpacing: 0
        horizontalItemAlignment: Grid.AlignHCenter
        verticalItemAlignment: Grid.AlignVCenter
        Icon {
            name: Battery.icon
            size: Tokens.iconSm
            color: root.ink
        }
        StyledText {
            visible: root.percent
            style: "barSubtitle"
            color: root.ink
            text: root.vertical ? String(Math.round(Battery.level * 100)) : Battery.percent
        }
    }
}
