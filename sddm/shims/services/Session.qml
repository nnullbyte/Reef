pragma Singleton
import QtQuick
import Quickshell

// Power on the login screen (sddm/): SDDM's, and only what it allows.
Singleton {
    readonly property bool _sddm: typeof sddm !== "undefined"
    readonly property bool canSuspend: _sddm && sddm.canSuspend
    readonly property bool canPowerOff: _sddm && sddm.canPowerOff
    readonly property bool canReboot: _sddm && sddm.canReboot
    function lock() {}
    function logout() {}
    function suspend() {
        sddm.suspend();
    }
    function reboot() {
        sddm.reboot();
    }
    function poweroff() {
        sddm.powerOff();
    }
}
