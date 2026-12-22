import QtQuick
import Quickshell
import Quickshell.Io
import qs.services

// One mod's door to the system (docs/SDK.md), sdk 1. The shell makes one per enabled mod and
// hands it to every piece the mod adds (`mod` on ReefWidget, ReefCay and ReefTile). Anything
// beyond drawing goes through here, and each call checks a permission the mod's mod.json
// declares; a call it didn't declare fails (the callback gets ok = false) and is logged.
//
//   mod.get("city", "Lisbon"); mod.set("city", "Porto")   // its own settings (config.json in its folder)
//   mod.tr("Hello")                                         // its own i18n/<lang>.json
//   mod.run(["playerctl", "next"], (ok, out) => …)          // "process"
//   mod.fetch("https://api.example.com/x", (ok, body) => …) // "network": ["api.example.com"]
//   mod.notify("Done")                                      // "notify"
//   mod.open("https://example.com")                         // "open"
//
// QML can't be sandboxed (any file can make its own Process), so this is the contract the
// store's checks hold mods to, not a wall: a mod that goes around it isn't listed.
QtObject {
    id: root

    required property string modId
    required property string dir          // ~/.local/share/reef/mods/<id>
    property var manifest: ({})            // mod.json
    readonly property var permissions: manifest.permissions ?? {}
    readonly property string name: manifest.name ?? modId

    function allowed(what) {
        return !!permissions[what];
    }
    function _refuse(what, cb) {
        console.warn("mod " + modId + ": needs the \"" + what + "\" permission");
        if (cb)
            cb(false, "needs the " + what + " permission");
        return false;
    }

    // ── its settings ─────────────────────────────────────────────
    property var _config: ({})
    property FileView _configFile: FileView {
        // Read before any piece runs: a set() before it loaded would write over what was saved.
        path: root.dir + "/config.json"
        atomicWrites: true
        blockLoading: true
        printErrors: false
        onLoaded: {
            try {
                root._config = JSON.parse(text());
            } catch (e) {
                root._config = {};
            }
        }
    }
    function get(key, fallback) {
        return _config[key] ?? fallback;
    }
    function set(key, value) {
        const c = Object.assign({}, _config);
        c[key] = value;
        _config = c;
        _configFile.setText(JSON.stringify(c, null, 1));
    }

    // ── its strings ──────────────────────────────────────────────
    property var _strings: ({})
    property FileView _stringsFile: FileView {
        path: I18n.language === "en" ? "" : root.dir + "/i18n/" + I18n.language + ".json"
        printErrors: false
        onLoaded: {
            try {
                root._strings = JSON.parse(text());
            } catch (e) {
                root._strings = {};
            }
        }
        onPathChanged: root._strings = {}
    }
    function tr(text, ...args) {
        let s = _strings[text] || text;
        args.forEach((a, i) => s = s.split("%" + (i + 1)).join(String(a)));
        return s;
    }

    // ── the system, by permission ────────────────────────────────
    property Component _proc: Component {
        Process {
            id: proc
            property var done: null
            property int code: 0
            property int ends: 0
            property bool began: false
            onStarted: began = true
            onRunningChanged: if (!running && !began) {     // no such command
                done?.(false, "");
                destroy();
            }
            stdout: StdioCollector {
                id: said
                onStreamFinished: proc.finish()
            }
            onExited: c => {
                code = c;
                finish();
            }
            // Its output may end after it does: both, then the answer.
            function finish() {
                if (++ends < 2)
                    return;
                done?.(code === 0, said.text);
                destroy();
            }
        }
    }
    function _spawn(command, cb) {
        const p = _proc.createObject(root, { command: command, done: cb ?? null });
        p.running = true;
    }

    function run(command, cb) {
        if (!allowed("process"))
            return _refuse("process", cb);
        _spawn(command, cb);
        return true;
    }

    function fetch(url, cb) {
        const hosts = Array.from(permissions.network ?? []);     // a QML list, not a JS array
        const m = /^https:\/\/([^/:?#]+)/.exec(String(url));
        if (!m || !hosts.some(h => m[1] === h || m[1].endsWith("." + h)))
            return _refuse("network", cb);
        _spawn(["curl", "-fsSL", "-m", "20", "--proto", "=https", String(url)], cb);
        return true;
    }

    function notify(text) {
        if (!allowed("notify"))
            return _refuse("notify");
        Toasts.show({ text: name + ": " + text, icon: manifest.icon ?? "extension" });
        return true;
    }

    function open(url) {
        if (!allowed("open"))
            return _refuse("open");
        Qt.openUrlExternally(url);
        return true;
    }
}
