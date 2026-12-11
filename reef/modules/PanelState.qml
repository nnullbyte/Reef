pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Hyprland
import qs.services
import qs.theme

// Which Tide panel and quick menu are open, and on which monitor.
//   panel: "" | "controlCenter" | "search" | "overview" | "editMode" | "power"
//   editSection (edit mode's island): "" | "home" | "controlCenter" | "bar" | "wallpaper"
//   menu:  "" | "calendar" | "wifi" | "bluetooth" | "audio" | "battery"
//   menuOwner: the cay a bar menu grows out of ("status", "clock", "wifi"…; "" inside the
//     control center), so two cays that offer the same menu don't both open it.
// A quick menu has two homes (SURFACES.md → Quick menus):
//   - with the control center open, it floats inside it. This is the default: opening
//     a menu from anywhere (a tile, the Island, a keybind, IPC) opens the control center.
//   - with no panel open, the Status cay grows into it (hovering a Status item).
Singleton {
    id: root

    property string panel: ""
    onPanelChanged: {
        if (panel === "power")
            Sounds.play("power");
        if (panel !== "editMode")
            editSection = "";
    }
    // Text search opens with (`reef search "…"`); the panel takes it once.
    property string searchText: ""
    function openSearch(text, screen) {
        searchText = text ?? "";
        open("search", screen);
    }

    // Edit mode's section (EditMode.qml): the edit island's open section, "" for its row of
    // sections. Opening one opens edit mode on that monitor.
    property string editSection: ""
    function edit(section, screen) {
        if (panel !== "editMode" || screenName !== _screen(screen))
            open("editMode", screen);
        editSection = section ?? "";
    }

    // Editing the bars or the wallpaper with a bar along the bottom (and none along the top
    // taking more): the edit islands go to the top of the screen (the bars stay in sight) and
    // the Island steps aside to the top-left corner to give them the room.
    function editAtTop(screen) {
        if (panel !== "editMode" || screenName !== screen || (editSection !== "bar" && editSection !== "wallpaper"))
            return false;
        const bottom = BarLayout.coverOn(screen, "bottom"), top = BarLayout.coverOn(screen, "top");
        return bottom > 0 && top <= bottom;
    }

    // The control center's edit state: its tiles to rearrange, resize, add and remove. It's
    // edit mode's Control center section: the panel opens beside the edit island.
    readonly property bool controlCenterEditing: panel === "editMode" && editSection === "controlCenter"
    function editControlCenter(screen) {
        edit("controlCenter", screen);
    }
    property string menu: ""
    property string menuOwner: ""
    property string screenName: ""

    // What the bar reserves along its edge: cay-height + space-2, or the unified bar's
    // backdrop (cay-height plus bar-unified-padding on both sides). Whole pixels: the
    // compositor's exclusive zone is, and with Scale's zoom the tokens aren't (at 1.1 the
    // backdrop was drawn 0.8px thinner than the cays it holds, which showed as a sliver).
    // (The main bar's: BarLayout has every component's.)
    readonly property real barZone: BarLayout.thickness(BarLayout.main)
    // The cays' distance from the screen edge: centered in the unified backdrop, else space-2
    // (whatever rounding up the zone added goes on the inner side).
    readonly property real barEdgeGap: BarLayout.edgeGap(BarLayout.main) * BarLayout.scaleOf(BarLayout.main)
    // The edge the bar is on, on a monitor: bottom | top | left | right.
    function barEdge(screen) {
        return BarLayout.firstEdge(screen) || "bottom";
    }
    // What the bar's components reserve on one side of a monitor (0 without a bar there).
    function barReserve(screen, side) {
        return BarLayout.reserve(screen, side);
    }

    // Edit mode takes the bar's place on its monitor (the bar slides off its edge), except
    // while the bar itself or the wallpaper is being edited.
    function barEditHidden(screen) {
        return panel === "editMode" && screenName === screen && editSection !== "bar" && editSection !== "wallpaper";
    }
    // What the bar covers on one side right now: its reserve, or 0 while it's slid away.
    function barCovers(screen, side) {
        return barEditHidden(screen) ? 0 : barReserve(screen, side);
    }

    // The workspace the overview has selected. The overview and the Navigator cay's
    // workspaces both show and move it, so they always agree.
    property int overviewWorkspace: 0
    // Go to a workspace through the open overview, as Enter on its card would (IPC).
    signal overviewGoRequested(int id)
    // The System menu shortcut: the bar holding the System Menu cay on `screen` toggles its list.
    signal systemMenuRequested(string screen)
    // A click on the Island while edit mode edits the bars: its card opens (or closes).
    signal islandCardRequested(string screen)

    // ── holding Super ──
    // Holding Super for super-hold-delay shows the workspaces in the Navigator cay
    // (only there, not the overview). Letting go hides them, and since that release
    // is also a "tap Super" for search, search is skipped right after a hold.
    property bool superHeld: false
    property string superScreen: ""
    property real _skipSearchUntil: 0

    function superDown() {
        superScreen = _screen("");
        superHold.restart();
    }
    function superUp() {
        superHold.stop();
        if (superHeld)
            _skipSearchUntil = Date.now() + Tokens.superHoldDelay;
        superHeld = false;
    }
    property Timer _superHold: Timer {
        id: superHold
        interval: Tokens.superHoldDelay
        onTriggered: root.superHeld = true
    }

    readonly property var menus: ["calendar", "wifi", "bluetooth", "audio", "battery"]

    // The menu grown out of a cay on `screen`, if any; with `owner`, only that cay's.
    function barMenu(screen, owner) {
        if (panel !== "" || screenName !== screen)
            return "";
        return owner === undefined || owner === menuOwner ? menu : "";
    }

    function _screen(screen) {
        return screen || Monitors.focused;
    }
    // Search and the power actions live in the bar: on a monitor without one they open on
    // the first monitor that has it.
    function _screenFor(name, screen) {
        const s = _screen(screen);
        return ["search", "power"].includes(name) ? (Monitors.showing("bar", s) || s) : s;
    }

    function toggle(name, screen) {
        // The Super release that ends a hold isn't a tap, and the lock has the keyboard.
        if (name === "search" && (superHeld || Date.now() < _skipSearchUntil || Lock.shown || Lock.capturing))
            return;
        const s = _screenFor(name, screen);
        // The System menu is a list on the bar's System Menu cay; without that cay, the power actions.
        if (name === "system") {
            if (BarLayout.hasOn(s, "menu"))
                systemMenuRequested(s);
            else
                toggle("power", screen);
            return;
        }
        if (menus.includes(name)) {
            if (panel === "controlCenter" && menu === name && screenName === s)
                closeAll();
            else
                open(name, s);
            return;
        }
        const wasOpen = panel === name && screenName === s;
        menu = "";
        panel = wasOpen ? "" : name;
        screenName = s;
    }

    function open(name, screen) {
        const s = _screenFor(name, screen);
        if (menus.includes(name)) {
            if (screenName !== s)
                panel = "";
            screenName = s;
            panel = "controlCenter";
            menu = name;
            menuOwner = "";
        } else {
            menu = "";
            screenName = s;
            panel = name;
        }
    }

    // A cay's own menu (no panel). `owner` is the cay it grows out of (default: Status).
    function openBarMenu(name, screen, owner) {
        panel = "";
        screenName = screen;
        menuOwner = owner ?? "status";
        menu = name;
    }

    function toggleBarMenu(name, screen, owner) {
        if (barMenu(screen, owner ?? "status") === name)
            closeAll();
        else
            openBarMenu(name, screen, owner);
    }

    function closeMenu() {
        menu = "";
    }

    function closeAll() {
        panel = "";
        menu = "";
    }

    Connections {
        target: Actions
        function onPanelRequested(name) { root.toggle(name); }
        function onControlCenterEditRequested() {
            if (root.controlCenterEditing)
                root.closeAll();
            else
                root.editControlCenter();
        }
    }
    // Locking takes a picture of the desktop first: an open panel closes before it (the
    // power actions stay; the bar hides them for the picture and closes them once locked).
    Connections {
        target: Lock
        function onCapturingChanged() {
            if (!Lock.capturing || root.panel === "" || root.panel === "power")
                return;
            root.closeAll();
            Lock.captureHold = Motion.duration(Motion.spatialDefault);
        }
        function onLockedChanged() {
            if (Lock.locked && root.panel === "power")
                root.closeAll();
        }
    }
    // A panel or menu on a monitor that was unplugged closes (it had no surface left to
    // close it), and a held Super there lets go.
    Connections {
        target: Monitors
        function onNamesChanged() {
            if (root.screenName !== "" && !Monitors.has(root.screenName))
                root.closeAll();
            if (root.superScreen !== "" && !Monitors.has(root.superScreen))
                root.superUp();
        }
    }
}
