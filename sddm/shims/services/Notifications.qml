pragma Singleton
import QtQuick
import Quickshell

// No notifications before anyone has logged in (sddm/): the widget is all caught up.
Singleton {
    readonly property var list: []
    readonly property int count: 0
    readonly property bool dnd: Config.options.notifications.dnd
    function setDnd(on) {}
    function clearAll() {}
    function dismiss(n) {}
    function ago(n, now) {
        return "";
    }
}
