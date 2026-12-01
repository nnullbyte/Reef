import QtQuick
import "../../reef/services/embedded.js" as Embedded

// Quickshell.Io's FileView for the login screen (sddm/), read-only: the files the lock
// screen reads this way (the Reef mark) are embedded by the build (embedded.js).
QtObject {
    property string path: ""
    property bool blockLoading: false
    property bool printErrors: false
    property bool watchChanges: false
    function text() {
        return Embedded.files[path.replace(/^.*\/reef\//, "")] ?? "";
    }
    function reload() {}
}
