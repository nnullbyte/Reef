pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Hyprland

// The keys Reef's actions are on, as the Hyprland config really binds them: hypr/reef.lua's
// defaults with the user's shellKeys moved or freed (hypr/check-binds.lua --json reads the
// config without Hyprland). Text that names a key asks here, so it never says a key the
// config doesn't use. Read at start and again when Hyprland reloads its config.
//
//   KeyBinds.of("editMode")       // "Super+Shift+E" (the first key), "" when it has none
//   KeyBinds.all("overview")      // "Super+O or Super+Tab"
//   text: KeyBinds.of("editMode") !== "" ? <a string with %1, given the key> : <one without>
Singleton {
    id: root

    property var actions: ({})      // action → ["SUPER + SHIFT + E", …]
    property bool loaded: false      // read once (even if it failed: then nothing has a key)

    // Display names for the parts Hyprland calls otherwise.
    readonly property var names: ({
            SUPER: "Super", WIN: "Super", LOGO: "Super", MOD4: "Super", SHIFT: "Shift", CTRL: "Ctrl", CONTROL: "Ctrl",
            ALT: "Alt", MOD1: "Alt", period: ".", comma: ",", slash: "/", backslash: "\\", minus: "-", equal: "=",
            space: "Space", Return: "Enter", Escape: "Esc", Tab: "Tab", Print: "Print", Delete: "Delete", BackSpace: "Backspace",
            SUPER_L: "Super", SUPER_R: "Super"
        })
    function pretty(key) {
        return String(key).split("+").map(p => p.trim()).filter(p => p !== "")
            .map(p => names[p] ?? names[p.toUpperCase()] ?? (p.length === 1 ? p.toUpperCase() : p)).join("+");
    }
    function of(action) {
        const k = actions[action]?.[0];
        return k ? pretty(k) : "";
    }
    function all(action) {
        return (actions[action] ?? []).map(pretty).join(" " + I18n.tr("or") + " ");
    }

    function refresh() {
        reader.running = true;
    }
    Component.onCompleted: refresh()

    Process {
        id: reader
        property string out: ""
        // The lister next to this shell (a checkout, or Reef's folder), else the one the Hyprland
        // config links as reef-shell, else the installed one.
        command: ["sh", "-c", "cfg=\"${XDG_CONFIG_HOME:-$HOME/.config}/hypr\"; "
            + "for s in \"$1\" \"$cfg/reef-shell/check-binds.lua\" /usr/share/reef/hypr/check-binds.lua; do "
            + "[ -f \"$s\" ] && exec lua \"$s\" \"$cfg\" --json; done; exit 1", "sh", Quickshell.shellPath("../hypr/check-binds.lua")]
        stdout: SplitParser {
            splitMarker: ""
            onRead: d => reader.out += d
        }
        onStarted: out = ""
        onExited: code => {
            if (code === 0) {
                try {
                    root.actions = JSON.parse(out);
                } catch (e) {}
            }
            root.loaded = true;
        }
    }

    Connections {
        target: Hyprland
        function onRawEvent(event) {
            if (event.name === "configreloaded")
                root.refresh();
        }
    }
}
