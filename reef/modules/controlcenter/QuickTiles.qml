pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Services.UPower
import qs.theme
import qs.services
import qs.modules

// The control center's quick toggles, shared by the control center and its edit state
// (TileEditor). Config controlCenter.tiles is the ones shown, in order; the rest wait in the
// editor's "Add tiles". Each tile is small (one of the four columns: the icon) or large (two:
// the icon, its label and a status line), from controlCenter.sizes or its default. Rows are
// packed four columns wide, the Pixel way.
Singleton {
    id: root

    readonly property var all: ["wifi", "bluetooth", "dnd", "nightLight", "darkMode", "micMute", "screenshot", "record", "keepAwake", "focus", "powerSaver", "performance", "colorPicker", "keyboard", "airplane", "coral"].concat(Object.keys(Mods.tiles))
    // Large unless resized.
    readonly property var largeByDefault: ["wifi", "bluetooth", "keepAwake", "focus", "record"]
    readonly property int columns: 4

    // The saved order, without unknown ids or repeats. Tiles left out are hidden.
    readonly property var order: {
        const saved = Array.from(Config.options.controlCenter.tiles).filter(t => all.includes(t));
        return saved.filter((t, i) => saved.indexOf(t) === i);
    }
    readonly property var hidden: all.filter(t => !order.includes(t))
    readonly property var sizes: Config.options.controlCenter.sizes ?? {}
    readonly property var rows: pack(order)

    function size(id) { return sizes[id] ?? (largeByDefault.includes(id) ? "large" : "small"); }
    function wide(id) { return size(id) === "large"; }
    function span(id) { return wide(id) ? 2 : 1; }

    // [[id, …], …]: a tile that doesn't fit in what's left of a row starts the next one.
    function pack(list) {
        const out = [];
        let row = [], used = 0;
        for (const id of list) {
            if (used + span(id) > columns) {
                out.push(row);
                row = [];
                used = 0;
            }
            row.push(id);
            used += span(id);
        }
        if (row.length)
            out.push(row);
        return out;
    }

    // Where each tile sits: { id: { row, col, span } }.
    function slots(list) {
        const out = {};
        pack(list).forEach((row, r) => {
            let c = 0;
            for (const id of row) {
                out[id] = { row: r, col: c, span: span(id) };
                c += span(id);
            }
        });
        return out;
    }

    function setOrder(list) {
        Config.options.controlCenter.tiles = list;
    }
    function setSize(id, s) {
        Config.options.controlCenter.sizes = Object.assign({}, sizes, { [id]: s });
    }
    function toggleSize(id) {
        setSize(id, wide(id) ? "small" : "large");
    }
    function add(id, at) {
        if (order.includes(id) || !all.includes(id))
            return;
        const o = order.slice();
        o.splice(at === undefined ? o.length : at, 0, id);
        setOrder(o);
    }
    function remove(id) {
        setOrder(order.filter(t => t !== id));
    }
    function reset() {
        Config.options.controlCenter.tiles = ["wifi", "bluetooth", "dnd", "nightLight", "darkMode", "micMute", "record", "screenshot", "keepAwake", "focus"];
        Config.options.controlCenter.sizes = {};
    }

    // A mod's tile: the object it made (docs/SDK.md → ReefTile), or null for Reef's own. One
    // that isn't in use is known only by its mod.json, so it isn't made for a list.
    function _mod(id) {
        return !Mods.tiles[id] ? null
            : order.includes(id) || Config.options.bar.lagoonTiles.includes(id) ? Mods.tile(id)
            : { icon: Mods.tiles[id].icon, title: Mods.tiles[id].label, subtitle: "", on: false, available: true };
    }

    function icon(id) {
        switch (id) {
        case "wifi": return Network.wired ? "lan" : Network.wifiEnabled ? "wifi" : "wifi_off";
        case "bluetooth": return "bluetooth";
        case "dnd": return "do_not_disturb_on";
        case "nightLight": return "nightlight";
        case "darkMode": return "dark_mode";
        case "screenshot": return "screenshot_region";
        case "record": return Recording.active ? "stop_circle" : "screen_record";
        case "micMute": return "mic_off";
        case "keepAwake": return "coffee";
        case "focus": return "self_improvement";
        case "powerSaver": return "battery_saver";
        case "performance": return "speed";
        case "colorPicker": return "colorize";
        case "keyboard": return "keyboard";
        case "airplane": return "flight";
        case "coral": return "graphic_eq";
        }
        return _mod(id)?.icon ?? "";
    }

    function label(id) {
        switch (id) {
        case "wifi": return Network.wired ? I18n.tr("Ethernet") : I18n.tr("Wi-Fi");
        case "bluetooth": return I18n.tr("Bluetooth");
        case "dnd": return I18n.tr("Do not disturb");
        case "nightLight": return I18n.tr("Night light");
        case "darkMode": return I18n.tr("Dark theme");
        case "screenshot": return I18n.tr("Screenshot");
        case "record": return I18n.tr("Screen record");
        case "micMute": return I18n.tr("Mute microphone");
        case "keepAwake": return I18n.tr("Keep awake");
        case "focus": return I18n.tr("Focus");
        case "powerSaver": return I18n.tr("Power saver");
        case "performance": return I18n.tr("Performance mode");
        case "colorPicker": return I18n.tr("Color picker");
        case "keyboard": return I18n.tr("Keyboard");
        case "airplane": return I18n.tr("Airplane mode");
        case "coral": return "Coral";
        }
        return _mod(id)?.title ?? "";
    }

    function sublabel(id) {
        switch (id) {
        case "wifi": return Network.shortLabel;
        case "bluetooth": return BluetoothState.label;
        case "keepAwake": return KeepAwake.active ? (KeepAwake.until > 0 ? I18n.tr("%1 left", KeepAwake.text) : I18n.tr("On")) : I18n.tr("Off");
        case "focus": return Focus.active ? `${Focus.phase === "focus" ? I18n.tr("Focus") : I18n.tr("Break")} · ${Focus.text}` : I18n.tr("%1 min", Config.options.focus.focusMinutes);
        case "record": return Recording.active ? Recording.text : I18n.tr("Off");
        case "darkMode": return Config.options.look.theme === "auto" ? I18n.tr("Automatic") : checked(id) ? I18n.tr("On") : I18n.tr("Off");
        case "keyboard": return Keyboard.layout || I18n.tr("Layout");
        case "coral": return I18n.tr("Ask by voice");
        case "colorPicker": return ColorPicker.hasColor ? ColorPicker.hex(ColorPicker.current) : I18n.tr("From the screen");
        case "dnd":
        case "nightLight":
        case "micMute":
        case "powerSaver":
        case "performance":
        case "airplane":
            return checked(id) ? I18n.tr("On") : I18n.tr("Off");
        }
        return _mod(id)?.subtitle ?? "";
    }

    function checked(id) {
        switch (id) {
        case "wifi": return Network.wired ? true : Network.wifiEnabled;
        case "bluetooth": return BluetoothState.enabled;
        case "dnd": return Notifications.dnd;
        case "nightLight": return NightLight.enabled;
        case "darkMode": return Colors.dark;
        case "micMute": return Audio.micMuted;
        case "record": return Recording.active;
        case "keepAwake": return KeepAwake.active;
        case "focus": return Focus.active;
        case "powerSaver": return Battery.powerSaver;
        case "performance": return Performance.active;
        case "airplane": return !Network.wired && !Network.wifiEnabled && (!BluetoothState.available || !BluetoothState.enabled);
        }
        return _mod(id)?.on ?? false;
    }

    function available(id) {
        switch (id) {
        case "bluetooth": return BluetoothState.available;
        case "powerSaver": return Battery.powerSaverAvailable;
        case "keyboard": return Keyboard.multiple;
        }
        return _mod(id)?.available ?? true;
    }

    function hasMenu(id) {
        return id === "wifi" || id === "bluetooth" || Mods.tiles[id]?.held === true;
    }

    // Tiles that act on the screen do it once the panel has slid away.
    function _afterClose(fn) {
        PanelState.closeAll();
        closeDelay.fn = fn;
        closeDelay.restart();
    }
    Timer {
        id: closeDelay
        property var fn: null
        interval: Motion.duration(Motion.spatialDefault)
        onTriggered: if (fn) fn()
    }

    function toggle(id) {
        switch (id) {
        case "wifi":
            Network.wired ? PanelState.open("wifi") : Network.setWifiEnabled(!Network.wifiEnabled);
            break;
        case "bluetooth": BluetoothState.toggle(); break;
        case "dnd": Notifications.setDnd(!Notifications.dnd); break;
        case "nightLight": NightLight.toggle(); break;
        case "darkMode": Config.options.look.theme = Colors.dark ? "light" : "dark"; break;
        case "screenshot": _afterClose(() => Screenshot.region()); break;
        case "record":
            if (Recording.active)
                Recording.stop();
            else
                _afterClose(() => Recording.toggle("screen"));
            break;
        case "micMute": Audio.toggleMicMute(); break;
        case "keepAwake": KeepAwake.toggle(0); break;
        case "focus": Focus.active ? Focus.stop() : Focus.start(0); break;
        case "powerSaver":
            PowerProfiles.profile = Battery.powerSaver ? PowerProfile.Balanced : PowerProfile.PowerSaver;
            break;
        case "performance": Config.options.performance.mode = Performance.active ? "off" : "on"; break;
        case "colorPicker": _afterClose(() => ColorPicker.pick()); break;
        case "keyboard": Keyboard.next(); break;
        case "airplane": {
            const on = !checked("airplane");
            Network.setWifiEnabled(!on);
            if (BluetoothState.available && BluetoothState.enabled === on)
                BluetoothState.toggle();
            break;
        }
        case "coral": _afterClose(() => Actions.run("coral")); break;
        default: Mods.tile(id)?.toggled();
        }
    }

    function openMenu(id) {
        if (Mods.tiles[id])
            Mods.tile(id).held();
        else if (hasMenu(id))
            PanelState.open(id);
    }
}
