pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import qs.theme

// Coral's image generation (apps/CoralImages): ComfyUI, run by Coral's daemon
// (coral/coral/images.py, imgserve.py). The Coral app's Images and Workflows & models pages,
// and the agent's pictures in a chat, bind to it.
//
//   CoralImages.watch(true)                  // a page shows: ask every coral-poll
//   CoralImages.make({ prompt, workflow, width, height, steps, seed, count, image })   // image: a file to change
//   CoralImages.stop()
//   CoralImages.setDefault(id); CoralImages.change(id, { steps: 12 }); CoralImages.remove(id)
//   CoralImages.importFile(path); CoralImages.download(id); CoralImages.setup()
//   CoralImages.improve(text, cb)            // Coral rewrites a prompt (cb(newText))
//
// Pictures are listed from the save folder, newest first (gallery).
Singleton {
    id: root

    readonly property var options: Config.options.coral
    readonly property bool enabled: options?.images?.enabled ?? true
    readonly property bool reachable: state.installed !== undefined      // the daemon answered

    // GET /coral/images
    property var state: ({})
    readonly property bool installed: state.installed ?? false
    readonly property var workflows: state.workflows ?? []
    readonly property string defaultId: state["default"] ?? ""
    readonly property var current: workflows.find(w => w.id === defaultId) ?? workflows[0] ?? null
    // The one that changes a picture: the first whose models are here, or the first.
    readonly property var editor: workflows.find(w => w.edit && (w.models ?? []).every(m => m.have)) ?? workflows.find(w => w.edit) ?? null
    readonly property var downloads: state.downloads ?? []
    readonly property bool downloading: downloads.some(d => d.state === "queued" || d.state === "running")
    readonly property string setupState: state.setup?.state ?? "none"
    readonly property var settings: state.settings ?? ({})
    readonly property string folder: settings.image_dir ?? ""

    // The picture being made: phase (""|status text|making), step, total, preview (a file), error.
    property string phase: ""
    property int step: 0
    property int total: 0
    property string preview: ""
    property int previewTick: 0           // bumps so the preview Image reloads the same path
    property string error: ""
    property var last: []                 // the paths just made
    property string caption: ""           // the caption Coral wrote (workflows with "magic")
    readonly property bool making: phase !== ""

    // The save folder's pictures, newest first: [{ path, time }].
    property var gallery: []

    function downloadOf(key) {
        return downloads.find(d => d.key === key && (d.state === "queued" || d.state === "running")) ?? null;
    }

    // ── watching ────────────────────────────────────────────────
    property int _watchers: 0
    function watch(on) {
        _watchers = Math.max(0, _watchers + (on ? 1 : -1));
        if (on && _watchers === 1) {
            refresh();
            listGallery();
        }
    }
    Timer {
        interval: Tokens.coralPoll
        repeat: true
        running: root._watchers > 0 && (root.downloading || root.setupState === "running" || !root.installed || root.state.comfy?.state === "starting")
        onTriggered: root.refresh()
    }

    function refresh() {
        CoralEngine._call("GET", "/coral/images", null, (ok, r) => {
            if (ok)
                state = r;
        });
    }

    // ── making a picture ────────────────────────────────────────
    function make(params) {
        if (making)
            return;
        error = "";
        phase = "starting";
        step = 0;
        total = 0;
        preview = "";
        const body = {};
        for (const k in params)
            if (params[k] !== undefined && params[k] !== null && params[k] !== "")
                body[k] = params[k];
        Quickshell.execDetached(["systemctl", "--user", "start", "--no-block", "coral.service"]);
        _req = request.createObject(root, {
            body: JSON.stringify(body),
            command: CoralEngine.curl(["-N", "-m", "3600", "-X", "POST", "-H", "Content-Type: application/json",
                "--retry-connrefused", "--retry", "10", "--retry-delay", "1", "--data-binary", "@-", CoralEngine.base + "/coral/images/make"])
        });
        _req.running = true;
    }
    function stop() {
        CoralEngine._call("POST", "/coral/images/stop", {}, () => {});
    }
    function _event(ev) {
        switch (ev.kind) {
        case "status":
            phase = ev.text;
            break;
        case "progress":
            phase = "making";
            step = ev.step;
            total = ev.total;
            break;
        case "preview":
            preview = ev.path;
            previewTick++;
            break;
        case "caption":
            caption = ev.text;
            break;
        case "done":
            last = ev.images ?? [];
            listGallery();
            break;
        case "error":
            error = ev.text;
            break;
        }
    }
    property var _req: null

    // Coral rewrites a prompt into a richer one (Images → Improve with Coral).
    function improve(text, cb) {
        CoralEngine._call("POST", "/v1/chat/completions", {
            model: Coral.options?.daemon?.model || "default",
            stream: false,
            messages: [{ role: "system", content: "Rewrite the user's idea as one detailed prompt for an image model: subject, setting, light, style, composition. English, one paragraph, no preamble." },  // i18n: keep (for the model)
                { role: "user", content: text }]
        }, (ok, r) => cb(ok ? (r.choices?.[0]?.message?.content ?? text).trim() : text), true);
    }

    // ── workflows, models, setup ────────────────────────────────
    function _post(path, body) {
        CoralEngine._call("POST", "/coral/images/" + path, body, (ok, r) => {
            if (!ok)
                error = r;
            refresh();
        }, true);
    }
    function setDefault(id) { _post("workflow", { id: id, "default": true }); }
    function change(id, changes) { _post("workflow", { id: id, changes: changes }); }
    function rename(id, name) { _post("workflow", { id: id, name: name }); }
    function remove(id) { _post("delete", { id: id }); }
    function importFile(path) { _post("import", { path: String(path).replace(/^file:\/\//, "") }); }
    function download(id) { _post("download", { workflow: id }); }
    function cancelDownload(key) { _post("download", { cancel: key }); }
    function setup() { _post("setup", {}); }
    function setSettings(obj) { _post("settings", obj); }
    function openComfy() {
        CoralEngine._call("POST", "/coral/images/comfy", {}, (ok, r) => {
            if (ok)
                Qt.openUrlExternally(r.url);
            else
                error = r;
        }, true);
    }

    // ── the gallery ─────────────────────────────────────────────
    function listGallery() {
        if (folder === "")
            return;
        lister.command = ["sh", "-c", "find \"$1\" -maxdepth 2 -type f \\( -iname '*.png' -o -iname '*.jpg' -o -iname '*.jpeg' -o -iname '*.webp' \\) -printf '%T@\\t%p\\n' 2>/dev/null | sort -rn | head -n 200", "sh", folder];
        lister.running = true;
    }
    onFolderChanged: listGallery()
    Process {
        id: lister
        stdout: StdioCollector {
            onStreamFinished: root.gallery = text.split("\n").filter(l => l.includes("\t")).map(l => {
                const [t, p] = l.split("\t");
                return { path: p, time: parseFloat(t) * 1000 };
            })
        }
    }
    function trash(path) {
        Quickshell.execDetached(["gio", "trash", path]);
        gallery = gallery.filter(g => g.path !== path);
    }

    Component {
        id: request
        Process {
            id: req
            property string body: ""
            stdinEnabled: true
            onStarted: {
                write(body);
                stdinEnabled = false;
            }
            stdout: SplitParser {
                onRead: line => {
                    const l = line.trim();
                    if (!l.startsWith("data:") || root._req !== req)
                        return;
                    try {
                        root._event(JSON.parse(l.slice(5)));
                    } catch (e) {}
                }
            }
            stderr: SplitParser {
                onRead: line => {
                    if (root._req === req && line.trim() !== "")
                        root.error = line.replace(/^curl: \(\d+\) /, "");
                }
            }
            onExited: {
                if (root._req === req) {
                    root._req = null;
                    root.phase = "";
                    root.refresh();
                }
                req.destroy(1000);
            }
        }
    }
}
