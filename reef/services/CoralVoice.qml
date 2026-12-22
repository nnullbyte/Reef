pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Hyprland

// Coral's voice mode (SURFACES.md → Coral → Voice). Listens, writes down what was said,
// asks Coral, and speaks the reply.
//
//   CoralVoice.start()    // Super+C, the mic in the Coral tab
//   CoralVoice.done()     // Stop while listening: that's all I'm saying
//   CoralVoice.cancel()   // Escape, Stop otherwise
//
//   listening     ffmpeg records the default source (16 kHz mono) and prints its RMS level
//                 about 20 times a second; it stops by itself after silenceMs of quiet
//                 once speech was heard (or noSpeechMs with nothing, or maxListenMs)
//   transcribing  whisper-cli (whisper.cpp), Coral's daemon (coral.listen = "coral": the
//                 same voice the terminal app and `coral listen` use), or the cloud's /audio/transcriptions
//                 (coral.listen = "cloud", e.g. Groq's whisper-large-v3-turbo), with the
//                 language detected
//   thinking      Coral.ask(transcript), streaming as in chat
//   speaking      piper (or the cloud's /audio/speech when coral.speech = "cloud" and the
//                 cloud voice speaks that language) renders the reply, ffmpeg
//                 plays it in real time and prints its level again (the Pearl pulses)
//
// Models live in coral.voiceDir (default Coral's ~/.local/share/coral/voice, and the older
// ~/.local/share/reef/voice is still read): the first ggml-*.bin
// is whisper's; each <lang>_<REGION>-<name>-<quality>.onnx (with its .onnx.json) is a
// piper voice for <lang>. Local parts send nothing anywhere; cloud parts send the
// recording or the reply's text to coral.cloud only.
Singleton {
    id: root

    readonly property var options: Config.options.coral

    // idle | listening | transcribing | thinking | speaking
    property string phase: "idle"
    readonly property bool active: phase !== "idle"
    // The monitor it shows on (the focused one when it started).
    property string screen: ""
    // 0..1, the voice's loudness while listening or speaking.
    property real level: 0
    property bool heard: false
    property string transcript: ""
    property string language: ""

    // ── what's installed ────────────────────────────────────────
    // Settings, with their defaults: a reload that changes Config's shape can leave these
    // unread for a moment, and an undefined threshold would never hear anyone.
    readonly property real silenceDb: options?.silenceDb ?? -42
    readonly property real marginDb: options?.speechMarginDb ?? 10
    readonly property int silenceMs: options?.silenceMs ?? 1400
    readonly property int noSpeechMs: options?.noSpeechMs ?? 8000
    readonly property int maxListenMs: options?.maxListenMs ?? 30000
    readonly property string listenLanguage: options?.listenLanguage || "auto"

    // Coral's folder: its builds of whisper.cpp and piper (bin/) and its models (voice/), set up
    // by Coral itself (`coral setup voice`, or its daemon at start).
    readonly property string coralData: (Quickshell.env("XDG_DATA_HOME") || Quickshell.env("HOME") + "/.local/share") + "/coral"
    readonly property string voiceDir: (options?.voiceDir ?? "") !== "" ? options.voiceDir : coralData + "/voice"
    readonly property string oldVoiceDir: (Quickshell.env("XDG_DATA_HOME") || Quickshell.env("HOME") + "/.local/share") + "/reef/voice"
    readonly property string runDir: (Quickshell.env("XDG_RUNTIME_DIR") || "/tmp") + "/reef"
    property string sttBin: ""
    property string ttsBin: ""
    property string sttModel: ""
    property string serverBin: ""        // whisper-server, for the wake word
    property string tinyModel: ""        // ggml-tiny*.bin, for the wake word
    property var voices: ({})            // "es" → ".../es_AR-daniela-high.onnx"
    // Local or cloud (coral.listen, coral.speech); the cloud is coral.cloud with Coral's key.
    readonly property bool cloudListen: options?.listen === "cloud"
    readonly property bool cloudSpeech: options?.speech === "cloud"
    // Coral's daemon listens and speaks (coral/coral/voice.py): it says what's missing itself.
    readonly property bool coralListen: options?.listen === "coral"
    readonly property bool coralSpeech: options?.speech === "coral"
    readonly property bool localListen: sttBin !== "" && sttModel !== ""
    readonly property bool localSpeak: ttsBin !== "" && Object.keys(voices).length > 0
    readonly property bool canListen: coralListen || (cloudListen ? Coral.hasKey : localListen)
    readonly property bool canSpeak: coralSpeech || (cloudSpeech && Coral.hasKey) || localSpeak
    readonly property bool available: (options?.voice ?? true) && canListen
    // What's missing, for Settings → Coral.
    readonly property string missing: [
        cloudListen && !Coral.hasKey ? I18n.tr("a cloud API key") : "",
        !cloudListen && !coralListen && sttBin === "" ? "whisper-cli (whisper.cpp)" : "",
        !cloudListen && !coralListen && sttModel === "" ? I18n.tr("a whisper model (ggml-*.bin) in %1", voiceDir) : "",
        cloudSpeech && !Coral.hasKey ? I18n.tr("a cloud API key") : "",
        !cloudSpeech && !coralSpeech && ttsBin === "" ? "piper" : "",
        !cloudSpeech && !coralSpeech && Object.keys(voices).length === 0 ? I18n.tr("a piper voice (*.onnx) in %1", voiceDir) : ""
    ].filter((s, i, all) => s !== "" && all.indexOf(s) === i).join(", ")

    // whisper's language names (the cloud reports "Spanish") → codes.
    readonly property var _codes: ({ english: "en", spanish: "es", portuguese: "pt", french: "fr", german: "de", italian: "it", catalan: "ca", dutch: "nl", russian: "ru", japanese: "ja", chinese: "zh", korean: "ko", arabic: "ar" })
    function _code(lang) {
        lang = (lang ?? "").toLowerCase();
        return _codes[lang] ?? (lang.length === 2 ? lang : "");
    }

    function rescan() {
        scan._out = "";
        // Coral's own builds (coral/coral/essentials.py: ~/.local/share/coral/bin) come first.
        scan.command = ["sh", "-c", "PATH=\"$2/bin:$PATH\"; for b in whisper-cli whisper-cpp; do p=$(command -v $b) && { echo \"stt $p\"; break; }; done; "
            // Arch's AUR package calls it piper-tts (extra/piper is a mouse app); a plain
            // `piper` counts only if it takes a voice model.
            + "if p=$(command -v piper-tts); then echo \"tts $p\"; elif p=$(command -v piper) && \"$p\" --help 2>&1 | grep -q -- --model; then echo \"tts $p\"; fi; "
            + "p=$(command -v whisper-server) && echo \"server $p\"; "
            + "for f in \"$1\"/ggml-*.bin \"$3\"/ggml-*.bin; do [ -f \"$f\" ] && echo \"model $f\"; done; "
            + "for f in \"$1\"/*.onnx \"$3\"/*.onnx; do [ -f \"$f\" ] && [ -f \"$f.json\" ] && echo \"voice $f\"; done; true", "sh", voiceDir, coralData, oldVoiceDir];
        scan.running = true;
    }
    Component.onCompleted: rescan()
    onVoiceDirChanged: rescan()

    Process {
        id: scan
        property string _out: ""
        stdout: SplitParser {
            onRead: line => scan._out += line + "\n"
        }
        onExited: {
            let stt = "", tts = "", model = "", server = "", tiny = "";
            const v = {};
            for (const line of _out.split("\n")) {
                const i = line.indexOf(" ");
                const kind = line.slice(0, i), path = line.slice(i + 1);
                if (kind === "stt")
                    stt = path;
                else if (kind === "tts")
                    tts = path;
                else if (kind === "server")
                    server = path;
                else if (kind === "model" && /ggml-tiny/.test(path))
                    tiny = path;
                else if (kind === "model" && model === "")
                    model = path;
                else if (kind === "voice") {
                    const lang = path.split("/").pop().split(/[_-]/)[0];
                    if (lang && !v[lang])
                        v[lang] = path;
                }
            }
            root.sttBin = stt;
            root.ttsBin = tts;
            root.sttModel = model || tiny;
            root.serverBin = server;
            root.tinyModel = tiny;
            root.voices = v;
        }
    }

    // Music pauses while Coral listens and talks (it hears you, you hear it), and comes
    // back when it's done, only if it was Coral that paused it.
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

    // ── the conversation ────────────────────────────────────────
    function start() {
        if (active)
            return;
        if (Dictation.active)
            Dictation.cancel();
        if (!available) {
            if (options.voice)
                Toasts.show({ text: I18n.tr("Coral's voice needs %1", missing), icon: "mic_off" });
            Actions.islandRequested("coral");
            return;
        }
        Coral.stop();
        screen = Monitors.focused;
        _listen(noSpeechMs);
    }

    // ffmpeg's microphone, for here, Dictation and CoralWake: 16 kHz mono straight from the sound
    // server (so ffmpeg doesn't resample), its loudness printed about 20 times a second.
    readonly property string mic: "-f pulse -sample_rate 16000 -channels 1 -i default "
        + "-filter_complex '[0:a]asplit[r][m];[m]astats=metadata=1:reset=1:measure_perchannel=none:measure_overall=RMS_level,ametadata=mode=print:key=lavfi.astats.Overall.RMS_level:file=-:direct=1,anullsink' -map '[r]'"

    // Record until a pause after speech (or nothing for `wait` ms).
    property bool followingUp: false
    function _listen(wait) {
        transcript = "";
        language = "";
        heard = false;
        level = 0;
        phase = "listening";
        Sounds.play("listen");
        noSpeech.interval = wait;
        rec.command = ["sh", "-c", "mkdir -p \"$1\" && exec setpriv --pdeathsig TERM ffmpeg -nostdin -hide_banner -loglevel error -nostats " + mic + " -y \"$1/coral-in.wav\"", "sh", runDir];
        rec.running = true;
        _listenStart = Date.now();
        _room = CoralWake.floor !== undefined ? { floor: CoralWake.floor } : {};
        noSpeech.restart();
        maxListen.restart();
    }

    // The wake word came with the request ("hey Coral, set a timer…"): write the clip down
    // and ask, without the phrase. Nothing left after it: listen as usual.
    property bool _fromWake: false
    function fromClip(path) {
        if (active || !available)
            return;
        Coral.stop();
        screen = Monitors.focused;
        transcript = "";
        language = "";
        heard = true;
        level = 0;
        phase = "transcribing";
        _fromWake = true;
        _listenStart = Date.now() - (options?.wakeMaxMs ?? 7000);
        _transcribe(path);
    }

    // Stop listening and use what was said (nothing heard: cancel).
    function done() {
        if (phase !== "listening")
            return;
        if (!heard) {
            cancel();
            return;
        }
        _stopRecording();
    }

    function cancel() {
        const was = phase;
        followingUp = false;
        phase = "idle";
        level = 0;
        silence.stop();
        noSpeech.stop();
        maxListen.stop();
        if (rec.running)
            rec.signal(15);
        if (stt.running)
            stt.running = false;
        if (synth.running)
            synth.running = false;
        if (play.running)
            play.running = false;
        if (was === "thinking")
            Coral.stop();
    }

    // Type instead: leave voice for the chat.
    function typeInstead() {
        cancel();
        Actions.islandRequested("coral");
    }

    function _stopRecording() {
        silence.stop();
        noSpeech.stop();
        maxListen.stop();
        phase = "transcribing";
        level = 0;
        // SIGINT lets ffmpeg finish the file.
        rec.signal(2);
    }

    // Speech is what stands out from the room: louder than silenceDb and marginDb above the
    // background (music, a fan), which `floor` follows: down at once, up slowly (~10 s), so
    // talking doesn't raise it much. Each listener keeps its own { floor }.
    function isSpeech(db, room, talking) {
        if (room.floor === undefined)
            room.floor = db;
        else if (db < room.floor)
            room.floor += (db - room.floor) * 0.3;
        else
            room.floor += (db - room.floor) * 0.005;
        // Once someone is talking, softer words still count (half the margin), so a quiet
        // syllable doesn't end the sentence.
        return db > Math.max(silenceDb, room.floor + (talking ? marginDb / 2 : marginDb));
    }
    // Readings in dB from an ffmpeg astats line, or NaN.
    function dbOf(line) {
        const m = line.match(/RMS_level=(-?[\d.]+|-inf)/);
        return !m ? NaN : m[1] === "-inf" ? -120 : parseFloat(m[1]);
    }
    property var _room: ({})

    function _onLevel(line) {
        const db = dbOf(line);
        if (isNaN(db))
            return;
        // The pulse shows loudness above the room, so music doesn't keep the Pearl jumping.
        root.level = Math.max(0, Math.min(1, (db - Math.max(silenceDb - 18, (_room.floor ?? -60)) ) / 40));
        if (phase !== "listening")
            return;
        if (isSpeech(db, _room, heard)) {
            heard = true;
            noSpeech.stop();
            silence.stop();
        } else if (heard && !silence.running) {
            silence.restart();
        }
    }

    Timer {
        id: silence
        interval: root.silenceMs
        onTriggered: root.done()
    }
    Timer {
        id: noSpeech
        interval: root.noSpeechMs
        onTriggered: {
            if (root.phase !== "listening" || root.heard)
                return;
            if (root.followingUp) {
                root.followingUp = false;
                root.cancel();
            } else {
                root.cancel();
                Toasts.show({ text: I18n.tr("I didn't hear anything"), icon: "hearing" });
            }
        }
    }
    Timer {
        id: maxListen
        interval: root.maxListenMs
        onTriggered: root.done()
    }

    Process {
        id: rec
        stdout: SplitParser {
            onRead: line => root._onLevel(line)
        }
        onExited: {
            if (root.phase === "transcribing")
                root._transcribe();
        }
    }

    property real _listenStart: 0

    function _transcribe(file) {
        file = file ?? runDir + "/coral-in.wav";
        stt._out = "";
        stt.command = sttCommand(file, root.listenLanguage, (Date.now() - _listenStart) / 1000, "coral-in");
        stt.running = true;
    }

    // The command that writes `file` down (`seconds` long) the way coral.listen says: Coral's
    // daemon, the cloud, or whisper-cli here (`name`: its output file in runDir). `model`
    // overrides whisper's model (dictation's quick passes use the tiny one). Its output goes
    // to parseStt(). Dictation uses these too.
    function sttCommand(file, language, seconds, name, model) {
        if (coralListen && !model) {
            Quickshell.execDetached(["systemctl", "--user", "start", "--no-block", "coral.service"]);
            return ["curl", "-sS", "-m", "120", "--retry-connrefused", "--retry", "5", "--retry-delay", "1",
                "-H", "Content-Type: application/json", "-d", JSON.stringify({ path: file, language: language }),
                CoralEngine.base + "/coral/listen"];
        }
        if (cloudListen && !model)
            return Coral.curl(true, options.cloud.endpoint, "audio/transcriptions",
                ["-m", "60", "-F", "file=@" + file, "-F", "model=" + options.cloud.listenModel,
                    "-F", "response_format=verbose_json"].concat(language !== "auto" ? ["-F", "language=" + language] : []));
        // whisper encodes a 30 s window by default; a window as long as the clip (50 frames
        // a second, with a margin) is much faster on a CPU. No temperature fallback either.
        const ctx = Math.max(128, Math.min(1500, Math.ceil(seconds * 50) + 64));
        return ["sh", "-c", "\"$1\" -m \"$2\" -f \"$4\" -l \"$5\" -t $(nproc) -ac " + ctx
            + " -nf -oj -of \"$3/$6\" >/dev/null 2>&1 && cat \"$3/$6.json\"", "sh", sttBin, model || sttModel, runDir, file, language || "auto", name];
    }
    // { text, language, error } from what sttCommand printed: whisper-cli's JSON, the cloud's
    // verbose_json or the daemon's answer. Noise tags ([BLANK_AUDIO], (music)) are dropped.
    function parseStt(out, remote) {
        let text = "", lang = "", error = "";
        try {
            const r = JSON.parse(out);
            lang = _code(r.result?.language ?? r.language ?? "");
            text = r.transcription ? r.transcription.map(t => t.text).join(" ") : (r.text ?? "");
            error = r.error?.message ?? "";
        } catch (e) {
            error = remote ? (out.trim().split("\n")[0] || "no answer") : "";
        }
        text = text.replace(/\[[^\]]*\]|\([^)]*\)/g, " ").replace(/\s+/g, " ").trim();
        return { text: text, language: lang, error: error };
    }

    Process {
        id: stt
        property string _out: ""
        stdout: SplitParser {
            splitMarker: ""
            onRead: data => stt._out += data
        }
        onExited: {
            if (root.phase !== "transcribing")
                return;
            const r = root.parseStt(_out, root.cloudListen || root.coralListen);
            let text = r.text;
            const lang = r.language;
            if (r.error !== "") {
                root.cancel();
                Toasts.show({ text: I18n.tr("Couldn't write it down: %1", r.error), icon: "error" });
                return;
            }
            if (root._fromWake) {
                root._fromWake = false;
                text = CoralWake.strip(text);
                if (!/[0-9A-Za-z\u00C0-\u024F]/.test(text)) {
                    root.phase = "idle";
                    root.start();
                    return;
                }
            }
            // Punctuation alone ("." from a cough) isn't something said.
            if (!/[0-9A-Za-z\u00C0-\u024F]/.test(text)) {
                root.cancel();
                Toasts.show({ text: I18n.tr("I didn't catch that"), icon: "hearing" });
                return;
            }
            root.transcript = text;
            root.language = lang;
            root.phase = "thinking";
            Coral.ask(text);
        }
    }

    // The reply is in: say it, or hand over to the chat.
    Connections {
        target: Coral
        function onStatusChanged() {
            if (Coral.status !== "idle" || root.phase !== "thinking")
                return;
            const last = Coral.messages[Coral.messages.length - 1];
            if (!last || last.role !== "assistant" || last.error || !root.options.speak || !root.canSpeak) {
                root._finish();
                return;
            }
            root._speak(last.text);
        }
    }

    // Markdown and code don't read aloud well: keep the words.
    function _spoken(text) {
        return text.replace(/```[\s\S]*?```/g, " ")
            .replace(/`([^`]*)`/g, "$1")
            .replace(/!?\[([^\]]*)\]\([^)]*\)/g, "$1")
            .replace(/[*_#>~|]/g, "")
            .replace(/\s+/g, " ").trim();
    }

    // The cloud voice when chosen and it speaks the language, else piper; a cloud error
    // falls back to piper.
    function _speak(text) {
        const words = _spoken(text);
        if (words === "") {
            _finish();
            return;
        }
        const cloudOk = cloudSpeech && Coral.hasKey && (language === "" || options.cloud.speechLanguages.includes(language));
        phase = "speaking";
        if (coralSpeech)
            _synthCoral(words);
        else if (cloudOk)
            _synthCloud(words);
        else
            _synthLocal(words);
    }

    function _synthLocal(words) {
        const voice = voices[language] ?? voices[options.voiceLanguage] ?? voices[Object.keys(voices)[0]];
        if (!localSpeak || !voice) {
            _finish();
            return;
        }
        synth.cloud = false;
        synth.coral = false;
        synth.words = words;
        synth.input = words + "\n";
        synth.command = ["sh", "-c", "\"$1\" -m \"$2\" -f \"$3/coral-out.wav\" >/dev/null 2>&1 && echo 200", "sh", ttsBin, voice, runDir];
        synth.running = true;
    }

    // Coral's daemon writes the WAV where piper would; an error falls back to piper.
    function _synthCoral(words) {
        synth.cloud = false;
        synth.coral = true;
        synth.words = words;
        synth.input = JSON.stringify({ text: words, language: language, out: runDir + "/coral-out.wav" });
        Quickshell.execDetached(["systemctl", "--user", "start", "--no-block", "coral.service"]);
        synth.command = ["curl", "-sS", "-m", "120", "--retry-connrefused", "--retry", "5", "--retry-delay", "1",
            "-H", "Content-Type: application/json", "--data-binary", "@-", "-o", runDir + "/coral-err.json",
            "-w", "%{http_code}\n", CoralEngine.base + "/coral/speak"];
        synth.running = true;
    }

    function _synthCloud(words) {
        synth.cloud = true;
        synth.coral = false;
        synth.words = words;
        synth.input = JSON.stringify({ model: options.cloud.speechModel, voice: options.cloud.speechVoice, input: words, response_format: "wav" });
        synth.command = Coral.curl(true, options.cloud.endpoint, "audio/speech",
            ["-m", "60", "-X", "POST", "-H", "Content-Type: application/json", "--data-binary", "@-",
                "-o", runDir + "/coral-out.wav", "-w", "%{http_code}\n"]);
        synth.running = true;
    }

    // Renders coral-out.wav (prints 200 when it did), then `play` says it.
    Process {
        id: synth
        property bool cloud: false
        property bool coral: false
        property string words: ""
        property string input: ""
        property string _code: ""
        stdinEnabled: true
        onStarted: {
            _code = "";
            write(input);
            stdinEnabled = false;
        }
        stdout: SplitParser {
            onRead: line => synth._code = line.trim()
        }
        onExited: {
            stdinEnabled = true;
            if (root.phase !== "speaking")
                return;
            if (_code === "200") {
                // ffmpeg's pulse output drops what's still buffered when the file ends (up
                // to ~2 s by default: the last words). Keep its buffer small and end on half a
                // second of silence, so what gets dropped is the silence.
                play.command = ["sh", "-c", "exec setpriv --pdeathsig TERM ffmpeg -nostdin -hide_banner -loglevel error -nostats -re -i \"$1/coral-out.wav\" "
                    + "-filter_complex '[0:a]apad=pad_dur=0.5,asplit[o][m];[m]astats=metadata=1:reset=1,ametadata=mode=print:key=lavfi.astats.Overall.RMS_level:file=-:direct=1,anullsink' "
                    + "-map '[o]' -buffer_duration 150 -f pulse Coral", "sh", root.runDir];
                play.running = true;
                return;
            }
            if (cloud || coral) {
                // The error body landed in the file: show it, then try piper.
                cloudError.command = ["cat", root.runDir + (coral ? "/coral-err.json" : "/coral-out.wav")];
                cloudError.running = true;
                return;
            }
            root._finish();
        }
    }
    Process {
        id: cloudError
        property string _out: ""
        stdout: SplitParser {
            splitMarker: ""
            onRead: data => cloudError._out += data
        }
        onExited: {
            let msg = "";
            try {
                msg = JSON.parse(_out).error?.message ?? "";
            } catch (e) {}
            _out = "";
            Toasts.show({ text: (synth.coral ? I18n.tr("Coral's voice: %1", msg || I18n.tr("no answer")) : I18n.tr("Cloud voice: %1", msg || I18n.tr("no answer"))) + (root.localSpeak ? " " + I18n.tr("Using the local voice.") : ""), icon: "error" });
            if (root.phase === "speaking")
                root._synthLocal(synth.words);
        }
    }
    Process {
        id: play
        stdout: SplitParser {
            onRead: line => root._onLevel(line)
        }
        onExited: {
            if (root.phase === "speaking")
                root._finish();
        }
    }

    // Voice is over: the Pearl folds back and the Island opens on the conversation.
    // A reply was spoken: listen a little longer for a follow-up (coral.followUp), then
    // fold away. The chat opens only when something went wrong; otherwise the reply waits
    // on the Island as Coral's "Replied" activity, and the keyboard is never taken.
    function _finish() {
        const spoke = phase === "speaking";
        const last = Coral.messages[Coral.messages.length - 1];
        if (spoke && (options?.followUp ?? true)) {
            followingUp = true;
            _listen(options?.followUpMs ?? 5000);
            return;
        }
        phase = "idle";
        level = 0;
        followingUp = false;
        if (last?.error)
            Actions.islandRequested("coral");
    }
}
