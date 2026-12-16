pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import qs.theme

// Coral's engine, as its daemon reports it (coral/coral/daemon.py on 127.0.0.1:coral.daemon.port):
// what's loaded and how fast it runs, the hardware, the model catalog with what fits this
// computer, and downloads. The Coral app's Models and Dashboard pages bind to it.
//
//   CoralEngine.watch(true)           // a page shows: ask every coral-poll (and start the daemon)
//   CoralEngine.load("qwen3.6-35b-a3b", "UD-Q4_K_XL");  CoralEngine.unload()
//   CoralEngine.download(key, quant); CoralEngine.control(id, "pause" | "resume" | "cancel")
//   CoralEngine.remove(key, quant)
//
// Nothing is asked while no page watches. Requests go through curl (like services/Coral),
// which sends no browser Origin, so the daemon takes them.
Singleton {
    id: root

    readonly property var options: Config.options.coral
    readonly property string base: "http://127.0.0.1:" + (options?.daemon?.port ?? 8098)

    // The daemon answered the last time it was asked.
    property bool reachable: false
    property bool asked: false           // asked at least once since watching began
    property string error: ""
    // /coral/status
    property var engine: ({})            // state, model, name, quant, ctx, since, layers, gpu_gb, cpu_gb, plan…
    property var stats: ({})             // decode, prefill, ctx_used, history
    property var hardware: ({})          // gpu {name, mem_total, mem_used, util, temp, power}, ram_used, ram_total…
    // /coral/catalog and /coral/downloads
    property var catalog: []
    property var downloads: []
    // A load or an unload under way (the model's key, or "unload"), and what it was told.
    property string pending: ""
    property string lastError: ""

    readonly property bool ready: engine.state === "ready"
    readonly property int installedCount: catalog.filter(m => (m.installed ?? []).length > 0).length
    readonly property real decode: stats.decode ?? 0
    readonly property bool downloading: downloads.some(d => d.state === "queued" || d.state === "running")

    function downloadOf(key, quant) {
        return downloads.find(d => d.key === key && (quant === undefined || d.quant === quant)
            && ["queued", "running", "paused", "error"].includes(d.state)) ?? null;
    }

    // ── watching ────────────────────────────────────────────────
    property int _watchers: 0
    function watch(on) {
        _watchers = Math.max(0, _watchers + (on ? 1 : -1));
        if (on && _watchers === 1) {
            asked = false;
            _started = false;
            refresh();
            refreshCatalog();
        }
    }
    Timer {
        interval: Tokens.coralPoll
        repeat: true
        running: root._watchers > 0
        onTriggered: root.refresh()
    }
    Timer {
        interval: Tokens.coralDownloadPoll
        repeat: true
        running: root._watchers > 0 && root.downloading
        onTriggered: root._downloads()
    }

    // The daemon runs as a user service: started once when a page first finds it down.
    property bool _started: false
    function start() {
        _started = true;
        Quickshell.execDetached(["systemctl", "--user", "start", "--no-block", "coral.service"]);
    }

    function refresh() {
        _call("GET", "/coral/status", null, (ok, r) => {
            asked = true;
            if (!ok) {
                reachable = false;
                error = r;
                if (!_started)
                    start();
                return;
            }
            const was = reachable;
            reachable = true;
            error = "";
            engine = r.engine ?? {};
            stats = r.stats ?? {};
            hardware = r.hardware ?? {};
            if (!was) {
                refreshCatalog();
                _downloads();
            }
        });
    }
    function refreshCatalog() {
        _call("GET", "/coral/catalog", null, (ok, r) => {
            if (ok)
                catalog = r.models ?? [];
        });
        _downloads();
    }
    function _downloads() {
        _call("GET", "/coral/downloads", null, (ok, r) => {
            if (!ok)
                return;
            const was = downloads.filter(d => d.state === "running" || d.state === "queued").map(d => d.id);
            downloads = r.downloads ?? [];
            // One finished: the catalog's downloaded quants changed.
            if (was.some(id => downloads.find(d => d.id === id)?.state === "done"))
                refreshCatalog();
        });
    }

    // ── actions ─────────────────────────────────────────────────
    function load(key, quant) {
        pending = key;
        lastError = "";
        _call("POST", "/coral/load", { model: key, quant: quant }, (ok, r) => {
            pending = "";
            if (!ok)
                lastError = r;
            refresh();
        }, true);
    }
    function unload() {
        pending = "unload";
        _call("POST", "/coral/unload", {}, (ok, r) => {
            pending = "";
            refresh();
        });
    }
    function download(key, quant) {
        lastError = "";
        _call("POST", "/coral/downloads", { model: key, quant: quant }, (ok, r) => {
            if (!ok)
                lastError = r;
            _downloads();
        });
    }
    function control(id, action) {
        _call("POST", "/coral/downloads/" + id, { action: action }, () => _downloads());
    }
    function remove(key, quant) {
        _call("POST", "/coral/delete", { model: key, quant: quant }, (ok, r) => {
            if (!ok)
                lastError = r;
            refreshCatalog();
            refresh();
        });
    }

    // ── HTTP ────────────────────────────────────────────────────
    // cb(ok, json or error message). `slow`: a model load may take minutes.
    function _call(method, path, body, cb, slow) {
        const args = ["-sS", "-m", slow ? "900" : "8", "-X", method, "-w", "\n__REEF_STATUS__ %{http_code}"];
        if (body !== null)
            args.push("-H", "Content-Type: application/json", "--data-binary", "@-");
        const p = request.createObject(root, { body: body === null ? "" : JSON.stringify(body), cb: cb });
        p.command = ["curl"].concat(args, [base + path]);
        p.running = true;
    }

    Component {
        id: request
        Process {
            id: req
            property string body: ""
            property var cb: null
            property string _out: ""
            property string _err: ""
            stdinEnabled: body !== ""
            onStarted: {
                if (body !== "") {
                    write(body);
                    stdinEnabled = false;
                }
            }
            stdout: SplitParser {
                splitMarker: ""
                onRead: data => req._out += data
            }
            stderr: SplitParser {
                onRead: line => req._err += line
            }
            onExited: {
                const at = _out.lastIndexOf("\n__REEF_STATUS__ ");
                const code = at < 0 ? 0 : parseInt(_out.slice(at + 17));
                const text = at < 0 ? _out : _out.slice(0, at);
                let json = null;
                try {
                    json = JSON.parse(text);
                } catch (e) {}
                if (code >= 200 && code < 300 && json !== null)
                    cb?.(true, json);
                else
                    cb?.(false, json?.error?.message ?? (_err.replace(/^curl: \(\d+\) /, "") || I18n.tr("Coral didn't answer")));
                req.destroy(100);
            }
        }
    }
}
