pragma Singleton
import QtQuick
import Quickshell

// No icon theme on the login screen (sddm/): the home logo falls back to the Reef mark.
Singleton {
    readonly property string name: ""
    readonly property string prettyName: ""
    readonly property string logoPath: ""
}
