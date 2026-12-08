pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Hyprland

// The focused window (Hyprland's active toplevel), for the Helm cay: its app, title and
// state, and the window actions. The state (floating, pinned, fullscreen) comes from
// Hyprland's IPC object, which only fills in after a refresh: it's refreshed when the focus
// moves and when Hyprland reports one of those changing.
// Actions dispatch on the active window, in the syntax of Hyprland's config (Lua or classic).
Singleton {
    id: root

    // activeToplevel only fills in on Hyprland's next focus event, so until then it's the
    // toplevel Hyprland marks activated, or the first in its focus history.
    readonly property var toplevel: Hyprland.activeToplevel ?? Hyprland.toplevels.values.find(t => t.activated || t.lastIpcObject?.focusHistoryID === 0) ?? null
    Component.onCompleted: Hyprland.refreshToplevels()
    readonly property var info: toplevel?.lastIpcObject ?? ({})
    readonly property bool present: !!toplevel && (toplevel.title ?? "") + (info.class ?? "") !== ""
    readonly property string appId: info.class ?? toplevel?.wayland?.appId ?? ""
    readonly property string title: toplevel?.title ?? info.title ?? ""
    readonly property bool floating: info.floating ?? false
    readonly property bool pinned: info.pinned ?? false
    readonly property bool fullscreen: (info.fullscreen ?? 0) > 0
    // The monitor its workspace is on ("" when not known yet).
    readonly property string monitor: toplevel?.workspace?.monitor?.name ?? ""
    readonly property var entry: appId !== "" ? DesktopEntries.heuristicLookup(appId) : null
    readonly property string appName: entry?.name ?? appId
    readonly property string icon: Quickshell.iconPath(entry?.icon ?? appId, "application-x-executable")

    onToplevelChanged: Hyprland.refreshToplevels()
    Connections {
        target: Hyprland
        function onRawEvent(event) {
            if (["changefloatingmode", "fullscreen", "pin", "windowtitlev2"].includes(event.name))
                refresh.restart();
        }
    }
    // A burst of events refreshes once.
    Timer {
        id: refresh
        interval: 50
        onTriggered: Hyprland.refreshToplevels()
    }

    function _dispatch(lua, classic) {
        Hyprland.dispatch(Hyprland.usingLua ? lua : classic);
        refresh.restart();
    }
    function togglePin() {
        _dispatch("hl.dsp.window.pin()", "pin active");
    }
    function toggleFloating() {
        _dispatch(`hl.dsp.window.float({ action = "toggle" })`, "togglefloating");
    }
    function toggleFullscreen() {
        _dispatch(`hl.dsp.window.fullscreen({ mode = "fullscreen" })`, "fullscreen 0");
    }
    function close() {
        _dispatch("hl.dsp.window.close()", "killactive");
    }
}
