pragma Singleton
import QtQuick
import Quickshell
import "defaults.js" as Defaults

// Settings on the login screen (sddm/). SDDM can't read ~/.config/reef, so Reef writes what
// the login screen needs to theme.conf.user (services/GreeterExport) as `options`: base64
// JSON { options, scheme, people }. Missing keys fall back to Reef's defaults (defaults.js,
// made from services/Config.qml by the build).
Singleton {
    id: root

    readonly property bool loaded: true
    readonly property string cacheDir: ""
    // { options: {…}, scheme: {…} | null, people: { "<login>": { name, avatar } } }
    readonly property var exported: _read()
    readonly property var options: _merge(Defaults.options, exported.options ?? {})
    // The wallpaper Reef exported (its own when none was chosen), as the shell's Config.wallpaper.
    readonly property string wallpaper: options.look?.wallpaper ?? ""
    // Always a picture here: Reef exports a moving wallpaper's still frame.
    readonly property string wallpaperImage: wallpaper

    function monitor(name) {
        return { showBar: true, showIsland: true, showCorners: true, showWidgets: true, barPosition: "bottom", disabled: false };
    }
    function widgets(name) {
        return null;
    }

    function _read() {
        try {
            const raw = typeof config === "undefined" ? "" : String(config.options ?? "");
            if (raw === "")
                return {};
            return JSON.parse(_base64(raw));
        } catch (e) {
            console.warn("Reef: can't read the exported settings:", e);
            return {};
        }
    }
    // base64 of UTF-8 text → the text.
    function _base64(text) {
        const abc = "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/";
        let bits = 0, n = 0, out = "";
        for (const c of text.replace(/[^A-Za-z0-9+/]/g, "")) {
            bits = (bits << 6 | abc.indexOf(c)) & 0xffffff;
            n += 6;
            if (n >= 8) {
                n -= 8;
                out += "%" + ((bits >> n) & 255).toString(16).padStart(2, "0");
            }
        }
        return decodeURIComponent(out);
    }
    // Defaults with `over` on top (objects merged, everything else replaced).
    function _merge(base, over) {
        if (base === null || typeof base !== "object" || Array.isArray(base))
            return over === undefined ? base : over;
        const out = {};
        for (const k of Object.keys(base))
            out[k] = _merge(base[k], over?.[k]);
        for (const k of Object.keys(over ?? {}))
            if (!(k in out))
                out[k] = over[k];
        return out;
    }
}
