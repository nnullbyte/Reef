pragma Singleton
import QtQuick
import Quickshell

// The color scheme on the login screen (sddm/): the one Reef exported (services/GreeterExport:
// the desktop's, or one made from the login screen's own wallpaper), else the reference
// scheme in tokens.
Singleton {
    readonly property var scheme: Config.exported.scheme ?? null
    readonly property bool busy: false
}
