pragma Singleton
import QtQuick
import Quickshell

// Clock on the login screen (sddm/): no alarms or timers ring there, so the Pearl's beat
// (services/Clock → beat) never fires. 24-hour unless the exported bar clock says otherwise.
Singleton {
    signal beat
    readonly property bool twelveHour: /a/i.test(Config.options.bar?.clockFormat ?? "")
}
