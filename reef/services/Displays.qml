pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Hyprland
import qs.theme

// Turning displays off and on (Settings → Displays → "Use this display").
//
// Every output Hyprland knows, the turned-off ones too (`hyprctl monitors all`), so a
// display that's off can be turned back on from Settings. Off is Config monitors.<name>.disabled;
// Reef applies it with `hyprctl eval 'hl.monitor({ output = …, disabled = true })'` when it
// starts, when the setting changes and after Hyprland reloads its config. Turning one back
// on reloads Hyprland's config, which brings every display back with its own rule, and Reef
// then turns the others off again. The last display in use can't be turned off.
//
//   Displays.outputs              [{ name, model, width, height, disabled }]
//   Displays.setEnabled(name, on)
//   Displays.canDisable(name)
Singleton {
    id: root

    property var outputs: []
    readonly property var inUse: outputs.filter(o => !o.disabled)

    function canDisable(name) {
        return inUse.length > 1 || !inUse.some(o => o.name === name);
    }

    function setEnabled(name, on) {
        if (!on && !canDisable(name))
            return;
        const was = Config.monitor(name).disabled;
        Config.setMonitor(name, "disabled", !on);
        if (on && was)
            Quickshell.execDetached(["hyprctl", "reload"]);
        else
            apply();
    }

    // Turns off what the config says is off (never the last display in use).
    function apply() {
        if (!Config.loaded)
            return;
        // Turning one off twice is harmless, so after a reload this needn't know which are
        // on again; one display always stays in use.
        const names = outputs.map(o => o.name);
        const off = names.filter(n => Config.monitor(n).disabled).slice(0, Math.max(0, names.length - 1));
        for (const name of off) {
            const lua = `hl.monitor({ output = "${name.replace(/[\\"]/g, "")}", disabled = true })`;
            Quickshell.execDetached(["hyprctl", "eval", lua]);
        }
        refreshSoon.restart();
    }

    function refresh() {
        if (!lister.running)
            lister.running = true;
    }

    Process {
        id: lister
        command: ["hyprctl", "monitors", "all", "-j"]
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    const list = JSON.parse(text).map(m => ({
                                name: m.name,
                                model: [m.make, m.model].filter(s => s).join(" "),
                                width: m.width,
                                height: m.height,
                                disabled: !!m.disabled
                            }));
                    const first = root.outputs.length === 0;
                    root.outputs = list;
                    if (first)
                        root.apply();
                } catch (e) {}
            }
        }
    }
    // Hyprland takes a moment to act on an eval or a reload.
    Timer {
        id: refreshSoon
        interval: Tokens.springs.spatialDefault.duration
        onTriggered: root.refresh()
    }

    Component.onCompleted: refresh()
    Connections {
        target: Config
        function onLoadedChanged() { if (Config.loaded) root.apply(); }
    }
    Connections {
        target: Hyprland
        function onRawEvent(event) {
            if (event.name === "configreloaded") {
                root.refresh();
                applyAfterReload.restart();
            } else if (event.name === "monitoradded" || event.name === "monitorremoved" || event.name === "monitoraddedv2" || event.name === "monitorremovedv2") {
                refreshSoon.restart();
            }
        }
    }
    Timer {
        id: applyAfterReload
        interval: Tokens.springs.spatialDefault.duration
        onTriggered: root.apply()
    }
}
