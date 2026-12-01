pragma Singleton
import QtQuick
import Quickshell
import qs.theme

// The Island's state on the login screen (sddm/): no activities, and the Island's resting
// pill where the bar would put it, for the Pearl to drop out of as it does on the lock screen.
Singleton {
    readonly property string activity: ""
    readonly property string secondaryActivity: ""
    readonly property var activities: []
    readonly property var settings: ({ media: false })
    function byKey(key) {
        return null;
    }
    function bodyRect(screen, screenWidth) {
        return { x: (screenWidth - Tokens.islandCollapsedWidth) / 2, y: Tokens.space2, w: Tokens.islandCollapsedWidth, h: Tokens.islandCollapsedHeight };
    }
}
