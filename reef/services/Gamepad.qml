pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io

// Dive's controller (SURFACES.md → Dive → Controller): scripts/gamepad.py reads the
// connected gamepads (the ones udev marks as joysticks, which the logged-in user can read)
// and prints a button per line; each goes to Dive.pad. It waits on the devices rather than
// polling, and runs while dive.controller is on.
//
// While Dive is open and dive.padGrab is on, the helper grabs the pads so the game doesn't
// also see the presses. It exits when the shell does (its stdin closes), which lets go too.
Singleton {
    id: root

    readonly property var options: Config.options.dive
    readonly property bool enabled: options.controller
    // How many pads the helper has open.
    property int pads: 0

    readonly property bool grab: enabled && options.padGrab && Dive.open
    onGrabChanged: _send()
    function _send() {
        if (helper.running)
            helper.write(grab ? "grab\n" : "release\n");
    }

    // Off between a crash and its restart (or while the open button changes).
    property bool _up: true
    property int _failures: 0
    property bool _reopen: false
    property real _startedAt: 0
    Process {
        id: helper
        running: root.enabled && root._up
        command: ["python3", Quickshell.shellPath("scripts/gamepad.py"), "--open", root.options.padOpen || "select+start"]
        stdinEnabled: true
        onStarted: {
            root._startedAt = Date.now();
            root._send();
        }
        onExited: code => {
            root.pads = 0;
            root._up = false;
            if (root._reopen) {
                root._reopen = false;
                root._up = true;
            } else if (root.enabled) {
                // Ran a good while: a fresh start; crashing again and again: waits longer.
                root._failures = Date.now() - root._startedAt > 30000 ? 1 : root._failures + 1;
                restart.restart();
            } else {
                root._up = true;
            }
        }
        stdout: SplitParser {
            onRead: line => {
                if (line.startsWith("#pads "))
                    root.pads = parseInt(line.slice(6)) || 0;
                else if (line && !line.startsWith("#"))
                    Dive.pad(line);
            }
        }
        stderr: StdioCollector {
            onStreamFinished: if (text.trim()) console.warn("Gamepad:", text.trim())
        }
    }
    // A crashed helper starts again, waiting longer each time (up to a minute).
    Timer {
        id: restart
        interval: Math.min(60000, 1000 * Math.pow(2, root._failures - 1))
        onTriggered: root._up = true
    }
    // A different open button: the helper starts again with it.
    Connections {
        target: root.options
        function onPadOpenChanged() {
            if (helper.running) {
                root._reopen = true;
                root._up = false;
            }
        }
    }
}
