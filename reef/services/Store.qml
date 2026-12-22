pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io

// The Store (modules/store/StoreApp; the catalog is nnullbyte/ReefStore on GitHub). The list
// is fetched when the app opens and never in between; everything else happens on a press.
// scripts/store.py does the downloading: each file is checked against the catalog's sha256
// before it's kept, and what's installed is recorded in ~/.local/share/reef/store.json, so
// Remove takes away exactly that.
//
// Trying a preset puts it on the desktop with your config set aside next to it. Go back
// brings it back (so does a restart in between), and Keep installs the preset.
Singleton {
    id: root

    readonly property string url: Quickshell.env("REEF_STORE_URL") || "https://nnullbyte.github.io/ReefStore/index.json"
    readonly property string cache: Config.cacheDir + "/store/index.json"
    readonly property string record: Config.dataDir + "/store.json"
    readonly property string wallpaperDir: Config.options.store.wallpaperFolder.replace(/^~/, Quickshell.env("HOME"))

    // ── the app ──
    property bool appOpen: false
    property string page: "preset"           // preset | wallpaper | installed
    property string shown: ""                // the item whose own page is open
    function open(where) {
        if (where)
            page = where;
        shown = "";
        appOpen = true;
        refresh();
    }
    function close() {
        appOpen = false;
    }
    onPageChanged: if (appOpen) _previews()

    // ── the catalog ──
    property var items: []                   // index.json's items
    property var installed: ({})             // { "<id>": { kind, name, author, version, file } }
    property var previews: ({})              // { "<id>": its picture, on this computer }
    property bool offline: false
    property date fetched: new Date(0)
    property string error: ""
    readonly property bool loading: _job?.verb === "index"
    readonly property var updates: items.filter(i => installed[i.id] && installed[i.id].version !== i.version)

    function byId(id) {
        return items.find(i => i.id === id) ?? null;
    }
    function refresh() {
        _run("index", "", [url, cache, record], r => {
            items = r.items;
            installed = r.installed;
            offline = r.offline;
            fetched = new Date(r.time * 1000);
            _previews();
        });
    }
    function _previews() {
        for (const kind of page === "installed" ? ["preset", "wallpaper"] : [page])
            if (items.some(i => i.kind === kind && !previews[i.id]))
                _run("previews", "", [cache, Config.cacheDir + "/store/previews", kind], r => previews = Object.assign({}, previews, r.previews));
    }

    // ── installing ──
    function get(id, then) {
        _run("get", id, [cache, id, record, Presets.storeDir, wallpaperDir], r => {
            installed = r.installed;
            if (byId(id)?.kind === "preset")
                Presets.refresh();
            then?.(r.file);
        });
    }
    function remove(id) {
        if (inUse(id))
            Config.options.look.wallpaper = "";
        _run("remove", id, [record, id], r => {
            installed = r.installed;
            Presets.refresh();
        });
    }
    function inUse(id) {
        return installed[id]?.kind === "wallpaper" && Config.options.look.wallpaper === installed[id].file;
    }
    // A wallpaper goes on the desktop, a preset over the whole setup.
    function use(id) {
        if (installed[id].kind === "wallpaper")
            Config.options.look.wallpaper = installed[id].file;
        else
            Presets.load(installed[id].file);
    }

    // ── trying a preset ──
    property string trying: ""               // its id
    readonly property string _aside: Config.path + ".before-try"
    // Through a symlink, so a config kept with dotfiles stays one.
    readonly property var _restore: ["sh", "-c", '[ ! -e "$1" ] || mv "$1" "$(readlink -f "$2")"', "sh", _aside, Config.path]
    function tryPreset(id) {
        const dir = Config.cacheDir + "/store/try";
        _run("fetch", id, [cache, id, dir], r => {
            _mv(["cp", Config.path, _aside], () => {
                trying = id;
                Presets.run(["load", r.file, Config.path, dir].concat(Quickshell.screens.map(s => s.name)), () => {});
                // Aside for the desktop, when an Island is there to ask about it.
                if (Monitors.showing("island") !== "")
                    appOpen = false;
            });
        });
    }
    function goBack() {
        _mv(_restore, () => trying = "");
    }
    function keep() {
        get(trying, file => {
            trying = "";
            Presets.load(file);
            _mv(["rm", "-f", _aside], null);
        });
    }
    Process {
        id: mover
        property var then: null
        onExited: code => {
            if (code === 0)
                then?.();
        }
    }
    function _mv(command, then) {
        mover.then = then;
        mover.command = command;
        mover.running = true;
    }
    // Reef stopped while a preset was being tried: the config that was set aside comes back.
    Component.onCompleted: _mv(_restore, null)

    // ── one helper at a time, queued ──
    property real progress: 0
    property var _job: null
    property var _queue: []
    readonly property string downloading: _job?.id ?? ""
    // The item is downloading, or waits its turn.
    function busy(id) {
        return _job?.id === id || _queue.some(j => j.id === id);
    }
    function cancel(id) {
        _queue = _queue.filter(j => j.id !== id);
        if (_job?.id === id)
            helper.running = false;
    }
    function _run(verb, id, args, then) {
        _queue = _queue.concat([{ verb: verb, id: id, args: args, then: then }]);
        if (!_job)
            _next();
    }
    function _failed(why) {
        error = I18n.tr("That didn't work: %1", why);
        if (!appOpen)
            Toasts.show({ text: error, icon: "error" });
    }
    function _next() {
        _job = _queue[0] ?? null;
        _queue = _queue.slice(1);
        if (!_job)
            return;
        progress = 0;
        error = "";
        helper.answer = null;
        helper.exited = false;
        helper.command = ["python3", "-I", Quickshell.shellPath("scripts/store.py"), _job.verb].concat(_job.args);
        helper.running = true;
    }
    Process {
        id: helper
        property var answer: null
        property bool exited: false
        stdout: SplitParser {
            onRead: line => {
                const r = JSON.parse(line);
                if (r.progress !== undefined)
                    root.progress = r.progress;
                else
                    helper.answer = r;
                if (helper.answer && helper.exited)
                    helper.finish();
            }
        }
        // Its answer may come just after it exits; one that was cancelled gives none.
        onExited: code => {
            exited = true;
            if (answer || code !== 0)
                finish();
        }
        function finish() {
            const job = root._job;
            root._job = null;
            if (answer?.ok)
                job.then(answer);
            else if (answer)
                root._failed(answer.error);
            if (!root._job)
                root._next();
        }
    }
}
