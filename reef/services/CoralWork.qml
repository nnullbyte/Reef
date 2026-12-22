pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import qs.theme

// The workspace around Coral's conversations (coral/coral/api.py): what changed in the folder and
// taking it back, its files, a terminal, what the agent can use there (commands, skills, subagents,
// rules, hooks, MCP servers, plugins, memory, permissions), scheduled runs, past runs, and the
// agent's settings. The Coral app and Settings → Coral bind to it.
//
//   CoralWork.refresh()                    // what the shown conversation's folder has (extras)
//   CoralWork.undo(); CoralWork.redo(); CoralWork.revert(path); CoralWork.diff(path, cb)
//   CoralWork.list(path, cb); CoralWork.open(path, cb)
//   CoralWork.exec("npm test"); CoralWork.interrupt()     // the person's own command, in the folder
//   CoralWork.set("verify", "off")         // Coral's own config, not Reef's
Singleton {
    id: root

    readonly property string folder: Coral.folder
    property string error: ""

    function _post(path, body, cb) {
        CoralEngine._call("POST", path, body, (ok, r) => {
            error = ok ? "" : r;
            cb?.(ok, r);
        }, true);
    }

    // ── the agent's settings ────────────────────────────────────
    property var settings: ({})
    function refreshSettings() {
        CoralEngine._call("GET", "/coral/agent-settings", null, (ok, r) => {
            if (!ok)
                return;
            settings = r;
            // "Edits allowed" was a mode of its own before.
            if (Config.options.coral.agentMode === "edits") {
                set("ask_edits", false);
                Config.options.coral.agentMode = "build";
            }
        });
    }
    function set(key, value) {
        const next = Object.assign({}, settings);
        next[key] = value;
        settings = next;                 // at once, so the rows follow
        _post("/coral/agent-settings", { [key]: value }, (ok, r) => {
            if (ok)
                settings = Object.assign({}, settings, r);
            else
                refreshSettings();
        });
    }

    // ── what the folder has ─────────────────────────────────────
    property var extras: ({})
    readonly property var trust: extras.cwd !== undefined ? extras.trust ?? null : null
    // Its own hooks, servers or rules wait for the person's word.
    readonly property bool untrusted: folder !== "" && (trust?.files ?? []).length > 0 && !trust.trusted
    function refresh(cb) {
        const at = folder;
        _post("/coral/extras", { cwd: at || "~" }, (ok, r) => {
            if (ok && at === folder)
                extras = r;
            cb?.(ok);
        });
    }
    onFolderChanged: {
        extras = ({});
        files = ({});
        if (_watchers > 0)
            refresh();
    }
    property int _watchers: 0
    function watch(on) {
        _watchers = Math.max(0, _watchers + (on ? 1 : -1));
        if (on && _watchers === 1) {
            refreshSettings();
            refresh();
        }
    }
    function trustFolder(on) {
        _post("/coral/trust", { cwd: folder, on: on }, () => refresh());
    }
    function remember(fact, here) {
        _post("/coral/memory", { add: fact, cwd: here ? folder : "~" }, () => refresh());
    }
    function forget(fact, here) {
        _post("/coral/memory", { forget: fact, cwd: here ? folder : "~" }, () => refresh());
    }
    function setRules(rules) {
        extras = Object.assign({}, extras, { permissions: rules });
        _post("/coral/permissions", rules, () => refresh());
    }
    function setSkill(name, on) {
        const off = (settings.skills_off ?? []).filter(n => n !== name);
        set("skills_off", on ? off : off.concat([name]));
    }
    // cb(ok, { plugin } or what went wrong): what a plugin brings, before it's installed.
    function lookAtPlugin(source, cb) {
        CoralEngine._call("POST", "/coral/plugins", { action: "look", source: source }, cb, true);
    }
    function plugin(action, fields, cb) {
        _post("/coral/plugins", Object.assign({ action: action }, fields), (ok, r) => {
            cb?.(ok, r);
            refresh();
        });
    }
    function setServer(name, config, cb) {
        _post("/coral/mcp", { name: name, config: config }, (ok, r) => {
            cb?.(ok, r);
            refresh();
        });
    }

    // ── providers ───────────────────────────────────────────────
    property var providers: []
    function refreshProviders() {
        CoralEngine._call("GET", "/coral/providers", null, (ok, r) => {
            if (ok)
                providers = (r.providers ?? []).filter(p => !p.local);
        });
    }
    function provider(action, fields, cb) {
        _post("/coral/providers", Object.assign({ action: action }, fields), (ok, r) => {
            if (ok) {
                providers = (r.providers ?? []).filter(p => !p.local);
                Coral.refreshModels();
            }
            cb?.(ok, r);
        });
    }

    // ── what changed ────────────────────────────────────────────
    // { files: [{ path, status, added, removed }], checkpoints: [{ n, label, time }], partial, redo }
    property var changes: ({ files: [], checkpoints: [], partial: false, redo: false })
    property string _changesOf: ""
    readonly property bool canUndo: changes.files.length > 0 && !Coral.busy
    // Something was done to the folder while the changes show.
    property bool watchingChanges: false
    function touched(chat) {
        if (watchingChanges && chat === Coral.chatId)
            touchedSoon.restart();
    }
    Timer {
        id: touchedSoon
        interval: Tokens.coralBeat
        onTriggered: root.refreshChanges()
    }
    // The conversation's folder changed (its turn ended).
    function changed(chat) {
        if (chat === Coral.chatId)
            refreshChanges();
    }
    function refreshChanges() {
        const chat = Coral.chatId;
        if (_changesOf !== chat) {
            _changesOf = chat;
            changes = { files: [], checkpoints: [], partial: false, redo: false };
        }
        if (folder === "" || chat === "" || Coral.messages.length === 0)
            return;
        CoralAgent.ensure(sid => {
            if (sid === "")
                return;
            CoralEngine._call("GET", "/coral/agent/" + sid + "/changes", null, (ok, r) => {
                if (ok && Coral.chatId === chat)
                    _took(chat, r);
            }, true);
        });
    }
    function _took(chat, r) {
        changes = { files: r.files ?? [], checkpoints: r.checkpoints ?? [], partial: r.partial ?? false, redo: r.redo ?? false };
        const sum = k => changes.files.reduce((a, f) => a + f[k], 0);
        CoralAgent.totals = CoralAgent._with(CoralAgent.totals, chat, { files: changes.files.length, added: sum("added"), removed: sum("removed") });
    }
    function _back(action, body) {
        const chat = Coral.chatId;
        CoralAgent.ensure(sid => {
            if (sid === "")
                return;
            _post("/coral/agent/" + sid + "/" + action, body, (ok, r) => {
                if (!ok) {
                    Toasts.show({ text: r, icon: "error" });
                    return;
                }
                _took(chat, r);
                const n = (r.undone ?? []).length;
                Toasts.show({ text: n === 0 ? I18n.tr("Nothing to take back") : I18n.trn("%1 file put back", "%1 files put back", n), icon: "undo" });
            });
        });
    }
    function undo(to) { _back("undo", to === undefined ? {} : { to: to }); }
    function redo() { _back("redo", {}); }
    function revert(path) { _back("revert", { path: path }); }
    function diff(path, cb) {
        CoralAgent.ensure(sid => sid === "" ? cb("") : CoralEngine._call("POST", "/coral/agent/" + sid + "/diff", { path: path }, (ok, r) => cb(ok ? r.diff : ""), true));
    }
    function compact() {
        CoralAgent.ensure(sid => {
            if (sid !== "")
                _post("/coral/agent/" + sid + "/compact", {}, (ok, r) => {
                    if (ok)
                        CoralAgent.contexts = CoralAgent._with(CoralAgent.contexts, Coral.chatId, { used: r.ctx_used, ctx: r.ctx, cached: 0, read: 0 });
                    Toasts.show({ text: ok ? I18n.tr("The earlier part is summed up") : r, icon: ok ? "compress" : "error" });
                });
        });
    }

    // ── its files ───────────────────────────────────────────────
    property var files: ({})             // folder's path → entries
    function list(path) {
        const at = folder;
        CoralEngine._call("POST", "/coral/files", { cwd: at, path: path }, (ok, r) => {
            if (ok && at === folder)
                files = Object.assign({}, files, { [path]: r.entries });
        });
    }
    function open(path, cb) {
        CoralEngine._call("POST", "/coral/file", { cwd: folder, path: path }, (ok, r) => cb(ok ? r : { path: path, text: "", error: r }));
    }

    function find(q, cb) {
        const at = folder;
        CoralEngine._call("POST", "/coral/find", { cwd: at, q: q }, (ok, r) => {
            if (at === folder)
                cb(ok ? r.paths : []);
        });
    }

    // ── the terminal ────────────────────────────────────────────
    // The person's own commands, by conversation: [{ command, output, code (null while it runs) }].
    property var terminals: ({})
    readonly property var terminal: terminals[Coral.chatId] ?? []
    readonly property bool executing: terminal.some(t => t.code === null)
    function exec(command) {
        const chat = Coral.chatId, id = Date.now().toString(36);
        terminals = Object.assign({}, terminals, { [chat]: (terminals[chat] ?? []).concat([{ id: id, command: command, output: "", code: null, time: Date.now() }]).slice(-50) });
        const p = runner.createObject(root, { body: JSON.stringify({ cwd: folder || "~", command: command, id: id }), chat: chat, runId: id,
            command: CoralEngine.curl(["-N", "-X", "POST", "-H", "Content-Type: application/json", "--data-binary", "@-", CoralEngine.base + "/coral/run"]) });
        p.running = true;
    }
    function interrupt() {
        const t = terminal.find(t => t.code === null);
        if (t)
            CoralEngine._call("POST", "/coral/run/stop", { id: t.id }, () => {});
    }
    function _term(chat, id, change) {
        terminals = Object.assign({}, terminals, { [chat]: (terminals[chat] ?? []).map(t => t.id === id ? Object.assign({}, t, change(t)) : t) });
    }
    Component {
        id: runner
        Process {
            id: run
            property string body: ""
            property string chat: ""
            property string runId: ""
            stdinEnabled: true
            onStarted: {
                write(body);
                stdinEnabled = false;
            }
            stdout: SplitParser {
                onRead: line => {
                    const l = line.trim();
                    if (!l.startsWith("data:"))
                        return;
                    try {
                        const ev = JSON.parse(l.slice(5));
                        root._term(run.chat, run.runId, t => ev.kind === "output" ? { output: (t.output + ev.text).slice(-60000) } : { code: ev.code ?? -1 });
                    } catch (e) {}
                }
            }
            onExited: {
                root._term(chat, runId, t => t.code === null ? { code: -1 } : {});
                run.destroy(1000);
            }
        }
    }

    // ── scheduled and past runs ─────────────────────────────────
    property var jobs: []
    property var pastRuns: []
    function refreshJobs() {
        CoralEngine._call("GET", "/coral/jobs", null, (ok, r) => {
            if (ok)
                jobs = r.jobs ?? [];
        });
    }
    function refreshRuns() {
        CoralEngine._call("GET", "/coral/runs", null, (ok, r) => {
            if (ok)
                pastRuns = r.runs ?? [];
        });
    }
    function job(action, fields, cb) {
        _post("/coral/jobs", Object.assign({ action: action }, fields), (ok, r) => {
            if (ok && r.jobs)
                jobs = r.jobs;
            cb?.(ok, r);
        });
    }
}
