pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io

// Reef's UI sounds (DESIGN.md § 8): very subtle, short and soft, with a master toggle,
// a volume and one toggle per category (Settings → Sound). Never on hover.
// The files are assets/sounds/<name>.wav, synthesized from tokens.json by
// scripts/gen-sounds.py, and played with pw-play (or paplay) in the background.
//
// Clicks and keystrokes are mechanical (a switch's click, clack and thock): the shared
// controls call them, so nearly everything in the shell clicks (Settings → Sound → Clicks).
//
//   Sounds.play("shelf")
//   Sounds.click()               a press (four switches in turn, so quick presses vary)
//   Sounds.toggle(on)            a switch latching on or off
//   Sounds.tick()                a light detent: a slider step, a segment, the selection moving
//   Sounds.keystroke(erased)     a key typed into a text field (three in turn, or the erase)
Singleton {
    id: root

    readonly property var options: Config.options.sounds
    // Sound name → its Config toggle (sounds.<category>).
    readonly property var categories: ({
        lock: "lock", unlock: "lock", power: "power", island: "island", shelf: "shelf",
        listen: "coralListen", reply: "coralReply", notification: "notification",
        "keystroke-1": "typing", "keystroke-2": "typing", "keystroke-3": "typing", "keystroke-erase": "typing",
        "click-1": "clicks", "click-2": "clicks", "click-3": "clicks", "click-4": "clicks",
        "toggle-on": "clicks", "toggle-off": "clicks", tick: "clicks"
    })
    property int _click: 0
    function click() {
        _click = (_click + 1) % 4;
        play(`click-${_click + 1}`);
    }
    function toggle(on) {
        play(on ? "toggle-on" : "toggle-off");
    }
    function tick() {
        play("tick");
    }
    property int _key: 0
    function keystroke(erased) {
        if (erased) {
            play("keystroke-erase");
        } else {
            _key = (_key + 1) % 3;
            play(`keystroke-${_key + 1}`);
        }
    }
    // "pw-play", "paplay", or "" (none found: sounds stay quiet).
    property string player: ""
    property bool _checked: false
    // Asked for before the player check finished (the service starts on first use).
    property string _pending: ""
    property var _last: ({})
    property real _lastClick: 0

    function play(name) {
        const category = categories[name];
        if (!category || !options.enabled || !options[category])
            return;
        if (!_checked) {
            _pending = name;
            return;
        }
        if (player === "")
            return;
        // The same sound twice within a moment (two monitors reacting) plays once; typing
        // and clicks only drop true doubles (one press reaching two handlers).
        const now = Date.now();
        if (now - (_last[name] ?? 0) < (category === "typing" ? 15 : category === "clicks" ? 30 : 80))
            return;
        // A press heard twice through two controls (a button inside a row) plays once.
        if (category === "clicks" && now - _lastClick < 30)
            return;
        if (category === "clicks")
            _lastClick = now;
        _last[name] = now;
        const file = Quickshell.shellPath(`assets/sounds/${name}.wav`);
        const v = Math.max(0, Math.min(1, options.volume));
        if (player === "pw-play")
            Quickshell.execDetached(["pw-play", "--media-role", "Notification", "--volume", v.toFixed(2), file]);
        else
            Quickshell.execDetached(["paplay", `--volume=${Math.round(v * 65536)}`, file]);
    }

    // Clock's alarm sounds (tide, chime, ripple, or a file's path) at Clock's own volume,
    // not the UI sounds' toggles: an alarm always rings.
    readonly property var alarmSounds: [{ value: "tide", label: I18n.tr("Tide") }, { value: "chime", label: I18n.tr("Chime") }, { value: "ripple", label: I18n.tr("Ripple") }]
    function playAlarm(sound, volume) {
        if (player === "")
            return;
        const file = String(sound).startsWith("/") ? sound : Quickshell.shellPath(`assets/sounds/alarm-${sound || "tide"}.wav`);
        const v = Math.max(0, Math.min(1, volume));
        if (player === "pw-play")
            Quickshell.execDetached(["pw-play", "--media-role", "Notification", "--volume", v.toFixed(2), file]);
        else
            Quickshell.execDetached(["paplay", `--volume=${Math.round(v * 65536)}`, file]);
    }

    Process {
        running: true
        command: ["sh", "-c", "command -v pw-play >/dev/null && echo pw-play || { command -v paplay >/dev/null && echo paplay; }"]
        stdout: StdioCollector {
            onStreamFinished: {
                root.player = text.trim();
                root._checked = true;
                if (root._pending !== "")
                    root.play(root._pending);
                root._pending = "";
            }
        }
    }
}
