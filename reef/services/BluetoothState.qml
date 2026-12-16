pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Bluetooth
import Quickshell.Io
import Quickshell.Services.Pipewire

// The Bluetooth adapter and devices, for the quick toggle, the Bluetooth menu (paired
// devices) and Settings → Bluetooth (paired devices, and pairing new ones).
//
// Pairing: scanning makes the adapter pairable first, and while it scans (or a device is
// pairing) a pairing agent runs: `bluetoothctl --agent KeyboardDisplay` as BlueZ's default
// agent (Quickshell's Bluetooth module has none). Its prompts become `request`
// ({ kind: "confirm" | "accept" | "pin" | "passkey" | "display", code, device }), which
// Settings → Bluetooth shows and answers with `answer()`; service authorizations during a
// pairing the user started are accepted. A device is trusted once paired, so it reconnects
// by itself.
Singleton {
    id: root

    readonly property var adapter: Bluetooth.defaultAdapter
    readonly property bool available: !!adapter
    readonly property bool enabled: adapter?.enabled ?? false
    readonly property var devices: (adapter?.devices.values ?? []).filter(d => d.paired || d.connected || d.name)
        .sort((a, b) => (b.connected - a.connected) || (b.paired - a.paired) || String(a.name).localeCompare(String(b.name)))
    readonly property var connected: devices.filter(d => d.connected)
    // Yours (connected first), and the ones nearby that could be paired.
    readonly property var paired: devices.filter(d => d.paired || d.connected)
    readonly property var nearby: devices.filter(d => !d.paired && !d.connected && d.name)

    readonly property string label: !available ? I18n.tr("Unavailable")
        : !enabled ? I18n.tr("Off")
        : connected.length === 1 ? connected[0].name
        : connected.length > 1 ? I18n.tr("%1 devices", connected.length) : I18n.tr("On")

    function setEnabled(on) {
        if (adapter)
            adapter.enabled = on;
    }

    function toggle() {
        setEnabled(!enabled);
    }

    // Look for new devices while the menu or the pairing view is open.
    property bool scanning: false
    function scan(on) {
        scanning = on;
        if (!adapter || !enabled)
            return;
        if (on)
            adapter.pairable = true;
        adapter.discovering = on;
    }

    // ── the pairing agent ───────────────────────────────────────
    readonly property var pairingDevice: devices.find(d => d.pairing) ?? null
    readonly property bool agentWanted: enabled && (scanning || pairingDevice !== null || request !== null)
    property var request: null
    property string _buffer: ""

    Process {
        id: agent
        running: root.agentWanted
        command: ["bluetoothctl", "--agent", "KeyboardDisplay"]
        stdinEnabled: true
        stdout: SplitParser {
            splitMarker: ""
            onRead: data => root._read(data)
        }
        onStarted: agent.write("default-agent\n")
        onRunningChanged: if (!running) {
            root.request = null;
            root._buffer = "";
        }
    }

    function _read(data) {
        // Drop colors and the prompt's redraws.
        _buffer = (_buffer + data.replace(/\x1b\[[0-9;]*m/g, "").replace(/[\r\b]/g, "\n")).slice(-2000);
        const b = _buffer;
        const ask = (kind, code) => {
            request = { kind: kind, code: code ?? "", device: pairingDevice };
            _buffer = "";
            // The question shows in Settings → Bluetooth (a pairing started from the menu too).
            Actions.openSettings("bluetooth");
        };
        let m;
        if ((m = b.match(/Confirm passkey (\d+)/)))
            ask("confirm", m[1]);
        else if (/Accept pairing \(yes\/no\)/.test(b))
            ask("accept");
        else if (/Enter PIN code/.test(b))
            ask("pin");
        else if (/Enter passkey/.test(b))
            ask("passkey");
        else if ((m = b.match(/\[agent\] (?:Passkey|PIN code): (\w+)/)))
            ask("display", m[1]);
        else if (/Authorize service/.test(b)) {
            _buffer = "";
            agent.write("yes\n");
        } else if (/Request canceled|Pairing successful|Failed to pair|AuthenticationCanceled|AuthenticationFailed/.test(b)) {
            _buffer = "";
            request = null;
        }
    }
    // Answers the agent's question: true / false for a yes-or-no, or the PIN or passkey.
    function answer(value) {
        if (!request)
            return;
        if (agent.running && request.kind !== "display")
            agent.write((value === true ? "yes" : value === false ? "no" : String(value)) + "\n");
        if (value === false)
            request.device?.cancelPair();
        request = null;
    }

    readonly property string a2dpSink: "0000110b-0000-1000-8000-00805f9b34fb"

    // Paired devices are trusted, so they connect again by themselves.
    // Headphones sometimes refuse their audio link as they connect (AirPods do: BlueZ asks for
    // hands-free first, they refuse it, and the music link then collides with the attempt
    // still in progress), so the device shows as connected but never becomes a sound output.
    // Six seconds after an audio device connects (BlueZ's own tries are over by then) with no
    // PipeWire node of its own, only its music profile (A2DP sink) is connected, through
    // bluetoothctl; again every five seconds, three times at most.
    Instantiator {
        model: root.devices
        delegate: QtObject {
            id: watch
            required property var modelData
            property int retries: 0
            readonly property bool audio: /audio|headset|headphone|speaker/.test(modelData.icon ?? "")
            readonly property string nodeKey: (modelData.address ?? "").replace(/:/g, "_")
            function hasNode() {
                return Pipewire.nodes.values.some(n => (n.name ?? "").includes(nodeKey));
            }
            property Connections _c: Connections {
                target: watch.modelData
                function onPairedChanged() {
                    if (watch.modelData.paired && !watch.modelData.trusted)
                        watch.modelData.trusted = true;
                }
                function onConnectedChanged() {
                    watch.retries = 0;
                    if (watch.modelData.connected && watch.audio)
                        check.restart();
                }
            }
            property Timer check: Timer {
                id: check
                interval: watch.retries === 0 ? 6000 : 5000
                onTriggered: {
                    const d = watch.modelData;
                    if (!d.connected || watch.hasNode() || watch.retries >= 3)
                        return;
                    watch.retries++;
                    Quickshell.execDetached(["bluetoothctl", "connect", d.address, root.a2dpSink]);
                    check.restart();
                }
            }
            Component.onCompleted: if (modelData.connected && audio) check.restart()
        }
    }

    function activate(device) {
        if (device.connected)
            device.disconnect();
        else if (device.paired)
            device.connect();
        else
            device.pair();
    }

    // Removes a paired device (it must be paired again to connect).
    function forget(device) {
        if (device)
            device.forget();
    }

    // "Connected · 80%", "Pairing…", "Not connected".
    function status(device) {
        if (device.connected) {
            if (!device.batteryAvailable)
                return I18n.tr("Connected");
            const b = device.battery > 1 ? device.battery / 100 : device.battery;
            return I18n.tr("Connected · %1%", Math.round(b * 100));
        }
        if (device.pairing)
            return I18n.tr("Pairing…");
        return device.paired ? I18n.tr("Not connected") : I18n.tr("Available");
    }

    function icon(device) {
        const i = device?.icon ?? "";
        if (i.includes("headset"))
            return "headset_mic";
        if (i.includes("headphone") || i.includes("audio-card"))
            return "headphones";
        if (i.includes("speaker"))
            return "speaker";
        if (i.includes("gaming"))
            return "sports_esports";
        if (i.includes("mouse"))
            return "mouse";
        if (i.includes("keyboard"))
            return "keyboard";
        if (i.includes("phone"))
            return "smartphone";
        return "bluetooth";
    }
}
