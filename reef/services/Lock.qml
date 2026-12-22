pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Io
import Quickshell.Services.Pam
import qs.theme

// The session lock (SURFACES.md → Lock screen). modules/lock draws it; this holds the
// state and checks the password with PAM (assets/pam.d/reef: pam_unix, the user's own
// password). If that config can't start, it falls back to the system's "login" stack,
// so a broken setup can never leave you locked out.
//
//   Lock.lock()                  // Super+L, the power actions, `ipc call lock lock`
//   Lock.submit(password)        // the field; `failed` or the unlock follows
//
// `preview` shows the lock screen in an ordinary overlay without locking the session
// (`ipc call lock preview`), to check how it looks; Escape or a correct password closes it.
//
// Lid (lock.onLidClose): logind's LidClosed turning true locks. Closing the lid usually
// suspends too, so Reef holds a logind sleep "delay" inhibitor (systemd-inhibit) and lets
// it go only once the lock is secure (every monitor covered), so the screen never shows
// the desktop on wake; logind still decides whether the lid sleeps (HandleLidSwitch).
// logind is watched with `gdbus monitor` (glib, systemd). Both helpers end with the shell.
//
// Background (lock.background "blur"): just before locking, grim takes a picture of every
// monitor ($XDG_RUNTIME_DIR/reef/lock-<output>.ppm: in memory, never on disk, gone when the lock is; a PPM
// needs no compressing or inflating) and the lock screen shows it blurred, so the
// desktop seems to stay behind it. The lock waits for the pictures at most lock-capture-wait;
// a lock already waiting counts as locked for the sleep inhibitor.
Singleton {
    id: root

    property bool locked: false
    property bool preview: false
    // The monitor the preview opens on (the focused one when it was asked for).
    property string previewScreen: ""
    readonly property bool shown: locked || preview
    // A correct password: the Pearl folds back toward the Island, then the lock lifts.
    property bool unlocking: false
    readonly property bool busy: pam.active
    // PAM's own message when it isn't a password prompt (fingerprint, account locked).
    readonly property string message: pam.active && !pam.responseRequired ? pam.message : ""

    // Set by modules/lock: the compositor confirmed every monitor is covered.
    property bool secure: false
    property bool lidClosed: false

    // The Pearl the lock grows out of when one is already out (the power actions):
    // { screen, x, y, w, h } in screen coordinates. Set during aboutToLock.
    property var handoff: null

    signal failed
    // Just before locking, so a Pearl on screen can hand itself over.
    signal aboutToLock

    // The bar's cays the lock's islands grow out of, per monitor: { "<output>": { dock,
    // navigator, status: { x, y, w, h } } }. The bar fills it in on aboutToLock.
    property var barFrom: ({})
    // Pictures of the desktop, for the blurred background: { "<output>": "file:///…?n" }.
    property var snapshots: ({})
    readonly property bool blurBackground: Config.options.lock.background === "blur"
    // Taking the pictures; the lock follows.
    property bool capturing: false
    property bool _previewAfter: false

    function lock() {
        if (locked || capturing)
            return;
        _previewAfter = false;
        _capture();
    }

    // Lock, then run `fn` once every monitor is covered (or after lock-secure-wait).
    // Sleep uses it, so the screen never shows the desktop on wake.
    property var _then: null
    function lockThen(fn) {
        _then = fn;
        lock();
        if (secure)
            _runThen();
        else
            thenTimeout.restart();
    }
    function _runThen() {
        thenTimeout.stop();
        const fn = _then;
        _then = null;
        if (fn)
            fn();
    }
    Timer {
        id: thenTimeout
        interval: Tokens.lockSecureWait
        onTriggered: root._runThen()
    }

    // The pictures go with the lock (the background has loaded them by then).
    onShownChanged: if (!shown) Quickshell.execDetached(["sh", "-c", 'rm -f "$1"/lock-*.ppm', "sh", _shotDir])

    function showPreview(on) {
        if (locked)
            return;
        unlocking = false;
        previewScreen = Monitors.focused;
        if (on && !preview) {
            _previewAfter = true;
            _capture();
        } else {
            preview = on;
        }
    }

    function _capture() {
        if (!blurBackground) {
            _captured();
            return;
        }
        // Listeners hide what shouldn't be in the picture (the power actions) or close it,
        // raising captureHold for as long as that takes.
        captureHold = 0;
        capturing = true;
        settle.interval = Math.max(Tokens.lockCaptureSettle, captureHold);
        settle.restart();
    }
    readonly property string _shotDir: (Quickshell.env("XDG_RUNTIME_DIR") || Config.cacheDir) + "/reef"
    // How long the shell needs before the picture (set while `capturing` turns on).
    property real captureHold: 0
    Timer {
        id: settle
        onTriggered: {
            if (!root.capturing)
                return;
            const dir = root._shotDir;
            const names = Quickshell.screens.map(s => s.name);
            capture.names = names;
            // (Older Reefs kept these as PNGs in the cache folder: they're removed.)
            capture.command = ["sh", "-c", 'dir="$1"; old="$2"; shift 2; mkdir -p "$dir"; rm -f "$old"/lock-*.png; for o in "$@"; do grim -t ppm -o "$o" "$dir/lock-$o.ppm" & done; wait',
                "reef-lock", dir, Config.cacheDir].concat(names);
            capture.running = true;
            captureTimeout.restart();
        }
    }
    function _captured() {
        captureTimeout.stop();
        if (capturing) {
            const shots = {};
            const stamp = Date.now();
            for (const n of capture.names)
                shots[n] = "file://" + root._shotDir + "/lock-" + n + ".ppm?" + stamp;
            snapshots = shots;
        }
        capturing = false;
        if (_previewAfter) {
            _previewAfter = false;
            handoff = null;
            barFrom = {};
            aboutToLock();
            preview = true;
            return;
        }
        if (locked)
            return;
        preview = false;
        unlocking = false;
        handoff = null;
        barFrom = {};
        aboutToLock();
        locked = true;
        Sounds.play("lock");
    }
    Process {
        id: capture
        property var names: []
        onExited: if (root.capturing) root._captured()
    }
    Timer {
        id: captureTimeout
        interval: Tokens.lockCaptureWait
        onTriggered: {
            if (!root.capturing)
                return;
            capture.running = false;
            root.snapshots = {};
            root.capturing = false;
            root._captured();
        }
    }

    // The person at the keyboard, for the lock screen: Settings → You's name and picture,
    // else the account's full name (GECOS) and picture (AccountsService, ~/.face), else the login.
    readonly property string userName: Quickshell.env("USER") ?? ""
    property string realName: ""
    property string systemAvatar: ""
    readonly property string avatar: Config.options.user.picture !== "" ? "file://" + Config.options.user.picture : systemAvatar
    readonly property string displayName: Config.options.user.name !== "" ? Config.options.user.name : realName !== "" ? realName : userName

    // The login screen (sddm/) runs modules/lock with its own Lock, where these are live:
    // who logs in and which session starts. Locking, it's you, and no session to pick.
    readonly property bool greeter: false
    readonly property int userCount: 1
    readonly property string session: ""
    readonly property int sessionCount: 0
    function nextUser() {}
    function nextSession() {}

    Process {
        running: true
        command: ["sh", "-c", 'getent passwd "$USER" | cut -d: -f5 | cut -d, -f1; for f in "/var/lib/AccountsService/icons/$USER" "$HOME/.face" "$HOME/.face.icon"; do [ -s "$f" ] && { echo "$f"; break; }; done']
        stdout: StdioCollector {
            onStreamFinished: {
                const lines = text.split("\n");
                root.realName = (lines[0] ?? "").trim();
                const pic = (lines[1] ?? "").trim();
                root.systemAvatar = pic !== "" ? "file://" + pic : "";
            }
        }
    }

    function submit(password) {
        if (!shown || unlocking || pam.active || password === "")
            return;
        _password = password;
        if (!_start(true) && !_start(false)) {
            _password = "";
            console.warn("Lock: PAM could not start");
            failed();
        }
    }

    property string _password: ""
    property bool _system: false

    function _start(own) {
        _system = !own;
        pam.configDirectory = own ? Quickshell.shellPath("assets/pam.d") : "/etc/pam.d";
        pam.config = own ? "reef" : "login";
        return pam.start();
    }

    function _unlock() {
        unlocking = true;
        if (locked)
            Sounds.play("unlock");
        lift.restart();
    }

    Timer {
        id: lift
        interval: Tokens.unlockDelay / Math.max(0.1, Config.options.motion.speed)
        onTriggered: {
            root.locked = false;
            root.preview = false;
            root.unlocking = false;
            root.handoff = null;
        }
    }

    // ── lid and sleep (logind) ──────────────────────────────────
    readonly property bool watchLid: Config.options.lock.onLidClose
    // Holding the delay inhibitor; dropped while a sleep is waiting on the lock.
    property bool _inhibit: watchLid
    property bool _sleeping: false

    function _onSleep(start) {
        _sleeping = start;
        if (!start) {
            _inhibit = watchLid;
            return;
        }
        if (lidClosed && watchLid)
            lock();
        // Let the sleep go now, or once the lock is up (see onSecureChanged).
        if (!(locked || capturing) || secure)
            _inhibit = false;
    }
    onSecureChanged: {
        if (secure && _sleeping)
            _inhibit = false;
        if (secure && _then)
            _runThen();
    }
    onWatchLidChanged: _inhibit = watchLid && !_sleeping

    Process {
        id: logind
        running: root.watchLid
        // Ends with the shell: the kernel signals it when Quickshell goes (even a crash).
        command: ["setpriv", "--pdeathsig", "TERM", "gdbus", "monitor", "--system", "--dest", "org.freedesktop.login1", "--object-path", "/org/freedesktop/login1"]
        stdout: SplitParser {
            onRead: line => {
                const lid = line.match(/'LidClosed': <(true|false)>/);
                if (lid) {
                    root.lidClosed = lid[1] === "true";
                    if (root.lidClosed && root.watchLid)
                        root.lock();
                }
                const sleep = line.match(/PrepareForSleep \((true|false)/);
                if (sleep)
                    root._onSleep(sleep[1] === "true");
            }
        }
        onExited: code => {
            if (root.watchLid)
                console.warn("Lock: gdbus monitor exited (" + code + "); closing the lid won't lock");
        }
    }

    Process {
        running: root._inhibit
        // Held by `cat` on the stdin pipe Quickshell keeps open, so it's released the moment
        // the shell is gone (a crash must never leave sleep waiting on it).
        command: ["systemd-inhibit", "--what=sleep", "--mode=delay", "--who=Reef", "--why=Locking the screen first", "cat"]
    }

    PamContext {
        id: pam
        onResponseRequiredChanged: {
            if (!responseRequired)
                return;
            respond(root._password);
            root._password = "";
        }
        onCompleted: result => {
            root._password = "";
            if (result === PamResult.Success)
                root._unlock();
            else
                root.failed();
        }
        onError: error => {
            console.warn("Lock: PAM error", PamError.toString(error), root._system ? "(login)" : "(reef)");
            // Our own config failed to load: try the system's once, with the same password.
            if (!root._system && root._password !== "" && root._start(false))
                return;
            root._password = "";
            root.failed();
        }
    }
}
