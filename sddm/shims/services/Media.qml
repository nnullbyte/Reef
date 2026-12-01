pragma Singleton
import QtQuick
import Quickshell

// Nothing plays before anyone has logged in (sddm/).
Singleton {
    readonly property bool active: false
    readonly property bool playing: false
    readonly property string title: ""
    readonly property string artist: ""
    readonly property string album: ""
    readonly property string artUrl: ""
    readonly property real position: 0
    readonly property real length: 0
    readonly property real progress: 0
    readonly property bool canSeek: false
    readonly property bool canGoNext: false
    readonly property bool canGoPrevious: false
    property int artTintUsers: 0
    readonly property string artTint: ""
    function togglePlaying() {}
    function next() {}
    function previous() {}
    function stop() {}
    function seekTo(fraction) {}
    function formatTime(seconds) {
        return "";
    }
}
