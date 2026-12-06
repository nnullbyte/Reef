pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Hyprland

// Windows as the bar needs them (ARCHITECTURE.md → services):
//   Helm's focused window: Hyprland.activeToplevel (Quickshell.Hyprland, 0.3.2) for its
//   class and title, with Pin, Float, Fullscreen and Close through hyprctl dispatch.
//   Window rects, for Sandbar's beaching and Dodge: `hyprctl clients -j`, read again on
//   Hyprland's window events, and only while some bar wants them (want()).
Singleton {
    id: root

    // ── the focused window (Helm) ───────────────────────────────
    readonly property var toplevel: Hyprland.activeToplevel
    readonly property var info: toplevel?.lastIpcObject ?? ({})
    readonly property bool present: !!toplevel && (toplevel.title ?? "") !== "" && (info.workspace?.id ?? 1) > 0
    readonly property string title: toplevel?.title ?? ""
    readonly property string appClass: info.class ?? info.initialClass ?? ""
    readonly property bool floating: !!info.floating
    readonly property bool pinned: !!info.pinned
    readonly property bool fullscreen: (info.fullscreen ?? 0) > 0
    // The app's name, or the part of the title after its last separator ("Downloads — Files").
    readonly property string appName: {
        const e = DesktopEntries.heuristicLookup(appClass);
        return e?.name ?? appClass;
    }
    readonly property string secondary: {
        const parts = title.split(/\s[—–\-|·]\s/);
        return parts.length > 1 ? parts[0] : "";
    }
    readonly property string mainTitle: {
        const parts = title.split(/\s[—–\-|·]\s/);
        return parts.length > 1 ? parts[parts.length - 1] : title;
    }

    function dispatch(cmd) {
        Hyprland.dispatch(cmd);
        Hyprland.refreshToplevels();
    }
    function togglePin() { dispatch("pin active"); }
    function toggleFloat() { dispatch("togglefloating active"); }
    function toggleFullscreen() { dispatch("fullscreen 0"); }
    function close() { dispatch("killactive"); }

    // ── window rects (Sandbar, Dodge) ───────────────────────────
    // { "<bar id>": true } — refreshed only while any is on.
    property var wants: ({})
    readonly property bool wanted: Object.keys(wants).some(k => wants[k])
    function want(key, on) {
        if (!!wants[key] === on)
            return;
        const w = Object.assign({}, wants);
        w[key] = on;
        wants = w;
    }
    onWantedChanged: if (wanted) refresh.restart()

    // [{ ws, x, y, w, h, fullscreen }] in layout coordinates.
    property var clients: []

    // Does a window on this workspace overlap `r` (layout coordinates) grown by `margin`?
    function overlaps(ws, r, margin) {
        for (const c of clients) {
            if (c.ws !== ws)
                continue;
            if (c.x < r.x + r.width + margin && c.x + c.w > r.x - margin
                && c.y < r.y + r.height + margin && c.y + c.h > r.y - margin)
                return true;
        }
        return false;
    }
    function hasFullscreen(ws) {
        return clients.some(c => c.ws === ws && c.fullscreen);
    }

    Connections {
        target: Hyprland
        enabled: root.wanted
        function onRawEvent(event) {
            const n = event.name;
            if (n === "openwindow" || n === "closewindow" || n === "movewindow" || n === "movewindowv2"
                || n === "changefloatingmode" || n === "fullscreen" || n === "workspace" || n === "workspacev2"
                || n === "activewindow" || n === "activewindowv2" || n === "resizewindow" || n === "focusedmon")
                refresh.restart();
        }
    }
    // Moving and resizing a window by hand sends no event; check a little while wanted.
    Timer {
        running: root.wanted
        interval: 1000
        repeat: true
        onTriggered: refresh.restart()
    }
    Timer {
        id: refresh
        interval: 60
        onTriggered: if (!proc.running) proc.running = true
    }
    Process {
        id: proc
        command: ["hyprctl", "clients", "-j"]
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    const list = JSON.parse(text);
                    root.clients = list.filter(c => c.mapped && !c.hidden).map(c => ({
                                ws: c.workspace?.id ?? 0,
                                x: c.at[0],
                                y: c.at[1],
                                w: c.size[0],
                                h: c.size[1],
                                fullscreen: (c.fullscreen ?? 0) > 0
                            }));
                } catch (e) {
                    root.clients = [];
                }
            }
        }
    }
}
