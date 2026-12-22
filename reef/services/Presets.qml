pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io

// Presets (Settings → Presets): whole setups (bars, widgets, colors, the wallpaper and the
// rest of the shell's look and behavior) saved as one `.reefpreset` file each in
// ~/.config/reef/presets, with the wallpaper inside it. Loading one writes the config, which
// Config reloads live, and restores the wallpaper from the file when this computer doesn't
// have it (into ~/Pictures/Wallpapers). Personal and machine-specific settings stay as they
// are (scripts/presets.py → PERSONAL). The file work is done by scripts/presets.py.
Singleton {
    id: root

    readonly property string dir: Config.dir + "/presets"
    readonly property string storeDir: Config.dataDir + "/presets"      // the Store's (services/Store)
    readonly property string wallpaperDir: (Quickshell.env("HOME") ?? "") + "/Pictures/Wallpapers"
    readonly property string script: Quickshell.shellPath("scripts/presets.py")

    // [{ file, name, created, wallpaperName, wallpaperPath, palette }], newest first.
    property var presets: []
    property bool busy: false
    // The last thing that went wrong ("" when the last action worked), for the page to show.
    property string error: ""
    signal done(string action, var result)

    function refresh() {
        run(["list", dir, storeDir], r => presets = r.presets ?? []);
    }
    function save(name) {
        run(["save", name.trim() || "My setup", Config.path, dir], () => refresh(), "save");
    }
    function load(file) {
        run(["load", file, Config.path, wallpaperDir].concat(Quickshell.screens.map(s => s.name)), () => {}, "load");
    }
    function importFile(path) {
        run(["import", path, dir], () => refresh(), "import");
    }
    function exportTo(file, folder) {
        run(["export", file, folder], () => {}, "export");
    }
    function remove(file) {
        run(["delete", file], () => refresh(), "delete");
    }

    // One command at a time, queued.
    property var _queue: []
    function run(args, then, action) {
        _queue = _queue.concat([{ args: args, then: then, action: action ?? "" }]);
        if (!proc.running)
            _next();
    }
    function _next() {
        if (_queue.length === 0) {
            busy = false;
            return;
        }
        const job = _queue[0];
        _queue = _queue.slice(1);
        busy = true;
        proc._job = job;
        proc._got = false;
        proc._exited = false;
        proc.command = ["python3", "-I", script].concat(job.args);
        proc.running = true;
    }
    Process {
        id: proc
        property var _job: null
        // The next command starts once this one has both answered and exited.
        property bool _got: false
        property bool _exited: false
        stdout: StdioCollector {
            onStreamFinished: {
                let r = null;
                try {
                    r = JSON.parse(text.trim().split("\n").pop());
                } catch (e) {
                    r = { ok: false, error: "the preset helper didn't answer" };
                }
                root.error = r.ok ? "" : (r.error ?? "something went wrong");
                const job = proc._job;
                if (r.ok && job?.then)
                    job.then(r);
                if (job?.action)
                    root.done(job.action, r);
                proc._got = true;
                if (proc._exited)
                    root._next();
            }
        }
        onExited: {
            _exited = true;
            if (_got)
                root._next();
        }
    }

    Component.onCompleted: refresh()
}
