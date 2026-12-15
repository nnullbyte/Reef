pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Hyprland
import qs.theme

// Hyprland follows Reef's colors (Settings → Look → "Color Hyprland's borders").
// Reef's Hyprland config (hypr/config/modules/colors.lua) defines a Lua global,
// reef_apply_colors(mode, roles), that sets the window borders, shadows and groupbar.
// When the scheme or light/dark changes, Reef calls it through `hyprctl eval` once the
// crossfade has settled, so Hyprland recolors live with no config reload. With another
// Hyprland config the guard makes the call do nothing. At Hyprland start the config
// reads ~/.cache/reef/scheme.json itself.
//
// Frosted apps (Settings → Look → Transparency: Frosted): the same way, look.lua's
// reef_frost_apps(on) makes every window see-through over the blur, applied when it
// changes, at start and after Hyprland reloads its config (which puts the opacity back).
Singleton {
    id: root

    readonly property bool enabled: Config.options.look.themeHyprland
    // The roles Hyprland uses (keep in step with colors.lua).
    readonly property var roles: ["primary", "secondary", "tertiary", "surface", "surfaceContainer", "surfaceContainerHigh", "outline", "outlineVariant", "onSurface", "onSurfaceVariant"]

    function apply() {
        if (!enabled)
            return;
        const pairs = roles.map(r => `${r} = "${String(Colors.role(r)).replace("#", "").slice(-6)}"`);
        const lua = `if reef_apply_colors then reef_apply_colors("${Colors.mode}", { ${pairs.join(", ")} }) end`;
        proc.command = ["hyprctl", "eval", lua];
        proc.running = true;
    }

    readonly property bool frostApps: Colors.frosted && Config.options.look.frostedApps
    function applyFrost() {
        Quickshell.execDetached(["hyprctl", "eval", `if reef_frost_apps then reef_frost_apps(${frostApps}) end`]);
    }
    onFrostAppsChanged: applyFrost()

    // Shape (Settings → Look): Squared windows too, at radius-squared.
    readonly property bool squared: Tokens.squared
    function applyShape() {
        const r = squared ? String(Tokens.rawRadiusSquared) : "nil";
        // Detached, so a call made while the last one still runs isn't dropped (a Process
        // ignores running = true while it runs; startup asks more than once).
        Quickshell.execDetached(["hyprctl", "eval", `if reef_set_rounding then reef_set_rounding(${r}) end`]);
    }
    onSquaredChanged: applyShape()
    Connections {
        target: Hyprland
        function onRawEvent(event) {
            if (event.name === "configreloaded") {
                root.applyFrost();
                root.applyShape();
                settle.restart();
            }
        }
    }
    Process {
        id: shapeProc
        stdout: StdioCollector {
            onStreamFinished: if (text.trim() !== "ok" && text.trim() !== "") console.warn("CompositorTheme: hyprctl eval:", text.trim())
        }
    }
    Process {
        id: frostProc
        stdout: StdioCollector {
            onStreamFinished: if (text.trim() !== "ok" && text.trim() !== "") console.warn("CompositorTheme: hyprctl eval:", text.trim())
        }
    }

    onEnabledChanged: if (enabled) settle.restart()
    Connections {
        target: Colors
        function on_TargetChanged() { settle.restart(); }
        function onModeChanged() { settle.restart(); }
    }
    // After the effects-slow crossfade, so Hyprland gets the colors Reef ends on.
    Timer {
        id: settle
        interval: Motion.duration(Motion.effectsSlow) * 2
        onTriggered: {
            root.apply();
            root.applyShape();
        }
    }
    // Once at start: Reef's scheme may differ from the cache Hyprland read.
    Component.onCompleted: {
        settle.restart();
        if (Config.loaded) {
            applyFrost();
            applyShape();
        }
    }
    Connections {
        target: Config
        function onLoadedChanged() { if (Config.loaded) { root.applyFrost(); root.applyShape(); } }
    }

    Process {
        id: proc
        stdout: StdioCollector {
            onStreamFinished: if (text.trim() !== "ok" && text.trim() !== "") console.warn("CompositorTheme: hyprctl eval:", text.trim())
        }
    }
}
