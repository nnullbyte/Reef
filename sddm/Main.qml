import QtQuick
import "reef/theme"
import "reef/modules/lock"

// Reef's login screen: the lock screen itself (reef/modules/lock/LockSurface), copied here
// by reef/scripts/build-sddm.py with SDDM behind its services (sddm/shims): the password
// logs in, the pills add who and which session, and the look is what Reef exported to
// theme.conf.user. SDDM shows one of these on every screen.
Item {
    id: root

    width: 1920
    height: 1080

    Rectangle {
        anchors.fill: parent
        color: Colors.surface
    }
    LockSurface {
        anchors.fill: parent
        focus: true
        screenName: "sddm"
    }
}
