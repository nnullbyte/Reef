pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import qs.theme
import qs.sdk

// Make your own (screens/Maker): describe a widget or a cay in edit mode and Coral writes it as
// a mod. It works in a folder of its own (~/.cache/reef/maker) in a session of its own with
// Coral's daemon: it may edit files there, and everything else it asks for is refused. Each
// version goes through the Store's rules (scripts/maker.py) and is compiled before it shows; what's
// wrong goes back to Coral, up to three times. A version runs without the permissions it asks
// for until you allow them. Saved, it's a mod like any other, which runs unsigned only as saved
// (Mods.made).
//
//   Maker.start("cay"); Maker.ask("The moon's phase"); Maker.undo(); Maker.save(id => …)
//   Maker.change("made.x1")        // a saved one, from Settings → Mods
Singleton {
    id: root

    readonly property bool ready: Coral.agentAvailable
    // The panel shows (modules/editmode/EditMode). Closing it keeps the draft; discard() drops it.
    property bool open: false
    property string kind: "widget"       // widget | cay
    readonly property string section: kind === "cay" ? "bar" : "home"   // of edit mode, where it shows
    property string size: "medium"
    // [{ ask, text, steps: [{ icon, text, keep }], error }]
    property var turns: []
    property bool busy: false
    property string now: ""              // what Coral is doing
    // The versions that passed: [{ n, dir, manifest, turns }]; the last one shows.
    property var versions: []
    readonly property var version: versions[versions.length - 1] ?? null
    property bool changing: false        // a saved one: its first version is what's saved
    readonly property bool unsaved: versions.length > (changing ? 1 : 0)
    readonly property bool canUndo: !busy && versions.length > 1
    // What the version asks to be allowed and hasn't been.
    property bool allowed: false
    readonly property var wants: version && !allowed ? Mods.permissions(version.manifest) : []

    readonly property int maxFixes: 3
    property string _id: ""
    property string _draft: ""           // its folder, never the same twice: the engine keeps the files it loaded
    property string _sid: ""
    property int _n: 0
    property int _fixes: 0
    property bool _undone: false
    property int _shown: 0
    property var _piece: null

    // The daemon starts as the panel opens, so it's up by the time there's something to ask.
    readonly property bool _engine: open && ready
    on_EngineChanged: CoralEngine.watch(_engine)
    Binding {
        target: Mods
        property: "preview"
        value: root.open ? root._piece : null
    }

    function start(what) {
        if (turns.length === 0 && !changing)
            kind = what;
        open = true;
    }
    function change(id) {
        if (id !== _id && (unsaved || busy)) {
            Toasts.show({ text: I18n.tr("Save or discard what you're making first"), icon: "auto_awesome" });
        } else if (id !== _id) {
            const m = Mods.byId(id);
            discard();
            _begin(id);
            kind = m.manifest.provides.cays ? "cay" : "widget";
            changing = true;
            busy = true;
            _run(["new", _draft, id, kind, m.dir], r => {
                busy = false;
                if (r.ok)
                    _add(0, r);
            });
        }
        open = true;
    }

    function ask(text) {
        text = text.trim();
        if (busy || text === "")
            return;
        turns = turns.concat([{ ask: text, text: "", steps: [], error: "" }]);
        busy = true;
        now = I18n.tr("Thinking");
        _fixes = 0;
        if (_id !== "")
            return _send(text);
        _begin("made." + Date.now().toString(36));
        _run(["new", _draft, _id, kind], r => r.ok ? _send(text) : _end(r.error));
    }
    function stop() {
        if (_req) {
            CoralEngine._call("POST", "/coral/agent/" + _sid + "/stop", {}, () => {});
            _req.running = false;
            _req = null;
        }
        _end(I18n.tr("Stopped"));
    }
    function undo() {
        turns = turns.slice(0, versions[versions.length - 2].turns);
        versions = versions.slice(0, -1);
        _undone = true;
        busy = true;
        _run(["undo", _draft, version.n], r => busy = false);
        _show();
    }
    function allow() {
        allowed = true;
        _show();
    }
    // done(piece id), only for a new one: a changed one is already where it was put.
    function save(done) {
        const id = _id, isNew = !changing;
        busy = true;
        _run(["save", _draft, version.n, Mods.dir], r => {
            busy = false;
            if (!r.ok) {
                Toasts.show({ text: I18n.tr("Couldn't save it: %1", r.error), icon: "error" });
                return;
            }
            Config.batch(() => {
                Config.options.mods.made = Object.assign({}, Config.options.mods.made, { [id]: r.digest });
                // While its slot still shows where it goes.
                if (isNew)
                    done("mod:" + id + "/main");
                // One that's on is only read again: the new version reloads the shell (Mods._apply).
                if (Mods.enabled.includes(id))
                    Mods.refresh();
                else
                    Mods.setEnabled(id, true);
            });
            discard();
            open = false;
        });
    }
    function discard() {
        if (_req)
            stop();
        if (_sid !== "")
            CoralEngine._call("POST", "/coral/agent/" + _sid + "/close", {}, () => {});
        _sid = "";
        _id = "";
        _n = 0;
        _undone = false;
        busy = false;
        changing = false;
        turns = [];
        versions = [];
        _show();
    }

    function _begin(id) {
        _id = id;
        _draft = Config.cacheDir + "/maker/" + Date.now().toString(36);
    }

    // ── versions ────────────────────────────────────────────────
    function _add(n, r) {
        _n = n;
        versions = versions.concat([{ n: n, dir: r.dir, manifest: r.manifest, turns: turns.length }]);
        allowed = false;
        const sizes = r.manifest.provides.widgets?.[0].sizes;
        if (sizes && !sizes.includes(size))
            size = sizes[0];
        _show();
    }
    Component {
        id: context
        ModContext {}
    }
    // The shown version runs under an id of its own, so whatever holds it is made anew.
    function _show() {
        _piece?.mod.destroy(Tokens.toastTimeout);   // after what it draws has gone
        const v = version;
        _piece = !v ? null : {
            id: "draft-" + (++_shown), dir: v.dir, manifest: v.manifest,
            mod: context.createObject(root, { modId: "draft", dir: v.dir, manifest: allowed ? v.manifest : Object.assign({}, v.manifest, { permissions: {} }) })
        };
    }
    function _check() {
        now = I18n.tr("Checking it");
        const id = _id;
        _run(["check", _draft, _n + 1], r => {
            if (id !== _id || !busy)         // discarded or stopped meanwhile
                return;
            if (r.same)
                return _end(_fixes > 0 ? I18n.tr("Coral couldn't fix it") : _turn().text === "" ? I18n.tr("Coral didn't change anything") : "");
            let why = r.error ?? "";
            if (r.ok) {
                const c = Qt.createComponent("file://" + r.dir + "/Main.qml");
                if (c.status === Component.Error)
                    why = c.errorString().trim().split("file://" + r.dir + "/").join("");
            }
            if (why === "") {
                if (_fixes > 0)
                    _step("check", I18n.tr("Fixed it"), true);
                _add(_n + 1, r);
                return _end("");
            }
            _step("error", why.split("\n")[0], true);
            if (_fixes++ === maxFixes)
                return _end(I18n.tr("Coral couldn't fix it"));
            now = I18n.tr("Fixing it");
            _stream("Reef checked it and found:\n" + why + "\nFix exactly that.");   // i18n: keep
        });
    }

    // ── the conversation ────────────────────────────────────────
    function _turn() {
        return turns[turns.length - 1];
    }
    function _set(fields) {
        turns = turns.slice(0, -1).concat([Object.assign({}, _turn(), fields)]);
    }
    function _step(icon, text, keep) {
        if (_turn().steps.some(s => s.text === text))
            return;
        _set({ steps: _turn().steps.concat([{ icon: icon, text: text, keep: keep }]) });
    }
    // Done, or not ("" when it went well): what went wrong stays, the rest was progress.
    function _end(error) {
        busy = false;
        now = "";
        if (turns.length > 0)
            _set({ error: error, steps: _turn().steps.filter(s => s.keep) });
    }

    FileView {
        id: guide
        path: Quickshell.shellPath("assets/maker-guide.md")
        preload: false
        blockLoading: true
    }
    function _send(text) {
        if (_undone)
            text = "The last change was undone. Read the files again before you change them.\n\n" + text;   // i18n: keep
        _undone = false;
        _last = text;
        if (_sid !== "")
            return _stream(text);
        const id = _id;
        CoralEngine._call("POST", "/coral/agent", { cwd: _draft + "/work", model: CoralAgent._model(), mode: "build", ask_edits: false, plain: true, computer: false, images: false }, (ok, r) => {
            if (id !== _id || !busy)
                return;
            if (!ok)
                return _end(r);
            _sid = r.id;
            _stream(guide.text().replace("%KIND%", kind) + "\n" + text);
        }, true);
    }
    property string _last: ""
    property string _file: ""

    property var _req: null
    function _stream(text) {
        _req = request.createObject(root, {
            body: JSON.stringify({ text: text }),
            command: CoralEngine.curl(["-N", "-m", "3600", "-X", "POST", "-H", "Content-Type: application/json",
                "--data-binary", "@-", "-w", "\n__REEF_STATUS__ %{http_code}\n", CoralEngine.base + "/coral/agent/" + _sid + "/send"])
        });
        _req.running = true;
    }
    function _event(ev) {
        const edit = ev.text === "edit";
        switch (ev.kind) {
        case "text":
            _set({ text: _turn().text + ev.text });
            break;
        case "tool_call":
            _set({ text: "" });              // said on the way; the last thing it says stays
            _file = String(ev.data?.args?.path ?? "").split("/").pop();
            now = edit ? I18n.tr("Writing %1", _file) : I18n.tr("Thinking");
            break;
        case "tool_result":
            if (edit && !ev.data?.denied && !String(ev.data?.result ?? "").startsWith("ERROR"))
                _step("check", I18n.tr("Wrote %1", _file), false);
            now = I18n.tr("Thinking");
            break;
        case "ask":                          // a command, a tool, a file elsewhere
            CoralEngine._call("POST", "/coral/agent/" + _sid + "/answer", { ask: ev.data.ask, answer: "no" }, () => {});
            break;
        case "error":
            _set({ error: ev.text });
            break;
        }
    }
    function _answered(status, junk) {
        if (status === 404) {                // the daemon restarted and forgot the session
            _sid = "";
            return _send(_last || _turn().ask);
        }
        if (status !== 200) {
            let why = "";
            try {
                why = JSON.parse(junk).error.message;
            } catch (e) {}
            return _end(why || I18n.tr("Coral didn't answer"));
        }
        _turn().error !== "" ? _end(_turn().error) : _check();
    }
    Component {
        id: request
        Process {
            id: req
            property string body: ""
            property string junk: ""
            stdinEnabled: true
            onStarted: {
                write(body);
                stdinEnabled = false;
            }
            stdout: SplitParser {
                onRead: chunk => {
                    const line = chunk.trim();       // the blank line between two events comes with the next
                    if (root._req !== req)
                        return;
                    if (line.startsWith("__REEF_STATUS__ ")) {
                        root._req = null;
                        root._answered(parseInt(line.slice(16)), req.junk);
                    } else if (line.startsWith("data:")) {
                        try {
                            root._event(JSON.parse(line.slice(5)));
                        } catch (e) {}
                    } else {
                        req.junk += line;
                    }
                }
            }
            onExited: destroy(1000)
        }
    }

    function _run(args, done) {
        script.createObject(root, { command: ["python3", "-I", Quickshell.shellPath("scripts/maker.py")].concat(args.map(String)), done: done }).running = true;
    }
    Component {
        id: script
        Process {
            id: proc
            property var done
            stdout: StdioCollector {
                onStreamFinished: {
                    let r = { ok: false, error: I18n.tr("Couldn't be made") };
                    try {
                        r = JSON.parse(text);
                    } catch (e) {}
                    proc.done(r);
                    proc.destroy(1000);
                }
            }
        }
    }
}
