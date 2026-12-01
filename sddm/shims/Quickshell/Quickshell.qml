pragma Singleton
import QtQuick

// The bits of Quickshell's `Quickshell` the lock screen uses, for the login screen (sddm/).
// The shell's files are under reef/ beside this folder.
QtObject {
    function shellPath(p) {
        return decodeURIComponent(Qt.resolvedUrl("../reef/" + p).toString().replace(/^file:\/\//, ""));
    }
    // No icon theme lookups here.
    function iconPath(name, check) {
        return "";
    }
    function env(name) {
        return "";
    }
}
