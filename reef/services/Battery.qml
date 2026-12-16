pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Services.UPower
import qs.theme
import "battery.js" as B

// The system battery (UPower display device). `present` is false on desktops.
Singleton {
    id: root

    readonly property var device: UPower.displayDevice
    readonly property bool present: device.isLaptopBattery
    // 0..1 (Quickshell may report 0..100 on some versions)
    readonly property real level: device.percentage > 1 ? device.percentage / 100 : device.percentage
    readonly property bool charging: device.state === UPowerDeviceState.Charging || device.state === UPowerDeviceState.PendingCharge
    readonly property bool full: device.state === UPowerDeviceState.FullyCharged
    // Running on the battery (no charger), as UPower says.
    readonly property bool unplugged: present && UPower.onBattery
    readonly property string percent: `${Math.round(level * 100)}%`

    // Settings → Power & performance → Low battery
    readonly property bool low: present && !charging && !full && level <= Config.options.battery.lowLevel
    readonly property bool critical: low && level <= Config.options.battery.criticalLevel

    // True for a moment after the charger is plugged in (activity-notice).
    property bool chargingNotice: false

    readonly property bool powerSaverAvailable: PowerProfiles.profile !== undefined
    readonly property bool powerSaver: PowerProfiles.profile === PowerProfile.PowerSaver
    function usePowerSaver() {
        PowerProfiles.profile = PowerProfile.PowerSaver;
    }

    // The power mode (power-profiles-daemon): "saver" | "balanced" | "performance".
    readonly property bool hasPerformance: PowerProfiles.hasPerformanceProfile ?? false
    readonly property string profile: PowerProfiles.profile === PowerProfile.PowerSaver ? "saver"
        : PowerProfiles.profile === PowerProfile.Performance ? "performance" : "balanced"
    function setProfile(name) {
        PowerProfiles.profile = name === "saver" ? PowerProfile.PowerSaver
            : name === "performance" ? PowerProfile.Performance : PowerProfile.Balanced;
    }

    // Time to empty (unplugged) or to full (charging), in plain words; "" when UPower can't tell.
    readonly property real secondsLeft: charging ? (device.timeToFull ?? 0) : (device.timeToEmpty ?? 0)
    readonly property string timeLeft: {
        const s = secondsLeft;
        if (!present || full || s <= 0)
            return "";
        const h = Math.floor(s / 3600), m = Math.round((s % 3600) / 60);
        const t = h > 0 ? I18n.tr("%1 h %2 min", h, m) : I18n.tr("%1 min", m);
        return charging ? I18n.tr("%1 until full", t) : I18n.tr("%1 left", t);
    }
    readonly property string stateText: !present ? I18n.tr("No battery") : full ? I18n.tr("Fully charged")
        : charging ? I18n.tr("Charging") : unplugged ? I18n.tr("On battery") : I18n.tr("Plugged in")

    readonly property string icon: B.icon(present, full, charging, level)

    readonly property string label: present ? I18n.tr("Battery %1", percent) + (charging ? I18n.tr(", charging") : "") : I18n.tr("No battery")

    onChargingChanged: {
        if (charging && _armed) {
            chargingNotice = true;
            noticeTimer.restart();
        } else if (!charging) {
            chargingNotice = false;
        }
    }

    // UPower reports its state right after start; that isn't "plugged in".
    property bool _armed: false
    Timer {
        running: true
        interval: Tokens.activityNotice
        onTriggered: root._armed = true
    }

    Timer {
        id: noticeTimer
        interval: Tokens.activityNotice
        onTriggered: root.chargingNotice = false
    }
}
