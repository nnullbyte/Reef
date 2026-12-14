import QtQuick
import qs.theme
import qs.components
import qs.modules.menus
import qs.services

// Calendar home widget: the calendar quick menu's month grid and next event on a
// surface-container-high radius-xl card (same card as the system widget).
Rectangle {
    id: root

    readonly property real outlineRadius: radius
    property bool interactive: true
    property var options: ({})
    property string size: "medium"

    implicitWidth: Tokens.widgetCalendarWidth
    implicitHeight: month.implicitHeight + Tokens.tilePadding * 2
    radius: Tokens.radiusXl
    color: Colors.surfaceContainerHigh

    Accessible.role: Accessible.Grouping
    Accessible.name: I18n.tr("Calendar")

    CalendarMenu {
        id: month
        x: Tokens.tilePadding
        y: Math.max(Tokens.tilePadding, (root.height - height) / 2)
        width: root.width - Tokens.tilePadding * 2
        enabled: root.interactive
        showEvent: root.options.event !== false
    }
}
