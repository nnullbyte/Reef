pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Hyprland

// Power and session actions (SURFACES.md → Power actions, Lock screen).
Singleton {
    id: root

    // What the power buttons may offer (the login screen asks SDDM; here, all of them).
    readonly property bool canSuspend: true
    readonly property bool canPowerOff: true
    readonly property bool canReboot: true

    function lock() {
        Lock.lock();
    }

    // Leaves Hyprland (hyprshutdown first, when it's installed, so apps close cleanly).
    function logout() {
        const exit = Hyprland.usingLua ? "hyprctl dispatch 'hl.dsp.exit()'" : "hyprctl dispatch exit";
        Quickshell.execDetached(["sh", "-c", `command -v hyprshutdown >/dev/null 2>&1 && hyprshutdown || ${exit}`]);
    }

    // Locks first (session.lockBeforeSleep) and sleeps once the lock covers every monitor.
    function suspend() {
        const sleep = () => Quickshell.execDetached(["systemctl", "suspend"]);
        if (Config.options.session.lockBeforeSleep && !Lock.locked)
            Lock.lockThen(sleep);
        else
            sleep();
    }

    function reboot() {
        Quickshell.execDetached(["systemctl", "reboot"]);
    }

    function poweroff() {
        Quickshell.execDetached(["systemctl", "poweroff"]);
    }
}
