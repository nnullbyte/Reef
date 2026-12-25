pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import qs.theme

// Coral's agent: a conversation that works with tools (read, search, edit, shell), skills,
// subagents and MCP servers, in Coral's daemon (coral/coral/sessions.py). This streams what it does
// into the conversation's messages:
//
//   { role: "assistant", text, reasoning }          what it says
//   { role: "tool", tool, args, state, result, ask, diff, added, removed, output, subs }
//        what it does: running, asking (ask: { id, preview, why, rule } waits for an answer), done,
//        denied or error; `output` is a command's as it comes, `subs` a subagent's steps.
//        tool "verify" is the folder's own check, "info" a word about the turn itself
//
//   CoralAgent.send("Fix the weather icon")    // Coral.ask() does this
//   CoralAgent.steer("in Spanish, please")     // said while it works
//   CoralAgent.answer(index, "yes" | "always" | "save" | "no" | "no: use the other one")
//   CoralAgent.stop(); CoralAgent.reset()       // reset: a new session (after an edit)
//
// Each conversation has a session of its own and goes on working while another one shows (runs);
// `running`, `context` and `changes` are the shown one's. A daemon that restarted gets a new
// session, given the conversation so far; undo carries on, since it goes by the conversation.
//
// With coral.computerUse the agent may also look at the screen and use the pointer and keyboard
// (screenshot, pointer, keyboard, windows, focus_window), asking before each step.
//
// Coral in control (screens/ComputerUse): from the first computer step of a turn until it
// ends, inControl is true and step is what it's doing (or asking); modules/coral/EdgeWindow
// shows the sign. Before each screenshot the daemon asks for the sign to be hidden
// (signHidden) and waits for /hidden, so the picture never shows it. stopControl() (the coralStop
// key) ends that turn at once.
Singleton {
    id: root

    property var _sessions: ({})          // conversation → session id
    // Sessions being made: conversation → what waits for it. One at a time, since the daemon
    // closes the one a conversation had when it makes another.
    property var _making: ({})
    property int _turns: 0
    // The turns under way: conversation → { turn, messages, text, req, retry, junk, status, loading }.
    property var runs: ({})
    readonly property var run: runs[Coral.chatId] ?? null
    readonly property bool running: run !== null
    readonly property bool working: Object.keys(runs).length > 0
    // The model being loaded for this turn ("" once it answers).
    readonly property string loading: run?.loading ?? ""
    // How full each conversation's context is ({ used, ctx, cached, read }) and what changed since it
    // began ({ files, added, removed }).
    property var contexts: ({})
    property var totals: ({})
    readonly property var context: contexts[Coral.chatId] ?? null
    readonly property var changes: totals[Coral.chatId] ?? null

    function sessionOf(chat) {
        return _sessions[chat] ?? "";
    }
    function messagesOf(chat) {
        return runs[chat]?.messages ?? null;
    }
    // Something in this conversation waits for the person.
    function asksIn(chat) {
        return (runs[chat]?.messages ?? []).some(m => m.state === "asking" && !(m.ask?.answered));
    }
    function _with(map, key, value) {
        const m = Object.assign({}, map);
        if (value === undefined)
            delete m[key];
        else
            m[key] = value;
        return m;
    }
    function _runSet(chat, fields) {
        if (runs[chat])
            runs = _with(runs, chat, Object.assign({}, runs[chat], fields));
    }

    function _model() {
        const m = Coral.chatModel || (Coral.options?.daemon?.model ?? "");
        return m || "default";
    }

    // ── Coral in control ────────────────────────────────────────
    readonly property var computerTools: ["screenshot", "watch", "pointer", "keyboard", "windows", "focus_window"]
    property string _controls: ""        // the conversation that took a computer step this turn
    readonly property bool inControl: _controls !== "" && runs[_controls] !== undefined
    property bool signHidden: false      // hidden for a screenshot, until it's taken
    readonly property var _control: Coral.options?.control
    readonly property bool sign: _control?.sign ?? true
    onSignChanged: _setDisplay()
    // The step under way: the last tool message still running or asking.
    readonly property int stepIndex: {
        const m = runs[_controls]?.messages ?? [];
        for (let i = m.length - 1; i >= 0; i--)
            if (m[i].role === "tool" && (m[i].state === "running" || m[i].state === "asking"))
                return i;
        return -1;
    }
    readonly property var step: stepIndex >= 0 ? runs[_controls].messages[stepIndex] : null
    readonly property bool asking: step?.state === "asking" && !(step?.ask?.answered)
    function answerStep(choice) {
        answer(stepIndex, choice, _controls);
    }
    function stopControl() {
        stop(_controls);
    }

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
        property string chat: ""
        onTriggered: {
            const sid = root._sessions[chat];
            if (sid)
                CoralEngine._call("POST", "/coral/agent/" + sid + "/hidden", {}, () => {});
        }
    }

    // ── a turn ──────────────────────────────────────────────────
    function send(text) {
        const chat = Coral.chatId;
        runs = _with(runs, chat, { turn: ++_turns, messages: Coral.messages, text: text, req: null, retry: false, junk: "", status: 0, loading: "" });
        Coral.status = "thinking";
        const sid = _sessions[chat];
        if (sid)
            _stream(chat, sid, text, true);
        else
            _create(chat, text);
    }

    // Make a session; `cb` runs before anything that waits for it.
    function _make(chat, body, cb, slow) {
        _making[chat] = [];
        CoralEngine._call("POST", "/coral/agent", Object.assign({ chat: chat, instructions: Coral.agentInstructions(body.cwd === "~"),
            computer: computerUse, images: imagesOn, display: _display() }, body), (ok, r) => {
            const waiting = _making[chat] ?? [];
            delete _making[chat];
            cb(ok, r);
            for (const next of waiting)
                next();
        }, slow);
    }

    function _create(chat, text) {
        const turn = runs[chat]?.turn;
        if (turn === undefined)
            return;                      // stopped meanwhile
        _sessions = _with(_sessions, chat, undefined);
        if (_making[chat]) {
            // The changes asked for one first: this one holds the conversation without the question.
            _making[chat].push(() => {
                if (runs[chat]?.turn === turn)
                    _create(chat, text);
            });
            return;
        }
        const history = (runs[chat]?.messages ?? []).slice(0, -1)
            .filter(m => (m.role === "user" || m.role === "assistant") && !m.error && (m.text ?? "") !== "")
            .map(m => ({ role: m.role, content: m.text }));
        const c = chat === Coral.chatId ? { folder: Coral.folder, mode: Coral.agentMode, model: _model() } : Coral.chats.find(c => c.id === chat);
        const folder = c?.folder || "~";
        CoralEngine.start();
        _make(chat, { cwd: folder, model: c?.model || _model(), mode: Coral.normalMode(c?.mode), history: history }, (ok, r) => {
            if (runs[chat]?.turn !== turn)
                return;                  // stopped meanwhile
            if (!ok) {
                _fail(chat, folder === "~" ? I18n.tr("Coral couldn't start: %1", r) : I18n.tr("Coral couldn't start working in %1: %2", folder, r));
                return;
            }
            _sessions = _with(_sessions, chat, r.id);
            _stream(chat, r.id, text, false);
        }, true);
    }

    // Said while it works: it reads it at its next step.
    function steer(text) {
        const chat = Coral.chatId, sid = _sessions[chat];
        if (!running || !sid)
            return;
        _push(chat, { role: "user", text: text, time: Date.now(), files: [], steered: true });
        CoralEngine._call("POST", "/coral/agent/" + sid + "/steer", { text: text }, () => {});
    }

    // The session forgets: the next send starts a new one with the conversation so far.
    function reset(chat) {
        chat = chat ?? Coral.chatId;
        const sid = _sessions[chat];
        if (!sid)
            return;
        CoralEngine._call("POST", "/coral/agent/" + sid + "/close", {}, () => {});
        _sessions = _with(_sessions, chat, undefined);
    }
    // The session, made if there isn't one yet (undo and changes after the daemon restarted): cb(id, or "").
    function ensure(cb) {
        const chat = Coral.chatId;
        if (_sessions[chat])
            return cb(_sessions[chat]);
        if (chat === "" || Coral.folder === "")
            return cb("");
        if (_making[chat]) {
            _making[chat].push(() => chat === Coral.chatId ? ensure(cb) : cb(_sessions[chat] ?? ""));
            return;
        }
        const history = Coral.messages.filter(m => (m.role === "user" || m.role === "assistant") && !m.error && (m.text ?? "") !== "").map(m => ({ role: m.role, content: m.text }));
        _make(chat, { cwd: Coral.folder, model: _model(), mode: Coral.agentMode, history: history }, (ok, r) => {
            if (ok)
                _sessions = _with(_sessions, chat, r.id);
            cb(ok ? r.id : "");
        });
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

    function answer(index, choice, chat) {
        chat = chat ?? Coral.chatId;
        const m = (runs[chat]?.messages ?? [])[index];
        const sid = _sessions[chat];
        if (!m?.ask || !sid)
            return;
        _set(chat, index, { ask: Object.assign({}, m.ask, { answered: choice }), state: choice.startsWith("no") ? "denied" : "running" });
        CoralEngine._call("POST", "/coral/agent/" + sid + "/answer", { ask: m.ask.id, answer: choice }, () => {});
    }

    function stop(chat) {
        chat = chat ?? Coral.chatId;
        const r = runs[chat];
        if (!r)
            return;
        if (_controls === chat) {
            _controls = "";
            signHidden = false;
            hideSettle.stop();
        }
        const sid = _sessions[chat];
        if (sid)
            CoralEngine._call("POST", "/coral/agent/" + sid + "/stop", {}, () => {});
        if (r.req) {
            r.req.over = true;
            r.req.running = false;
            r.req.destroy(1000);
        }
        // What was still running or asking stops where it is.
        _put(chat, r.messages.map(m => m.role === "tool" && (m.state === "running" || m.state === "asking")
            ? Object.assign({}, m, { state: "denied", ask: m.ask ? Object.assign({}, m.ask, { answered: "no" }) : undefined }) : m));
        _end(chat, true);
    }
    // The turn is over: its messages go to the conversation.
    function _end(chat, stopped) {
        const messages = runs[chat]?.messages ?? [];
        if (_controls === chat) {
            _controls = "";
            signHidden = false;
        }
        runs = _with(runs, chat, undefined);
        Coral._agentDone(chat, messages, stopped);
    }

    // ── the stream ──────────────────────────────────────────────
    function _stream(chat, sid, text, mayRetry) {
        const req = request.createObject(root, {
            body: JSON.stringify({ text: text }),
            chat: chat,
            command: CoralEngine.curl(["-N", "-m", "86400", "-X", "POST", "-H", "Content-Type: application/json",
                "--data-binary", "@-", "-w", "\n__REEF_STATUS__ %{http_code}\n", CoralEngine.base + "/coral/agent/" + sid + "/send"])
        });
        _runSet(chat, { req: req, retry: mayRetry, junk: "", status: 0 });
        req.running = true;
    }

    function _put(chat, messages) {
        _runSet(chat, { messages: messages });
        if (chat === Coral.chatId)
            Coral.messages = messages;
    }
    function _set(chat, index, fields) {
        const m = (runs[chat]?.messages ?? []).slice();
        if (index < 0 || index >= m.length)
            return;
        m[index] = Object.assign({}, m[index], fields);
        _put(chat, m);
    }
    function _push(chat, msg) {
        _put(chat, (runs[chat]?.messages ?? []).concat([msg]));
    }
    // The tool message an event belongs to: the last one for that tool ("" = any) still under way.
    function _toolIndex(chat, name) {
        const m = runs[chat]?.messages ?? [];
        for (let i = m.length - 1; i >= 0; i--)
            if (m[i].role === "tool" && (name === "" || m[i].tool === name) && (m[i].state === "running" || m[i].state === "asking"))
                return i;
        return -1;
    }

    function _onLine(chat, chunk) {
        for (const raw of chunk.split(/\r?\n/)) {
            const line = raw.trim();
            if (line === "" || !runs[chat])
                continue;
            if (line.startsWith("__REEF_STATUS__ ")) {
                _runSet(chat, { status: parseInt(line.slice(16)) });
                continue;
            }
            if (!line.startsWith("data:")) {
                _runSet(chat, { junk: runs[chat].junk + line });
                continue;
            }
            let ev = null;
            try {
                ev = JSON.parse(line.slice(5));
            } catch (e) {
                continue;
            }
            _event(chat, ev);
        }
    }

    function _event(chat, ev) {
        const msgs = runs[chat].messages;
        const last = msgs[msgs.length - 1];
        const d = ev.data ?? {};
        const shown = chat === Coral.chatId;
        if (ev.kind !== "loading" && runs[chat].loading !== "")
            _runSet(chat, { loading: "" });
        switch (ev.kind) {
        case "loading":
            _runSet(chat, { loading: ev.text });
            break;
        case "text":
        case "think":
            if (last?.role !== "assistant" || last.error)
                _push(chat, { role: "assistant", text: "", reasoning: "", raw: "", actions: [], time: Date.now(), model: _model() });
            {
                const i = runs[chat].messages.length - 1;
                const cur = runs[chat].messages[i];
                if (ev.kind === "text") {
                    const raw = (cur.raw ?? cur.text ?? "") + ev.text;
                    const p = Coral._parse(raw);
                    _set(chat, i, { raw: raw, text: p.text, actions: p.actions, time: Date.now() });
                } else {
                    _set(chat, i, { reasoning: (cur.reasoning ?? "") + ev.text });
                }
            }
            if (shown)
                Coral.status = "replying";
            break;
        case "sign":
            if (ev.text === "hide") {
                signHidden = true;
                hideSettle.chat = chat;
                hideSettle.restart();
            } else {
                signHidden = false;
            }
            break;
        case "tool_call":
            if (computerTools.includes(ev.text))
                _controls = chat;
            _push(chat, { role: "tool", tool: ev.text, args: d.args ?? {}, state: "running", time: Date.now() });
            if (shown)
                Coral.status = "replying";
            break;
        case "ask": {
            const i = _toolIndex(chat, ev.text);
            const ask = { id: d.ask, preview: d.preview ?? "", why: d.why ?? "", rule: d.rule ?? "", answered: "" };
            if (i >= 0)
                _set(chat, i, { state: "asking", ask: ask });
            else
                _push(chat, { role: "tool", tool: ev.text, args: d.args ?? {}, state: "asking", ask: ask, time: Date.now() });
            if (!shown)
                Coral._update(chat, { unread: true });
            break;
        }
        case "output": {
            const i = _toolIndex(chat, "");
            if (i >= 0)
                _set(chat, i, { output: ((runs[chat].messages[i].output ?? "") + ev.text).slice(-20000) });
            break;
        }
        case "sub": {
            const i = _toolIndex(chat, "agent");
            if (i >= 0 && d.kind === "tool_call")
                _set(chat, i, { subs: (runs[chat].messages[i].subs ?? []).concat([{ tool: d.tool, args: d.args ?? {} }]).slice(-40) });
            break;
        }
        case "tool_result": {
            const i = _toolIndex(chat, ev.text);
            const result = String(d.result ?? "");
            const state = d.denied ? "denied" : result.startsWith("ERROR") ? "error" : "done";
            if (i >= 0)
                _set(chat, i, { state: state, result: result, images: d.images ?? [], progress: null, diff: d.diff ?? "", added: d.added ?? 0, removed: d.removed ?? 0,
                    took: Date.now() - (runs[chat].messages[i].time ?? Date.now()) });
            Coral._keep(chat, runs[chat].messages);
            if (["edit", "shell", "agent"].includes(ev.text))
                CoralWork.touched(chat);
            if ((d.images ?? []).length > 0)
                CoralImages.listGallery();
            break;
        }
        case "verify": {
            const i = _toolIndex(chat, "verify");
            if (d.state === "running") {
                // Its question may have made a row for it already.
                const j = _toolIndex(chat, "shell");
                if (j >= 0 && runs[chat].messages[j].args?.command === ev.text)
                    _set(chat, j, { tool: "verify" });
                else
                    _push(chat, { role: "tool", tool: "verify", args: { command: ev.text }, state: "running", time: Date.now() });
            } else if (i >= 0) {
                _set(chat, i, { state: d.state === "skipped" ? "denied" : d.state, result: d.result ?? "" });
            }
            break;
        }
        case "context":
            contexts = _with(contexts, chat, d);
            break;
        case "changes":
            totals = _with(totals, chat, d);
            CoralWork.changed(chat);
            break;
        case "image_progress": {
            // make_image's steps and live preview (apps/CoralImages, in a chat).
            const i = _toolIndex(chat, "make_image");
            if (i < 0)
                break;
            const was = runs[chat].messages[i].progress ?? {};
            _set(chat, i, { progress: d.kind === "progress" ? Object.assign({}, was, { step: d.step, total: d.total })
                : d.kind === "preview" ? Object.assign({}, was, { preview: d.path, tick: (was.tick ?? 0) + 1 }) : was });
            break;
        }
        case "info":
            _push(chat, { role: "tool", tool: "info", args: {}, state: "done", result: _info(d.why, ev.text), time: Date.now() });
            break;
        case "error":
            _push(chat, { role: "assistant", text: ev.text, error: true, actions: [], time: Date.now() });
            break;
        }
    }
    // The daemon's words about a turn, in the person's language.
    function _info(why, text) {
        return ({ compact: I18n.tr("Summed up the earlier part to make room"), limit: I18n.tr("It used all its steps"), loop: I18n.tr("It was repeating itself"),
            blind: I18n.tr("This model can't see pictures") })[why] ?? text;
    }

    function _finish(chat) {
        const r = runs[chat];
        if (r.status === 404 && r.retry) {
            // The daemon restarted and forgot the session: a new one, once.
            _sessions = _with(_sessions, chat, undefined);
            _create(chat, r.text);
            return;
        }
        if (r.status !== 200) {
            let msg = "";
            try {
                msg = JSON.parse(r.junk).error?.message ?? "";
            } catch (e) {}
            _fail(chat, msg || I18n.tr("Coral didn't answer"));
            return;
        }
        _end(chat, false);
    }
    function _fail(chat, text) {
        _push(chat, { role: "assistant", text: text, error: true, actions: [{ label: I18n.tr("Open Settings"), id: "settings", value: "coral" }], time: Date.now() });
        _end(chat, false);
    }

    Component {
        id: request
        Process {
            id: req
            property string body: ""
            property string chat: ""
            property bool over: false
            stdinEnabled: true
            onStarted: {
                write(body);
                stdinEnabled = false;
            }
            stdout: SplitParser {
                onRead: line => {
                    if (!req.over)
                        root._onLine(req.chat, line);
                }
            }
            onExited: {
                if (over)
                    return;
                over = true;
                if (root.runs[chat])
                    root._finish(chat);
                req.destroy(1000);
            }
        }
    }
}
