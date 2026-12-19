pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import qs.theme

// Coral's agent mode (apps/CoralFramework, third frame): a conversation that works in a
// folder with tools (read, search, edit, run commands, fetch pages) and the MCP servers in
// ~/.config/coral/mcp.json and the folder's .mcp.json. The agent runs in Coral's daemon
// (coral/coral/sessions.py); this streams its events into the conversation's messages:
//
//   { role: "assistant", text, reasoning }          what it says
//   { role: "tool", tool, args, state, result, ask } what it does: running, asking (ask:
//        { id, preview } waits for Allow / Always / Don't), done, denied or error
//
//   CoralAgent.send("Fix the weather icon")    // Coral.ask() does this when there's a folder
//   CoralAgent.answer(index, "yes" | "always" | "no")
//   CoralAgent.stop(); CoralAgent.reset()       // reset: a new session (after an edit)
//
// With coral.computerUse the agent may also look at the screen and use the pointer and keyboard
// (screenshot, pointer, keyboard, windows, focus_window), asking before each step.
//
// Coral in control (screens/ComputerUse): from the first computer step of a turn until it
// ends, inControl is true and step is what it's doing (or asking); modules/coral/EdgeWindow
// shows the sign. Before each screenshot the daemon asks for the sign to be hidden
// (signHidden) and waits for /hidden, so the picture never shows it. stop() (the coralStop
// key) ends the turn at once.
//
// One session per conversation while the daemon runs; a daemon that restarted gets a new
// one, given the conversation so far.
Singleton {
    id: root

    readonly property string base: CoralEngine.base
    property var _sessions: ({})          // chat id → session id
    readonly property bool running: _req !== null
    // MCP servers of the current conversation's session: [{ name, status, tools }].
    property var servers: []

    function _model() {
        const m = Coral.chatModel || (Coral.options?.daemon?.model ?? "");
        return m || "default";
    }

    // ── Coral in control ────────────────────────────────────────
    readonly property var computerTools: ["screenshot", "watch", "pointer", "keyboard", "windows", "focus_window"]
    property bool _touched: false        // a computer step was taken this turn
    readonly property bool inControl: running && _touched
    property bool signHidden: false      // hidden for a screenshot, until it's taken
    readonly property var _control: Coral.options?.control
    readonly property bool sign: _control?.sign ?? true
    onSignChanged: _setDisplay()
    // The step under way: the last tool message still running or asking.
    readonly property int stepIndex: {
        const m = Coral.messages;
        for (let i = m.length - 1; i >= 0; i--)
            if (m[i].role === "tool" && (m[i].state === "running" || m[i].state === "asking"))
                return i;
        return -1;
    }
    readonly property var step: stepIndex >= 0 ? Coral.messages[stepIndex] : null
    readonly property bool asking: step?.state === "asking" && !(step?.ask?.answered)

    // What a step does, in a few words.
    function describe(m) {
        if (!m)
            return I18n.tr("Thinking");
        const a = m.args ?? {};
        const where = ActiveWindow.present && ActiveWindow.appName !== "" ? ActiveWindow.appName : "";
        switch (m.tool) {
        case "screenshot":
            return I18n.tr("Looking at the screen");
        case "watch":
            return I18n.tr("Watching the screen");
        case "windows":
            return I18n.tr("Looking at the open windows");
        case "focus_window":
            return I18n.tr("Switching windows");
        case "keyboard":
            if (a.text)
                return I18n.tr("Typing: %1", String(a.text).replace(/\s+/g, " "));
            return I18n.tr("Pressing %1", String(a.keys ?? "").split("+").map(k => KeyBinds.pretty(k)).join("+"));
        case "pointer":
            switch (a.action) {
            case "move":
                return I18n.tr("Moving the pointer");
            case "drag":
                return where !== "" ? I18n.tr("Dragging in %1", where) : I18n.tr("Dragging");
            case "scroll":
                return where !== "" ? I18n.tr("Scrolling in %1", where) : I18n.tr("Scrolling");
            case "double_click":
                return where !== "" ? I18n.tr("Double-clicking in %1", where) : I18n.tr("Double-clicking");
            case "right_click":
                return where !== "" ? I18n.tr("Right-clicking in %1", where) : I18n.tr("Right-clicking");
            default:
                return where !== "" ? I18n.tr("Clicking in %1", where) : I18n.tr("Clicking");
            }
        }
        // Another tool (a command, an edit…): the daemon's preview, its first line.
        const p = String(m.ask?.preview ?? "").split("\n")[0];
        return p !== "" ? p : m.tool;
    }

    function _setDisplay() {
        for (const chat in _sessions)
            CoralEngine._call("POST", "/coral/agent/" + _sessions[chat] + "/set", { computer: computerUse, images: imagesOn, display: _display() }, () => {});
    }

    Timer {
        id: hideSettle
        interval: Tokens.controlHideSettle
        onTriggered: {
            const sid = root._sessions[Coral.chatId];
            if (sid)
                CoralEngine._call("POST", "/coral/agent/" + sid + "/hidden", {}, () => {});
        }
    }

    function send(text) {
        _touched = false;
        signHidden = false;
        Coral.status = "thinking";
        _text = text;
        const sid = _sessions[Coral.chatId];
        if (sid)
            _stream(sid, text, true);
        else
            _create(text);
    }
    property string _text: ""

    function _create(text) {
        const chat = Coral.chatId;
        const history = Coral.messages.slice(0, -1)
            .filter(m => (m.role === "user" || m.role === "assistant") && !m.error && (m.text ?? "") !== "")
            .map(m => ({ role: m.role, content: m.text }));
        Quickshell.execDetached(["systemctl", "--user", "start", "--no-block", "coral.service"]);
        CoralEngine._call("POST", "/coral/agent", { cwd: Coral.folder || "~", model: _model(), mode: Coral.agentMode, history: history, computer: computerUse, images: imagesOn, display: _display() }, (ok, r) => {
            if (!ok) {
                _fail(I18n.tr("Coral couldn't start working in %1: %2", Coral.folder || "~", r));
                return;
            }
            const s = Object.assign({}, _sessions);
            s[chat] = r.id;
            _sessions = s;
            servers = r.mcp ?? [];
            if (Coral.chatId === chat && Coral.status !== "idle")
                _stream(r.id, text, false);
        }, true);
    }

    // The session forgets: the next send starts a new one with the conversation so far.
    function reset() {
        const sid = _sessions[Coral.chatId];
        if (!sid)
            return;
        CoralEngine._call("POST", "/coral/agent/" + sid + "/close", {}, () => {});
        const s = Object.assign({}, _sessions);
        delete s[Coral.chatId];
        _sessions = s;
    }

    function setMode(mode) {
        const sid = _sessions[Coral.chatId];
        if (sid)
            CoralEngine._call("POST", "/coral/agent/" + sid + "/set", { mode: mode }, () => {});
    }
    // Computer use (coral.computerUse): every session hears when it's turned on or off.
    readonly property bool computerUse: Coral.options?.computerUse ?? false
    onComputerUseChanged: _setDisplay()
    readonly property bool computerLook: Coral.options?.computerLook ?? true
    onComputerLookChanged: _setDisplay()
    // Making pictures in chats (coral.images.chat, apps/CoralImages): ComfyUI through Coral's daemon.
    readonly property bool imagesOn: (Coral.options?.images?.enabled ?? true) && (Coral.options?.images?.chat ?? true)
    onImagesOnChanged: _setDisplay()
    function _display() {
        return { WAYLAND_DISPLAY: Quickshell.env("WAYLAND_DISPLAY") ?? "", HYPRLAND_INSTANCE_SIGNATURE: Quickshell.env("HYPRLAND_INSTANCE_SIGNATURE") ?? "", sign: sign,
            look: Coral.options?.computerLook ?? true };
    }

    function setModel() {
        const sid = _sessions[Coral.chatId];
        if (sid)
            CoralEngine._call("POST", "/coral/agent/" + sid + "/set", { model: _model() }, () => {});
    }

    function answer(index, choice) {
        const m = Coral.messages[index];
        const sid = _sessions[Coral.chatId];
        if (!m?.ask || !sid)
            return;
        _set(index, { ask: Object.assign({}, m.ask, { answered: choice }), state: choice === "no" ? "denied" : "running" });
        CoralEngine._call("POST", "/coral/agent/" + sid + "/answer", { ask: m.ask.id, answer: choice }, () => {});
    }

    function stop() {
        _touched = false;
        signHidden = false;
        hideSettle.stop();
        const sid = _sessions[Coral.chatId];
        if (sid)
            CoralEngine._call("POST", "/coral/agent/" + sid + "/stop", {}, () => {});
        if (_req) {
            const r = _req;
            _req = null;
            r.running = false;
            r.destroy(1000);
        }
        // What was still running or asking stops where it is.
        Coral.messages = Coral.messages.map(m => m.role === "tool" && (m.state === "running" || m.state === "asking")
            ? Object.assign({}, m, { state: "denied", ask: m.ask ? Object.assign({}, m.ask, { answered: "no" }) : undefined }) : m);
    }

    // ── the stream ──────────────────────────────────────────────
    property var _req: null
    property string _junk: ""
    property int _status: 0
    property bool _retry: false

    function _stream(sid, text, mayRetry) {
        _junk = "";
        _status = 0;
        _retry = mayRetry;
        _req = request.createObject(root, {
            body: JSON.stringify({ text: text }),
            sid: sid,
            command: ["curl", "-sS", "-N", "-m", "3600", "-X", "POST", "-H", "Content-Type: application/json",
                "--data-binary", "@-", "-w", "\n__REEF_STATUS__ %{http_code}\n", base + "/coral/agent/" + sid + "/send"]
        });
        _req.running = true;
    }

    function _set(index, fields) {
        const m = Coral.messages.slice();
        if (index < 0 || index >= m.length)
            return;
        m[index] = Object.assign({}, m[index], fields);
        Coral.messages = m;
    }
    function _push(msg) {
        Coral.messages = Coral.messages.concat([msg]);
    }
    // The tool message an event belongs to: the last one for that tool still under way.
    function _toolIndex(name) {
        const m = Coral.messages;
        for (let i = m.length - 1; i >= 0; i--)
            if (m[i].role === "tool" && m[i].tool === name && (m[i].state === "running" || m[i].state === "asking"))
                return i;
        return -1;
    }

    function _onLine(chunk) {
        for (const raw of chunk.split(/\r?\n/)) {
            const line = raw.trim();
            if (line === "")
                continue;
            if (line.startsWith("__REEF_STATUS__ ")) {
                _status = parseInt(line.slice(16));
                continue;
            }
            if (!line.startsWith("data:")) {
                _junk += line;
                continue;
            }
            let ev = null;
            try {
                ev = JSON.parse(line.slice(5));
            } catch (e) {
                continue;
            }
            _event(ev);
        }
    }

    function _event(ev) {
        const msgs = Coral.messages;
        const last = msgs[msgs.length - 1];
        switch (ev.kind) {
        case "text":
        case "think":
            if (last?.role !== "assistant" || last.error)
                _push({ role: "assistant", text: "", reasoning: "", actions: [], time: Date.now(), model: _model() });
            {
                const i = Coral.messages.length - 1;
                const cur = Coral.messages[i];
                if (ev.kind === "text")
                    _set(i, { text: (cur.text ?? "") + ev.text, time: Date.now() });
                else
                    _set(i, { reasoning: (cur.reasoning ?? "") + ev.text });
            }
            Coral.status = "replying";
            break;
        case "sign":
            if (ev.text === "hide") {
                signHidden = true;
                hideSettle.restart();
            } else {
                signHidden = false;
            }
            break;
        case "tool_call":
            if (computerTools.includes(ev.text))
                _touched = true;
            _push({ role: "tool", tool: ev.text, args: ev.data?.args ?? {}, state: "running", time: Date.now() });
            Coral.status = "replying";
            break;
        case "ask": {
            const i = _toolIndex(ev.text);
            const ask = { id: ev.data.ask, preview: ev.data.preview ?? "", answered: "" };
            if (i >= 0)
                _set(i, { state: "asking", ask: ask });
            else
                _push({ role: "tool", tool: ev.text, args: ev.data.args ?? {}, state: "asking", ask: ask, time: Date.now() });
            break;
        }
        case "tool_result": {
            const i = _toolIndex(ev.text);
            const result = String(ev.data?.result ?? "");
            const state = ev.data?.denied ? "denied" : result.startsWith("ERROR") ? "error" : "done";
            if (i >= 0)
                _set(i, { state: state, result: result, images: ev.data?.images ?? [], progress: null });
            if ((ev.data?.images ?? []).length > 0)
                CoralImages.listGallery();
            break;
        }
        case "image_progress": {
            // make_image's steps and live preview (apps/CoralImages, in a chat).
            const i = _toolIndex("make_image");
            if (i < 0)
                break;
            const d = ev.data ?? {};
            const was = Coral.messages[i].progress ?? {};
            _set(i, { progress: d.kind === "progress" ? Object.assign({}, was, { step: d.step, total: d.total })
                : d.kind === "preview" ? Object.assign({}, was, { preview: d.path, tick: (was.tick ?? 0) + 1 }) : was });
            break;
        }
        case "info":
            _push({ role: "tool", tool: "info", args: {}, state: "done", result: ev.text, time: Date.now() });
            break;
        case "error":
            _push({ role: "assistant", text: ev.text, error: true, actions: [], time: Date.now() });
            break;
        }
    }

    function _finish(sid) {
        _touched = false;
        signHidden = false;
        if (_status === 404 && _retry) {
            // The daemon restarted and forgot the session: a new one, once.
            const s = Object.assign({}, _sessions);
            delete s[Coral.chatId];
            _sessions = s;
            _create(_text);
            return;
        }
        if (_status !== 200) {
            let msg = "";
            try {
                msg = JSON.parse(_junk).error?.message ?? "";
            } catch (e) {}
            _fail(msg || I18n.tr("Coral didn't answer"));
            return;
        }
        Coral._agentDone();
    }
    function _fail(text) {
        _push({ role: "assistant", text: text, error: true, actions: [{ label: I18n.tr("Open Settings"), id: "settings", value: "coral" }], time: Date.now() });
        Coral._agentDone();
    }

    // The current conversation's MCP servers, when the app asks.
    function refreshServers() {
        const sid = _sessions[Coral.chatId];
        if (!sid) {
            CoralEngine._call("GET", "/coral/mcp", null, (ok, r) => servers = ok ? (r.servers ?? []).map(s => ({ name: s.name, status: "off", tools: [] })) : []);
            return;
        }
        CoralEngine._call("GET", "/coral/agent/" + sid, null, (ok, r) => {
            if (ok)
                servers = r.mcp ?? [];
        });
    }

    Component {
        id: request
        Process {
            id: req
            property string body: ""
            property string sid: ""
            stdinEnabled: true
            onStarted: {
                write(body);
                stdinEnabled = false;
            }
            stdout: SplitParser {
                onRead: line => {
                    if (root._req === req)
                        root._onLine(line);
                }
            }
            onExited: {
                if (root._req !== req)
                    return;
                root._req = null;
                root._finish(sid);
                req.destroy(1000);
            }
        }
    }
}
