pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import qs.theme

// Dictation (screens/Dictation): what you say is typed into the focused window.
//
//   Super+K held: listens until it's let go. Tapped (let go within dictation-tap): keeps
//   listening until it's pressed again, or Done.
//   Dictation.pressed(); Dictation.released()   // the keybind (modules/Commands)
//   Dictation.done(); Dictation.cancel(); Dictation.togglePause()   // the island's buttons
//
//   listening   ffmpeg records the default source (16 kHz mono) into a segment and prints
//               its level (the waves and the island's bars). While you speak, the words so
//               far are written down every dictation-partial by whisper's tiny model, when
//               this computer has it.
//   paused      the segment ends; resuming starts the next one
//   writing     the segments are joined and written down the way Coral listens
//               (coral.listen: Coral's daemon, this computer or the cloud; CoralVoice.sttCommand)
//   tidying     coral.dictation.tidy: Coral's model fixes punctuation and drops filler words
//   then        wtype types it into the focused window (the island never takes the keyboard)
//
// Nothing is sent anywhere unless Coral listens in the cloud or tidies with a cloud model.
Singleton {
    id: root

    readonly property var options: Config.options.coral?.dictation

    // idle | listening | paused | writing | tidying
    property string phase: "idle"
    readonly property bool active: phase !== "idle"
    property string screen: ""
    property real level: 0
    property string transcript: ""        // the words so far (partials), then what's typed
    property string language: options?.language ?? "auto"
    property bool held: false              // a hold (stops on release), not a tap
    property bool heard: false

    readonly property bool available: (options?.enabled ?? true) && CoralVoice.canListen
    readonly property string runDir: CoralVoice.runDir

    // ── the key ─────────────────────────────────────────────────
    property real _pressedAt: 0
    function pressed() {
        if (active) {
            // Tapped to keep listening: this press ends it.
            if (!held)
                done();
            return;
        }
        _pressedAt = Date.now();
        held = true;
        start();
    }
    function released() {
        if (!active || !held)
            return;
        if (Date.now() - _pressedAt < Tokens.dictationTap)
            held = false;           // a tap: keep listening
        else
            done();
    }

    // ── the session ─────────────────────────────────────────────
    property var _segments: []
    property real _started: 0
    property real _segmentStart: 0
    property real _spoken: 0               // seconds recorded before the current segment
    property var _room: ({})

    function start() {
        if (active || CoralVoice.active)
            return;
        if (!available) {
            Toasts.show({ text: (options?.enabled ?? true) ? I18n.tr("Dictation needs %1", CoralVoice.missing || I18n.tr("a way to listen")) : I18n.tr("Dictation is off"), icon: "mic_off" });
            return;
        }
        screen = Monitors.focused;
        transcript = "";
        heard = false;
        _segments = [];
        _spoken = 0;
        _started = Date.now();
        _room = {};
        Sounds.play("listen");
        _record();
        noSpeech.restart();
    }

    function _record() {
        const file = runDir + "/dictate-" + _segments.length + ".wav";
        _segments = _segments.concat([file]);
        phase = "listening";
        level = 0;
        _segmentStart = Date.now();
        rec.command = ["sh", "-c", "mkdir -p \"$1\" && exec setpriv --pdeathsig TERM ffmpeg -nostdin -hide_banner -loglevel error -nostats -f pulse -i default -ac 1 -ar 16000 "
            + "-filter_complex '[0:a]asplit[r][m];[m]astats=metadata=1:reset=1,ametadata=mode=print:key=lavfi.astats.Overall.RMS_level:file=-:direct=1,anullsink' "
            + "-map '[r]' -y \"$2\"", "sh", runDir, file];
        rec.running = true;
    }

    function togglePause() {
        if (phase === "listening") {
            phase = "paused";
            level = 0;
            _spoken += (Date.now() - _segmentStart) / 1000;
            rec.signal(2);
        } else if (phase === "paused") {
            _record();
        }
    }

    function done() {
        if (phase !== "listening" && phase !== "paused")
            return;
        noSpeech.stop();
        if (!heard) {
            cancel();
            return;
        }
        if (phase === "listening")
            _spoken += (Date.now() - _segmentStart) / 1000;
        const wasListening = phase === "listening";
        if (partial.running)
            partial.running = false;
        phase = "writing";
        level = 0;
        if (wasListening)
            rec.signal(2);       // ffmpeg finishes the file; onExited writes it down
        else
            _join();
    }

    function cancel() {
        phase = "idle";
        level = 0;
        held = false;
        noSpeech.stop();
        if (rec.running)
            rec.signal(15);
        for (const p of [partial, stt, tidier, joiner])
            if (p.running)
                p.running = false;
    }

    Timer {
        id: noSpeech
        interval: CoralVoice.noSpeechMs
        onTriggered: {
            if (root.phase === "listening" && !root.heard) {
                root.cancel();
                Toasts.show({ text: I18n.tr("I didn't hear anything"), icon: "hearing" });
            }
        }
    }

    // Music pauses while you dictate, and comes back after (only if dictation paused it).
    property bool _pausedMedia: false
    onActiveChanged: {
        if (active && Media.playing) {
            Media.togglePlaying();
            _pausedMedia = true;
        } else if (!active && _pausedMedia) {
            _pausedMedia = false;
            if (!Media.playing)
                Media.togglePlaying();
        }
    }

    Process {
        id: rec
        stdout: SplitParser {
            onRead: line => {
                const db = CoralVoice.dbOf(line);
                if (isNaN(db))
                    return;
                root.level = Math.max(0, Math.min(1, (db - Math.max(CoralVoice.silenceDb - 18, root._room.floor ?? -60)) / 40));
                if (root.phase === "listening" && CoralVoice.isSpeech(db, root._room, root.heard)) {
                    root.heard = true;
                    noSpeech.stop();
                }
            }
        }
        onExited: {
            if (root.phase === "writing")
                root._join();
        }
    }

    // ── the words so far ────────────────────────────────────────
    // whisper's tiny model on what's recorded (read past ffmpeg's unfinished header).
    readonly property bool _partials: CoralVoice.tinyModel !== "" && CoralVoice.sttBin !== ""
    Timer {
        interval: Tokens.dictationPartial
        repeat: true
        running: root.phase === "listening" && root.heard && root._partials
        onTriggered: {
            if (partial.running)
                return;
            const file = root._segments[root._segments.length - 1];
            const seconds = (Date.now() - root._segmentStart) / 1000;
            partial._out = "";
            partial.command = root._partialCommand(file, seconds);
            partial.running = true;
        }
    }
    function _partialCommand(file, seconds) {
        // Earlier segments' words stay; this one's are written down again.
        const stt = CoralVoice.sttCommand(runDir + "/dictate-part.wav", language, seconds, "dictate-part", CoralVoice.tinyModel);
        return ["sh", "-c", "ffmpeg -nostdin -loglevel error -y -ignore_length 1 -i \"$1\" -c copy \"$2\" && shift 2 && exec \"$@\"",
            "sh", file, runDir + "/dictate-part.wav"].concat(stt);
    }
    property string _before: ""            // finished segments' words
    Process {
        id: partial
        property string _out: ""
        stdout: SplitParser {
            splitMarker: ""
            onRead: data => partial._out += data
        }
        onExited: {
            if (root.phase !== "listening")
                return;
            const r = CoralVoice.parseStt(_out, false);
            if (r.text !== "")
                root.transcript = (root._before + " " + r.text).trim();
        }
    }
    onPhaseChanged: {
        if (phase === "paused")
            _before = transcript;
        else if (phase === "idle")
            _before = "";
    }

    // ── writing it down ─────────────────────────────────────────
    function _join() {
        const out = runDir + "/dictate.wav";
        if (_segments.length === 1) {
            joiner.command = ["cp", _segments[0], out];
        } else {
            const inputs = [];
            for (const f of _segments)
                inputs.push("-i", f);
            joiner.command = ["ffmpeg", "-nostdin", "-loglevel", "error", "-y"].concat(inputs,
                ["-filter_complex", "concat=n=" + _segments.length + ":v=0:a=1", out]);
        }
        joiner.command = ["sh", "-c", "mkdir -p \"$0\" && exec \"$@\"", runDir].concat(joiner.command);
        joiner.running = true;
    }
    Process {
        id: joiner
        onExited: {
            if (root.phase !== "writing")
                return;
            stt._out = "";
            stt.command = CoralVoice.sttCommand(root.runDir + "/dictate.wav", root.language, root._spoken, "dictate");
            stt.running = true;
        }
    }
    Process {
        id: stt
        property string _out: ""
        stdout: SplitParser {
            splitMarker: ""
            onRead: data => stt._out += data
        }
        onExited: {
            if (root.phase !== "writing")
                return;
            const r = CoralVoice.parseStt(_out, CoralVoice.cloudListen || CoralVoice.coralListen);
            if (r.error !== "") {
                root.cancel();
                Toasts.show({ text: I18n.tr("Couldn't write it down: %1", r.error), icon: "error" });
                return;
            }
            if (!/[0-9A-Za-zÀ-ɏ]/.test(r.text)) {
                root.cancel();
                Toasts.show({ text: I18n.tr("I didn't catch that"), icon: "hearing" });
                return;
            }
            root.transcript = r.text;
            if (root.options?.tidy)
                root._tidy(r.text);
            else
                root._type(r.text);
        }
    }

    // ── tidying ─────────────────────────────────────────────────
    function _tidy(text) {
        phase = "tidying";
        tidier._out = "";
        tidier.text = text;
        tidier.input = JSON.stringify({
            model: Coral.model || Coral.target?.model || "default",
            stream: false,
            temperature: 0.1,
            messages: [{ role: "system", content: "You clean up dictated text. Fix punctuation, capitalization and obvious mishearings, and drop filler words (um, uh, eh, este, o sea). Keep the language, the words and the meaning. Reply with the cleaned text only." },  // i18n: keep (for the model)
                { role: "user", content: text }]
        });
        tidier.command = Coral.curl(Coral.cloudChat, Coral.target.endpoint, "chat/completions",
            ["-m", "60", "-X", "POST", "-H", "Content-Type: application/json", "--data-binary", "@-"]);
        tidier.running = true;
    }
    Process {
        id: tidier
        property string _out: ""
        property string text: ""
        property string input: ""
        stdinEnabled: true
        onStarted: {
            write(input);
            stdinEnabled = false;
        }
        stdout: SplitParser {
            splitMarker: ""
            onRead: data => tidier._out += data
        }
        onExited: {
            stdinEnabled = true;
            if (root.phase !== "tidying")
                return;
            let clean = "";
            try {
                clean = (JSON.parse(_out).choices?.[0]?.message?.content ?? "").trim();
            } catch (e) {}
            // A model that thinks out loud: keep what's after its thinking.
            clean = clean.replace(/<think>[\s\S]*?<\/think>/g, "").trim();
            root._type(clean !== "" ? clean : text);
        }
    }

    // ── typing ──────────────────────────────────────────────────
    function _type(text) {
        transcript = text;
        phase = "idle";
        held = false;
        Quickshell.execDetached(["wtype", "--", text]);
    }
}
