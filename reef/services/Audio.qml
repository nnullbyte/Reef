pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Services.Pipewire

// Default output device (Pipewire).
Singleton {
    id: root

    readonly property PwNode sink: Pipewire.defaultAudioSink
    readonly property bool ready: !!sink && sink.ready
    readonly property real volume: sink?.audio?.volume ?? 0
    readonly property bool muted: sink?.audio?.muted ?? false

    readonly property string icon: !ready ? "volume_off"
        : muted ? "volume_off"
        : volume <= 0.001 ? "volume_mute"
        : volume < 0.5 ? "volume_down" : "volume_up"

    readonly property string label: !ready ? I18n.tr("No audio output")
        : muted ? I18n.tr("Muted") : I18n.tr("Volume %1%", Math.round(volume * 100))

    // Outputs (sinks) and the microphone: the default source, or, when the session has
    // none set (WirePlumber leaves it empty until one is chosen), the first input device.
    readonly property var outputs: Pipewire.nodes.values.filter(n => n.isSink && !n.isStream && n.audio)
    // (A headset's own capture node in headset mode is "Internal": WirePlumber puts a stable
    // source in front of it, which is the one listed.)
    readonly property var inputs: Pipewire.nodes.values.filter(n => !n.isSink && !n.isStream && n.audio && !String(n.properties?.["media.class"] ?? "").includes("Internal"))
    readonly property PwNode source: Pipewire.defaultAudioSource ?? inputs[0] ?? null
    readonly property bool micMuted: source?.audio?.muted ?? false

    function outputName(node) {
        return node?.description || node?.nickname || node?.name || I18n.tr("Output");
    }

    function setOutput(node) {
        Pipewire.preferredDefaultAudioSink = node;
    }
    function setInput(node) {
        const dev = deviceOf(node);
        if (isBluetooth(node) && dev !== "" && Config.options.audio.headsetSwitch)
            setHeadsetMode(dev, true);
        else
            restoreHeadsets();
        Pipewire.preferredDefaultAudioSource = node;
    }

    // ── Bluetooth headsets ──────────────────────────────────────
    // A Bluetooth headset plays in music mode (A2DP: good sound, no microphone) or headset
    // mode (HFP: microphone on, call-quality sound). Choosing its microphone switches it to
    // headset mode (audio.headsetSwitch); choosing another microphone switches the ones Reef
    // switched back. scripts/bt-profile.py picks the device's best profile of that kind.
    function isBluetooth(node) {
        return node?.properties?.["device.api"] === "bluez5" || (node?.name ?? "").startsWith("bluez_");
    }
    function deviceOf(node) {
        return String(node?.properties?.["device.id"] ?? "");
    }
    // Headsets connected now: one Bluetooth output per device ({ device, node, headset }).
    readonly property var headsets: {
        const seen = {}, out = [];
        for (const n of outputs) {
            const dev = deviceOf(n);
            if (!isBluetooth(n) || dev === "" || seen[dev])
                continue;
            seen[dev] = true;
            out.push({ device: dev, node: n, headset: String(n.properties?.["api.bluez5.profile"] ?? "").startsWith("headset") });
        }
        return out;
    }
    function inHeadsetMode(dev) {
        return headsets.some(h => h.device === dev && h.headset);
    }
    // Headsets with no microphone listed (in music mode, with WirePlumber's stand-in source
    // turned off): offered as inputs anyway; choosing one switches it and picks its mic.
    readonly property var silentHeadsets: headsets.filter(h => !inputs.some(n => deviceOf(n) === h.device))

    property var _switched: ({})
    property string _pendingSource: ""
    function setHeadsetMode(dev, on) {
        const o = Object.assign({}, _switched);
        if (on)
            o[dev] = true;
        else
            delete o[dev];
        _switched = o;
        Quickshell.execDetached(["python3", Quickshell.shellPath("scripts/bt-profile.py"), dev, on ? "headset" : "music"]);
    }
    function useHeadsetMic(dev) {
        _pendingSource = dev;
        setHeadsetMode(dev, true);
    }
    // Back to music mode, whoever switched it.
    function restoreHeadset(dev) {
        if (_pendingSource === dev)
            _pendingSource = "";
        setHeadsetMode(dev, false);
    }
    function restoreHeadsets() {
        _pendingSource = "";
        for (const dev in _switched)
            if (inHeadsetMode(dev))
                setHeadsetMode(dev, false);
    }
    // A headset switched for its mic: make its microphone the default once it shows up.
    onInputsChanged: {
        if (_pendingSource === "")
            return;
        const n = inputs.find(n => deviceOf(n) === _pendingSource);
        if (n) {
            _pendingSource = "";
            Pipewire.preferredDefaultAudioSource = n;
        }
    }

    // Apps playing sound (Dive's Audio card). Their volumes are only live while something
    // tracks them (a PwObjectTracker where they're shown).
    readonly property var streams: Pipewire.nodes.values.filter(n => n.type === PwNodeType.AudioOutStream && n.audio)
    function streamName(node) {
        const p = node?.properties ?? {};
        return p["application.name"] || node?.description || node?.nickname || node?.name || "App";
    }
    function streamIcon(node) {
        const p = node?.properties ?? {};
        const names = [p["application.icon-name"], (p["application.process.binary"] ?? "").toLowerCase(), (p["application.name"] ?? "").toLowerCase()];
        for (const n of names)
            if (n && Quickshell.iconPath(n, true) !== "")
                return Quickshell.iconPath(n, true);
        return Quickshell.iconPath("audio-x-generic", true);
    }

    function toggleMicMute() {
        if (source?.ready)
            source.audio.muted = !source.audio.muted;
    }

    function setVolume(v) {
        if (ready)
            sink.audio.volume = Math.max(0, Math.min(1, v));
    }

    function toggleMute() {
        if (ready)
            sink.audio.muted = !sink.audio.muted;
    }

    PwObjectTracker {
        objects: [root.sink, root.source].filter(n => !!n)
    }
}
