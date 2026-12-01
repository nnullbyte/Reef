pragma Singleton
import QtQuick
import Quickshell

// No timers before anyone has logged in (sddm/).
Singleton {
    readonly property bool active: false
    readonly property real progress: 0
    readonly property string text: ""
}
