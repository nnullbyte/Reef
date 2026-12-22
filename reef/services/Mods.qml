pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import qs.theme
import qs.sdk

// Mods (docs/SDK.md): folders in ~/.local/share/reef/mods, off until you turn one on
// (Config mods.enabled). An active mod's pieces join Reef's own under the id
// "mod:<mod>/<piece>": home widgets through Home, cays through BarCays and Bar, tiles through
// QuickTiles. One that can't be loaded is turned off, with a toast that says so. Nothing is
// read or run while no mod is on.
//
// Safe mode keeps every mod off without forgetting which were on: `reef --safe` starts in it,
// and Settings → Mods or `reef mods safe` switches it until Reef restarts.
Singleton {
    id: root

    readonly property string dir: Config.dataDir + "/mods"
    readonly property string script: Quickshell.shellPath("scripts/mod-check.py")
    readonly property var enabled: Array.from(Config.options.mods.enabled)
    property bool safe: Quickshell.env("REEF_SAFE") === "1"

    // Every mod in the folder: [{ id, dir, manifest, problem, signed, digest }].
    property var found: []
    // Why Reef turned a mod off: { "<id>": "TeaCay.qml:9:5: …" }.
    property var errors: ({})
    // The ones running: [{ id, manifest, dir, mod (its ModContext) }].
    property var active: []

    function byId(id) {
        return found.find(m => m.id === id) ?? null;
    }
    // Made in edit mode and not touched since: it runs without a signature.
    function made(m) {
        return m.digest !== "" && Config.options.mods.made[m.id] === m.digest;
    }
    // Why a mod may not run ("" when it may).
    function blocked(m) {
        return m.problem !== "" ? m.problem
            : !m.signed && !made(m) && !Config.options.mods.allowUnsigned ? I18n.tr("Not from the Store: unsigned mods aren't allowed") : "";
    }

    // What a mod.json adds and may do, in words.
    function adds(manifest) {
        const n = kind => (manifest.provides?.[kind] ?? []).length;
        return [[n("widgets"), I18n.trn("%1 widget", "%1 widgets", n("widgets"))], [n("cays"), I18n.trn("%1 cay", "%1 cays", n("cays"))],
            [n("tiles"), I18n.trn("%1 tile", "%1 tiles", n("tiles"))]].filter(p => p[0] > 0).map(p => p[1]).join(" · ");
    }
    // [{ key, icon, text }]
    function permissions(manifest) {
        const p = manifest.permissions ?? {};
        return [
            { key: "process", icon: "terminal", text: I18n.tr("Run any command") },
            { key: "network", icon: "public", text: I18n.tr("Reach %1", (p.network ?? []).join(", ")) },
            { key: "open", icon: "open_in_new", text: I18n.tr("Open links and files") },
            { key: "notify", icon: "notifications", text: I18n.tr("Show notifications") }
        ].filter(x => p[x.key]);
    }

    // ── their pieces ─────────────────────────────────────────────
    // { "mod:<mod>/<piece>": { …its entry in mod.json, url, mod } } per kind.
    // The maker's draft (services/Maker) is one more while it's open, but in no list to add from.
    property var preview: null
    readonly property string previewId: preview ? "mod:" + preview.id + "/main" : ""
    readonly property var widgets: _pieces("widgets")
    readonly property var cays: _pieces("cays")
    readonly property var tiles: _pieces("tiles")
    function _pieces(kind) {
        const out = {};
        for (const m of preview ? active.concat([preview]) : active)
            for (const p of m.manifest.provides[kind] ?? [])
                out["mod:" + m.id + "/" + p.id] = Object.assign({}, p, {
                    url: "file://" + m.dir + "/" + p.file,
                    icon: p.icon ?? m.manifest.icon ?? "extension",
                    label: m.mod.tr(p.name),
                    mod: m.mod
                });
        return out;
    }
    // One field of every piece, as Reef's own label and icon maps have it.
    function field(pieces, key) {
        const out = {};
        for (const id in pieces)
            out[id] = pieces[id][key];
        return out;
    }

    // A tile is a plain object, made when it's first shown.
    property var _tileObjects: ({})
    function tile(id) {
        const p = tiles[id];
        if (!p)
            return null;
        if (!_tileObjects[id])
            _tileObjects[id] = Qt.createComponent(p.url).createObject(p.mod, { mod: p.mod });
        return _tileObjects[id];
    }

    // ── on and off ───────────────────────────────────────────────
    function setEnabled(id, on) {
        const e = Object.assign({}, errors);
        delete e[id];
        errors = e;
        Config.options.mods.enabled = enabled.filter(x => x !== id).concat(on ? [id] : []);
        if (on)
            refresh();
    }
    // Later, not now: it may be called inside a change to `enabled`, which it changes again.
    function fail(id, why) {
        Qt.callLater(() => _fail(id, why || I18n.tr("Couldn't be made")));
    }
    function _fail(id, why) {
        if (!enabled.includes(id))
            return;
        const name = byId(id)?.manifest.name ?? id;
        console.warn("mod " + id + " turned off: " + why);
        Config.options.mods.enabled = enabled.filter(x => x !== id);
        errors = Object.assign({}, errors, { [id]: why });
        Toasts.show({ text: I18n.tr("%1 had an error and was turned off", name), icon: "error", action: I18n.tr("See why"), onAction: () => Actions.openSettings("mods") });
    }
    // Deletes its folder and takes its pieces off the desktop, the bars and the control center.
    function remove(id) {
        if (!byId(id))
            return;
        const theirs = x => String(x).startsWith("mod:" + id + "/");
        const o = Config.options;
        Config.batch(() => {
            setEnabled(id, false);
            const home = Object.assign({}, o.home.layouts);
            for (const screen in home)
                home[screen] = Array.from(home[screen]).filter(w => !theirs(w.kind));
            o.home.layouts = home;
            o.bar.components = Array.from(o.bar.components).map(c => Object.assign({}, c, { cays: Array.from(c.cays).filter(x => !theirs(x)) }));
            o.bar.lagoonTiles = Array.from(o.bar.lagoonTiles).filter(x => !theirs(x));
            o.controlCenter.tiles = Array.from(o.controlCenter.tiles).filter(x => !theirs(x));
            const made = Object.assign({}, o.mods.made);
            delete made[id];
            o.mods.made = made;
        });
        remover.command = ["rm", "-rf", "--", dir + "/" + id];
        remover.running = true;
    }
    Process {
        id: remover
        onExited: root.refresh()
    }

    // Reads the folder again.
    function refresh() {
        if (lister.running)
            lister.again = true;
        else
            lister.running = true;
    }
    Process {
        id: lister
        property bool again: false
        command: ["python3", "-I", root.script, "--list", root.dir]
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    root.found = JSON.parse(text).mods;
                } catch (e) {
                    console.warn("Mods: couldn't read " + root.dir);
                }
                root._apply();
            }
        }
        onExited: {
            if (again) {
                again = false;
                running = true;
            }
        }
    }

    Component {
        id: context
        ModContext {}
    }
    // Brings `active` in line with what's on. Every piece is compiled first, so a mod that
    // can't load never reaches the desktop.
    function _apply() {
        const want = safe ? [] : found.filter(m => enabled.includes(m.id) && blocked(m) === "");
        const next = [];
        const broken = [];
        for (const m of want) {
            const running = active.find(a => a.id === m.id);
            if (running) {
                // Updated on disk: the engine keeps the old files until the shell reloads.
                if (running.manifest.version !== m.manifest.version)
                    return Quickshell.reload(true);
                next.push(running);
                continue;
            }
            let why = "";
            for (const kind of ["widgets", "cays", "tiles"])
                for (const p of m.manifest.provides[kind] ?? []) {
                    const c = Qt.createComponent("file://" + m.dir + "/" + p.file);
                    if (c.status === Component.Error)
                        why = why || c.errorString().trim().split("\n")[0].split(m.dir + "/").pop();
                }
            if (why !== "")
                broken.push([m.id, why]);
            else
                next.push({ id: m.id, dir: m.dir, manifest: m.manifest, mod: context.createObject(root, { modId: m.id, dir: m.dir, manifest: m.manifest }) });
        }
        const gone = active.filter(a => !next.includes(a));
        active = next;
        for (const a of gone) {
            for (const id in _tileObjects)
                if (id.startsWith("mod:" + a.id + "/"))
                    delete _tileObjects[id];
            a.mod.destroy(Tokens.toastTimeout);   // after its pieces have gone
        }
        for (const [id, why] of broken)
            fail(id, why);
    }
    onSafeChanged: _apply()
    onEnabledChanged: found.length === 0 && enabled.length > 0 ? refresh() : _apply()
    Connections {
        target: Config.options.mods
        function onAllowUnsignedChanged() { root._apply(); }
    }
    Component.onCompleted: if (enabled.length > 0) refresh()
}
