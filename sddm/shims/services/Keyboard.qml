pragma Singleton
import QtQuick
import Quickshell

// Keyboard layouts on the login screen (sddm/): SDDM's `keyboard` (its layouts come from
// the display server SDDM runs, set in sddm.conf / the X or Wayland keyboard config).
Singleton {
    id: root

    readonly property bool _has: typeof keyboard !== "undefined" && keyboard !== null
    readonly property var _layouts: _has ? keyboard.layouts : []
    readonly property int index: _has ? keyboard.currentLayout : 0
    readonly property int count: _layouts.length
    readonly property bool multiple: count > 1
    readonly property string layout: _layouts[index]?.longName ?? ""
    readonly property string short: (_layouts[index]?.shortName ?? "").slice(0, 3).toUpperCase()

    function next() {
        if (multiple)
            keyboard.currentLayout = (index + 1) % count;
    }
}
