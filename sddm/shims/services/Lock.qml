pragma Singleton
import QtQuick
import Quickshell

// The lock screen's Lock, on the login screen (sddm/): the same face, but the password logs
// someone in through SDDM. Who (userModel, the last one first) and which session
// (sessionModel, the last one, else Reef) can be changed from the pills; a wrong password
// fails as it does on the lock screen, and a right one plays the unlock before SDDM starts
// the session. Names and pictures Reef exported (Settings → You) win over the system's.
Singleton {
    id: root

    readonly property bool greeter: true
    readonly property bool locked: true
    readonly property bool preview: false
    readonly property string previewScreen: ""
    readonly property bool blurBackground: false
    readonly property var snapshots: ({})
    readonly property var barFrom: ({})
    readonly property var handoff: null
    property bool secure: true
    property bool unlocking: false
    property bool busy: false
    property string message: ""

    signal failed

    function showPreview(on) {}

    // ── who ─────────────────────────────────────────────────────
    readonly property var users: _users
    readonly property int userCount: users.length
    property int userIndex: 0
    readonly property var current: users[userIndex] ?? null
    readonly property string userName: current?.name ?? ""
    readonly property var person: Config.exported.people?.[userName] ?? null
    readonly property string displayName: person?.name || current?.realName || userName
    readonly property string avatar: {
        const p = person?.avatar || current?.icon || "";
        // SDDM's stock face reads as no picture: the lock screen's glyph shows instead.
        if (p === "" || p.indexOf("/sddm/faces/") >= 0)
            return "";
        return p.startsWith("/") ? "file://" + p : p;
    }
    function nextUser() {
        if (busy || userCount < 2)
            return;
        userIndex = (userIndex + 1) % userCount;
    }

    // ── which session ───────────────────────────────────────────
    property int sessionIndex: 0
    readonly property var sessions: _sessions
    readonly property int sessionCount: sessions.length
    readonly property string session: sessions[sessionIndex]?.name ?? ""
    function nextSession() {
        if (busy || sessionCount < 2)
            return;
        sessionIndex = (sessionIndex + 1) % sessionCount;
    }

    // ── logging in ──────────────────────────────────────────────
    function submit(password) {
        if (busy || unlocking || !current)
            return;
        busy = true;
        message = "";
        sddm.login(userName, password, sessions[sessionIndex]?.index ?? sessionIndex);
    }

    property var _users: []
    property var _sessions: []
    property bool _picked: false

    function _collect() {
        const u = [];
        for (let i = 0; i < users_.count; i++) {
            const o = users_.objectAt(i);
            if (o)
                u.push({ name: o.name, realName: o.realName, icon: String(o.icon ?? "") });
        }
        _users = u;
        const s = [];
        for (let i = 0; i < sessions_.count; i++) {
            const o = sessions_.objectAt(i);
            if (o)
                s.push({ index: i, name: o.name, file: String(o.file ?? "") });
        }
        _sessions = s;
        if (!_picked && u.length > 0) {
            _picked = true;
            const last = typeof userModel !== "undefined" ? userModel.lastUser : "";
            userIndex = Math.max(0, u.findIndex(x => x.name === last));
            const lastSession = typeof sessionModel !== "undefined" ? sessionModel.lastIndex : -1;
            const reef = s.findIndex(x => /(^|\/)reef\.desktop$/.test(x.file));
            sessionIndex = lastSession >= 0 && lastSession < s.length ? lastSession : Math.max(0, reef);
        }
    }

    property Instantiator users_: Instantiator {
        model: typeof userModel === "undefined" ? null : userModel
        delegate: QtObject {
            required property string name
            required property string realName
            required property var icon
        }
        onObjectAdded: Qt.callLater(root._collect)
        onObjectRemoved: Qt.callLater(root._collect)
    }
    property Instantiator sessions_: Instantiator {
        model: typeof sessionModel === "undefined" ? null : sessionModel
        delegate: QtObject {
            required property string name
            required property var file
        }
        onObjectAdded: Qt.callLater(root._collect)
        onObjectRemoved: Qt.callLater(root._collect)
    }

    property Connections _sddm: Connections {
        target: typeof sddm === "undefined" ? null : sddm
        function onLoginFailed() {
            root.busy = false;
            root.failed();
        }
        function onLoginSucceeded() {
            root.busy = false;
            root.unlocking = true;
        }
        function onInformationMessage(text) {
            root.message = text;
        }
    }
}
