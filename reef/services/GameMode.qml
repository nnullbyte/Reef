pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Hyprland
import Quickshell.Services.UPower

// Game mode (SURFACES.md → Dive → Game mode): Do not disturb, Keep awake, the performance
// power profile, and Hyprland's animations, blur and shadows off: each part as Settings →
// Apps → Dive chooses (dive.gameMode*).
//
// Before it changes anything it writes what was there to $XDG_STATE_HOME/reef/gamemode.json
// (atomically); turning it off puts exactly that back and removes the file. If the shell
// restarts or crashes meanwhile, the file is still there on the next start: game mode is
// on again (Keep awake and Hyprland's options are applied again, since a restart or a
// Hyprland reload loses them) and turning it off restores the saved state.
Singleton {
    id: root

    readonly property string stateHome: Quickshell.env("XDG_STATE_HOME") || (Quickshell.env("HOME") + "/.local/state")
    readonly property string path: stateHome + "/reef/gamemode.json"
    readonly property var options: Config.options.dive

    property bool active: false
    // What game mode changed and what was there before: { parts, dnd, keepAwake, profile, hypr: { animations, blur, shadow } }
    property var saved: null
    readonly property bool busy: reading.running

    readonly property bool hasPerformanceProfile: PowerProfiles.hasPerformanceProfile ?? false

    function toggle() {
        active ? disable() : enable();
    }

    function enable() {
        if (active || reading.running)
            return;
        reading.running = true;
    }

    function disable() {
        if (!active)
            return;
        const s = saved ?? {};
        const parts = s.parts ?? {};
        if (parts.dnd)
            Notifications.setDnd(!!s.dnd);
        if (parts.keepAwake && !s.keepAwake)
            KeepAwake.disable();
        if (parts.performance && s.profile !== undefined && s.profile !== null)
            PowerProfiles.profile = s.profile;
        if (parts.effects && s.hypr)
            _hypr(s.hypr.animations, s.hypr.blur, s.hypr.shadow);
        active = false;
        saved = null;
        Quickshell.execDetached(["rm", "-f", path]);
    }

    function _apply() {
        const parts = saved?.parts ?? {};
        if (parts.dnd)
            Notifications.setDnd(true);
        if (parts.keepAwake && !KeepAwake.active)
            KeepAwake.enable(0);
        if (parts.performance && hasPerformanceProfile)
            PowerProfiles.profile = PowerProfile.Performance;
        if (parts.effects)
            _hypr(false, false, false);
    }

    function _hypr(animations, blur, shadow) {
        const b = v => v ? "true" : "false";
        if (Hyprland.usingLua)
            Quickshell.execDetached(["hyprctl", "eval", `hl.config({ animations = { enabled = ${b(animations)} }, decoration = { blur = { enabled = ${b(blur)} }, shadow = { enabled = ${b(shadow)} } } })`]);
        else
            Quickshell.execDetached(["hyprctl", "--batch", `keyword animations:enabled ${animations ? 1 : 0} ; keyword decoration:blur:enabled ${blur ? 1 : 0} ; keyword decoration:shadow:enabled ${shadow ? 1 : 0}`]);
    }

    // Hyprland's current values, one JSON object per line.
    Process {
        id: reading
        command: ["sh", "-c", 'for o in animations:enabled decoration:blur:enabled decoration:shadow:enabled; do hyprctl getoption "$o" -j | tr -d "\\n"; echo; done']
        stdout: StdioCollector {
            onStreamFinished: {
                const v = text.trim().split("\n").map(l => {
                    try {
                        const o = JSON.parse(l);
                        return o.bool ?? (o.int !== undefined ? o.int !== 0 : true);
                    } catch (e) {
                        return true;
                    }
                });
                root.saved = {
                    time: Date.now(),
                    parts: {
                        dnd: root.options.gameModeDnd,
                        keepAwake: root.options.gameModeKeepAwake,
                        performance: root.options.gameModePerformance,
                        effects: root.options.gameModeEffects
                    },
                    dnd: Notifications.dnd,
                    keepAwake: KeepAwake.active,
                    profile: PowerProfiles.profile,
                    hypr: { animations: v[0] ?? true, blur: v[1] ?? true, shadow: v[2] ?? true }
                };
                // The file first: whatever happens next, it can be undone.
                root.active = true;
                file.setText(JSON.stringify(root.saved, null, 1));
                root._apply();
            }
        }
    }

    FileView {
        id: file
        path: root.path
        atomicWrites: true
        blockLoading: true      // read before anything can toggle game mode
        printErrors: false
        // Left over from before a restart or crash: game mode is still on.
        onLoaded: {
            if (root.active)
                return;
            try {
                const s = JSON.parse(text());
                if (!s?.parts)
                    return;
                root.saved = s;
                root.active = true;
                root._apply();
            } catch (e) {
                console.warn("GameMode: could not read", root.path, e);
            }
        }
    }
}
