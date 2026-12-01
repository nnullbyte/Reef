pragma Singleton
import QtQuick
import Quickshell

// The calendar widget's dates on the login screen (sddm/); no events (they're yours).
Singleton {
    readonly property var events: []
    readonly property var next: null
    readonly property var soon: null
    function eventsOn(date) {
        return [];
    }
    function describe(e) {
        return "";
    }
}
