pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Hyprland

// Keyboard layouts (Settings → Keyboard & shortcuts; the Status cay, the lock screen).
//
// The active one is read from `hyprctl devices -j` (the main keyboard) and kept current
// with Hyprland's activelayout event. The layouts Super+Space cycles through are Config
// keyboard.layouts; Reef applies them with `hyprctl eval` when they change and again after
// Hyprland reloads its config (which puts input.layout back). With none set, Hyprland's own
// config decides and Reef only reads what's active.
//
//   Keyboard.next()            the next layout (Super+Space)
//   Keyboard.add("es", "")     Keyboard.remove(1)     Keyboard.move(1, -1)
//   Keyboard.loadCatalog()     every xkb layout and variant, for Settings
Singleton {
    id: root

    // Hyprland's name for the active one: "English (US)".
    property string layout: ""
    // Its place in the list, and the list Hyprland has ("us,es").
    property int index: 0
    property var codes: []
    readonly property var configured: Config.options.keyboard.layouts ?? []
    readonly property int count: Math.max(codes.length, configured.length)
    readonly property bool multiple: count > 1

    // Two or three capitals: the layout's code ("US", "ES") when known, else from its name.
    readonly property string short: {
        const code = codes[index] ?? "";
        if (code !== "")
            return code.slice(0, 3).toUpperCase();
        return layout === "" ? "" : layout.replace(/[^A-Za-z]/g, "").slice(0, 2).toUpperCase();
    }

    function refresh() {
        if (!devices.running)
            devices.running = true;
    }

    function next() {
        Quickshell.execDetached(["hyprctl", "switchxkblayout", "all", "next"]);
    }
    function select(i) {
        Quickshell.execDetached(["hyprctl", "switchxkblayout", "all", String(i)]);
    }

    // ── the list (Config keyboard.layouts) ──────────────────────
    function _save(list) {
        Config.options.keyboard.layouts = list;
    }
    // The configured list, or what Hyprland has now (so the first edit starts from it).
    function _current() {
        if (configured.length > 0)
            return configured.map(l => ({ layout: l.layout, variant: l.variant ?? "" }));
        return codes.map((c, i) => ({ layout: c, variant: _variants[i] ?? "" }));
    }
    function add(code, variant) {
        const list = _current();
        if (!code || list.some(l => l.layout === code && (l.variant ?? "") === (variant ?? "")))
            return;
        list.push({ layout: code, variant: variant ?? "" });
        _save(list);
    }
    function remove(i) {
        const list = _current();
        if (list.length <= 1)
            return;
        list.splice(i, 1);
        _save(list);
    }
    function move(i, by) {
        const list = _current();
        const j = i + by;
        if (j < 0 || j >= list.length)
            return;
        const [l] = list.splice(i, 1);
        list.splice(j, 0, l);
        _save(list);
    }
    // A readable name: "Spanish", "English (US, intl.)".
    function nameOf(code, variant) {
        const key = code + (variant ? "(" + variant + ")" : "");
        return catalogNames[key] ?? (variant ? `${code.toUpperCase()} (${variant})` : code.toUpperCase());
    }

    function apply() {
        if (configured.length === 0)
            return;
        const lua = (s) => '"' + String(s).replace(/[\\"]/g, "") + '"';
        const layouts = configured.map(l => l.layout).join(",");
        const variants = configured.map(l => l.variant ?? "").join(",");
        const opts = Config.options.keyboard.options ?? "";
        const extra = opts !== "" ? `, kb_options = ${lua(opts)}` : "";  // i18n: keep
        applier.command = ["hyprctl", "eval", `hl.config({ input = { kb_layout = ${lua(layouts)}, kb_variant = ${lua(variants)}${extra} } })`];
        applier.running = true;
    }
    onConfiguredChanged: if (Config.loaded) apply()
    Connections {
        target: Config
        function onLoadedChanged() { if (Config.loaded) root.apply(); }
    }
    Process {
        id: applier
        stdout: StdioCollector {
            onStreamFinished: {
                if (text.trim() !== "" && text.trim() !== "ok")
                    console.warn("Keyboard: hyprctl eval:", text.trim());
                root.refresh();
            }
        }
    }

    // ── the xkb catalog, for Settings ───────────────────────────
    // [{ code, variant, name }], layouts first, then variants, from evdev.lst.
    property var catalog: []
    property var catalogNames: ({})
    function loadCatalog() {
        if (catalog.length === 0 && !lister.running)
            lister.running = true;
    }
    Process {
        id: lister
        command: ["sh", "-c", "cat /usr/share/X11/xkb/rules/evdev.lst 2>/dev/null || cat /usr/share/xkeyboard-config-2/rules/evdev.lst"]
        stdout: StdioCollector {
            onStreamFinished: {
                const out = [], names = {};
                let section = "";
                for (const line of text.split("\n")) {
                    const head = line.match(/^! (\w+)/);
                    if (head) {
                        section = head[1];
                        continue;
                    }
                    if (section === "layout") {
                        const m = line.match(/^\s+(\S+)\s+(.+)$/);
                        if (m) {
                            out.push({ code: m[1], variant: "", name: m[2].trim() });
                            names[m[1]] = m[2].trim();
                        }
                    } else if (section === "variant") {
                        const m = line.match(/^\s+(\S+)\s+(\S+):\s+(.+)$/);
                        if (m) {
                            out.push({ code: m[2], variant: m[1], name: m[3].trim() });
                            names[`${m[2]}(${m[1]})`] = m[3].trim();
                        }
                    }
                }
                root.catalogNames = names;
                root.catalog = out;
            }
        }
    }

    // ── reading what's active ───────────────────────────────────
    property var _variants: []
    Component.onCompleted: {
        refresh();
        if (Config.loaded)
            apply();
    }

    Process {
        id: devices
        command: ["hyprctl", "devices", "-j"]
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    const kbs = JSON.parse(text).keyboards ?? [];
                    const kb = kbs.find(k => k.main) ?? kbs[0];
                    if (!kb)
                        return;
                    root.layout = kb.active_keymap ?? "";
                    root.codes = String(kb.layout ?? "").split(",").map(s => s.trim()).filter(s => s !== "");
                    root._variants = String(kb.variant ?? "").split(",").map(s => s.trim());
                    root.index = Math.max(0, kb.active_layout_index ?? 0);
                } catch (e) {}
            }
        }
    }

    Connections {
        target: Hyprland
        function onRawEvent(event) {
            if (event.name === "activelayout") {
                // "keyboard-name,Layout name"; the index comes from a fresh read.
                const data = event.data;
                root.layout = data.slice(data.indexOf(",") + 1);
                root.refresh();
            } else if (event.name === "configreloaded") {
                root.apply();
                root.refresh();
            }
        }
    }
}
