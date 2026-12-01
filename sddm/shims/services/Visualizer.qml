pragma Singleton
import QtQuick
import Quickshell

// No audio before anyone has logged in (sddm/).
Singleton {
    property int users: 0
    readonly property bool running: false
    readonly property var levels: []
}
