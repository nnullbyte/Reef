import QtQuick
import Quickshell
import Quickshell.Wayland
import Quickshell.Hyprland
import qs.theme
import qs.services
import qs.components
import qs.modules

// The desktop layer (screens/Home, screens/EditMode): home widgets on a bottom-layer
// surface over the wallpaper, inside the free desktop (it keeps clear of the bar's
// exclusive zone). In edit mode an edit-scrim of black dims the wallpaper, every widget gets
// its dashed outline and remove badge and wiggles, and a widget added from the edit island
// follows the pointer until a click puts it down (right-click or Escape takes it back).
// Edit mode shows the home screen: if the monitor's workspace has windows, it goes to an
// empty one (Workspaces.goHome) and comes back when edit mode ends. While a widget is
// dragged, dots show the home-grid it snaps to.
PanelWindow {
    id: root

    // Widgets are drawn at their Medium size and scaled (Small, Large, the hover lift, edit
    // mode's smaller desktop): text and icon glyphs render as distance fields and app icons
    // are asked for at the largest size, so every size is sharp (StyledText, Icon, AppIcon).
    readonly property bool scaledContent: true
    readonly property real contentScale: Tokens.widgetScaleLarge

    required property ShellScreen modelData
    screen: modelData

    anchors {
        top: true
        bottom: true
        left: true
        right: true
    }
    exclusionMode: ExclusionMode.Normal
    exclusiveZone: 0
    color: "transparent"
    WlrLayershell.layer: WlrLayer.Bottom
    WlrLayershell.namespace: "reef-home"

    readonly property string screenName: (modelData?.name ?? "")
    readonly property bool editing: PanelState.panel === "editMode" && PanelState.screenName === screenName
    readonly property var layout: Home.layout(screenName)
    // Where this window sits on its screen (it keeps clear of the bars' reserved edges), for
    // drawing the wallpaper's subject in line with the wallpaper (a clock behind the subject).
    readonly property var hyprMonitor: Hyprland.monitors.values.find(m => m.name === screenName) ?? null
    readonly property var reserved: hyprMonitor?.lastIpcObject?.reserved ?? [0, 0, 0, 0]
    // Hyprland's numbers can lag the window's size (asked as it changes, before the bars'
    // reserved edges are in): asked again until they add up to the window's size.
    readonly property bool reservedSettled: Math.abs((modelData?.height ?? height) - (reserved[1] ?? 0) - (reserved[3] ?? 0) - height) < 1
        && Math.abs((modelData?.width ?? width) - (reserved[0] ?? 0) - (reserved[2] ?? 0) - width) < 1
    Timer {
        id: reservedCheck
        property int tries: 0
        interval: 250
        repeat: true
        running: !root.reservedSettled && tries < 40
        onTriggered: {
            tries++;
            Hyprland.refreshMonitors();
        }
    }
    onReservedSettledChanged: if (!reservedSettled) reservedCheck.tries = 0
    // A note on the desktop takes typing when clicked. The desktop is the whole screen, so a
    // click anywhere on it gets the keyboard too, and Hyprland leaves it there even after a
    // window is focused from the keyboard (typing goes nowhere until another surface takes
    // and drops it). So it holds the keyboard only while a note is being typed in: holding
    // it otherwise, or when a window is focused or the workspace changes, it lets go for a
    // moment (None), which hands the keyboard back to the focused window.
    readonly property bool hasNote: layout.some(w => w.kind === "notes")
    property bool _lettingGo: false
    WlrLayershell.keyboardFocus: hasNote && !editing && !_lettingGo ? WlrKeyboardFocus.OnDemand : WlrKeyboardFocus.None
    function letGo() {
        if (!hasNote || editing)
            return;
        _lettingGo = true;
        letGoTimer.restart();
    }
    Timer {
        id: letGoTimer
        interval: 100
        onTriggered: root._lettingGo = false
    }
    // Got the keyboard: kept only if a note takes it (a click on a note focuses its text
    // just after the surface gets the keyboard).
    Item {
        id: keyboardWatch
        readonly property bool active: Window.active
        onActiveChanged: if (active) keepCheck.restart()
    }
    Timer {
        id: keepCheck
        interval: 250
        onTriggered: if (keyboardWatch.active && !Home.typingNote) root.letGo()
    }
    Connections {
        target: Home
        function onTypingNoteChanged() {
            if (!Home.typingNote)
                keepCheck.restart();
        }
    }
    Connections {
        target: ActiveWindow
        function onToplevelChanged() {
            if (ActiveWindow.toplevel)
                root.letGo();
        }
    }
    Connections {
        target: Hyprland
        function onFocusedWorkspaceChanged() {
            if (keyboardWatch.active)
                root.letGo();
        }
    }

    onEditingChanged: {
        editing ? Workspaces.goHome(screenName) : Workspaces.leaveHome(screenName);
        if (!editing && Home.selectedScreen === screenName)
            Home.select("", "");
        if (!editing && Home.carryScreen === screenName)
            Home.endCarry();
    }

    property int _dragging: 0

    // Move out of the way: where the widgets rest, in screen coordinates, so the Island keeps
    // clear of them (ScreenOccupancy). Measured once they've settled, never mid-drag.
    function reportWidgets() {
        if (anyDragging)
            return;
        const ox = PanelState.barReserve(screenName, "left"), oy = PanelState.barReserve(screenName, "top");
        const out = [];
        for (const w of placed.children) {
            if (w.widgetId === undefined || !w.visible)
                continue;
            const p = w.mapToItem(null, 0, 0), q = w.mapToItem(null, w.width, w.height);
            out.push({ x: ox + Math.min(p.x, q.x), y: oy + Math.min(p.y, q.y), w: Math.abs(q.x - p.x), h: Math.abs(q.y - p.y) });
        }
        ScreenOccupancy.set(screenName, "widgets", out);
    }
    Timer {
        id: widgetsReport
        interval: Tokens.islandPlaceDelay * 2
        onTriggered: root.reportWidgets()
    }
    onLayoutChanged: widgetsReport.restart()
    onWidthChanged: {
        widgetsReport.restart();
        Hyprland.refreshMonitors();
    }
    onHeightChanged: {
        widgetsReport.restart();
        Hyprland.refreshMonitors();
    }
    onAnyDraggingChanged: widgetsReport.restart()
    Component.onCompleted: widgetsReport.restart()
    Component.onDestruction: ScreenOccupancy.clear(screenName, "widgets")
    // A widget just added from the edit island rides on the pointer (Home.addCarried).
    readonly property bool carrying: editing && Home.carryScreen === screenName && Home.carryId !== ""
    property point carryAt: Qt.point(0, 0)
    readonly property bool anyDragging: _dragging > 0 || carrying
    onCarryingChanged: if (carrying) carryAt = Home.carryStart

    // The whole desktop takes input: the widgets, drops while editing, and a right-click
    // anywhere for the home menu (windows sit above this layer, so only bare desktop gets it).
    mask: Region {
        item: everything
    }
    Item {
        id: everything
        anchors.fill: parent
    }

    // ── the right-click menu (ContextMenus) ─────────────────────
    // On the desktop: Edit home, Change wallpaper, Wallpaper & style · Widget settings, Display
    // settings · Open terminal. On a widget: its icon and name, then Size ▸, (Open Clock),
    // Customize · Remove.
    function desktopMenu() {
        const s = root.screenName;
        return [
            [
                { icon: "widgets", text: I18n.tr("Edit home"), run: () => PanelState.open("editMode", s) },
                { icon: "wallpaper", text: I18n.tr("Change wallpaper"), run: () => PanelState.edit("wallpaper", s) },
                { icon: "palette", text: I18n.tr("Wallpaper & style"), run: () => Actions.openSettings("look") }
            ],
            [
                { icon: "dashboard_customize", text: I18n.tr("Widget settings"), run: () => Actions.openSettings("widgets") },
                { icon: "desktop_windows", text: I18n.tr("Display settings"), run: () => Actions.openSettings("displays") }
            ],
            [
                { icon: "terminal", text: I18n.tr("Open terminal"), run: () => Quickshell.execDetached(["sh", "-c",
                        'cd "$HOME"; command -v xdg-terminal-exec >/dev/null && exec xdg-terminal-exec; exec "${TERMINAL:-kitty}"']) }
            ]
        ];
    }
    function widgetMenu(entry) {
        const s = root.screenName, id = entry.id;
        return [
            [
                { icon: "aspect_ratio", text: I18n.tr("Size"), submenu: () => [Home.sizesOf(entry.kind).map(z => ({
                            text: Home.sizeLabels[z], checked: (root.layout.find(w => w.id === id)?.size ?? "medium") === z,
                            run: () => Home.setSize(s, id, z) }))] }
            ].concat(entry.kind === "clock" ? [{ icon: "alarm", text: I18n.tr("Open Clock"), run: () => Clock.open("") }] : []).concat([
                { icon: "tune", text: I18n.tr("Customize"), run: () => {
                        Home.select(s, id);
                        PanelState.open("editMode", s);
                    } }
            ]),
            [
                { icon: "delete", text: I18n.tr("Remove"), danger: true, run: () => Home.remove(s, id) }
            ]
        ];
    }
    function showMenu(entry, at) {
        if (entry)
            ContextMenus.showAt(root.contentItem, at.x, at.y, widgetMenu(entry), { header: { icon: Home.icons[entry.kind] ?? "widgets", title: Home.labels[entry.kind] ?? I18n.tr("Widget") } });
        else
            ContextMenus.showAt(root.contentItem, at.x, at.y, desktopMenu(), { name: I18n.tr("Home menu") });
    }
    Connections {
        target: Home
        function onMenuRequested(screen, id) {
            if (screen !== root.screenName || root.editing)
                return;
            const entry = id !== "" ? root.layout.find(w => w.id === id) : null;
            root.showMenu(entry, Qt.point(root.width / 2, root.height / 2));
        }
    }
    MouseArea {
        anchors.fill: parent
        enabled: !root.editing
        acceptedButtons: Qt.RightButton
        // On a widget its own menu opens instead (HomeWidget).
        onClicked: mouse => {
            const p = mapToItem(placed, mouse.x, mouse.y);
            if (!placed.childAt(p.x, p.y))
                root.showMenu(null, mapToItem(root.contentItem, mouse.x, mouse.y));
        }
    }

    // ── edit mode ───────────────────────────────────────────────
    Spring {
        id: scrim
        spec: Motion.effectsSlow
        // Not while the bar or the wallpaper is edited: those are seen as they are.
        target: root.editing && PanelState.editSection !== "bar" && PanelState.editSection !== "wallpaper" ? 1 : 0
    }
    Spring {
        id: wiggle
        spec: Motion.effectsDefault
        target: root.editing && Config.options.home.wiggle && Performance.idleMotion && !Motion.reduceMotion ? 1 : 0
    }
    property real phase: 0
    FrameAnimation {
        running: wiggle.value > 0.001
        onTriggered: root.phase = (root.phase + frameTime * Motion.speed / (Tokens.editWigglePeriod / 1000)) % 1
    }

    Rectangle {
        anchors.fill: parent
        color: Colors.scrim
        opacity: scrim.value * Tokens.editScrimOpacity
        visible: opacity > 0.001
    }

    // The snapping grid sits inside the widgets' layer, so it shrinks with them.
    Spring {
        id: gridFade
        spec: Motion.effectsDefault
        target: root.anyDragging ? 1 : 0
    }
    // A thumbnail dragged out of the edit panel adds its widget where it's dropped,
    // centered on the pointer.
    DropArea {
        anchors.fill: parent
        enabled: root.editing
        keys: ["application/x-reef-widget"]
        onDropped: drop => {
            const kind = drop.getDataAsString("application/x-reef-widget");
            if (!Home.kinds.includes(kind))
                return;
            const size = Home.sizeOf(kind);
            const at = mapToItem(widgets, drop.x, drop.y);
            Home.add(root.screenName, kind, at.x - size.width / 2, at.y - size.height / 2);
            drop.accept(Qt.CopyAction);
        }
    }

    Item {
        id: widgets
        width: root.width
        height: root.height
        visible: Config.monitor(root.screenName).showWidgets

        // A screen-sized canvas holds a screen-sized picture: it exists only while it shows
        // (a widget is being dragged).
        Loader {
            width: root.width
            height: root.height
            opacity: gridFade.value * Tokens.homeGridDotsOpacity
            visible: opacity > 0.001
            active: visible
            sourceComponent: Canvas {
                id: grid
                onWidthChanged: requestPaint()
                onHeightChanged: requestPaint()
                onPaint: {
                    const ctx = getContext("2d");
                    ctx.reset();
                    ctx.fillStyle = Colors.on.surface;
                    // Every home-grid point: the one grid every widget snaps to.
                    const g = Tokens.homeGrid, d = Tokens.homeGridDot;
                    for (let x = 0; x <= width; x += g)
                        for (let y = 0; y <= height; y += g)
                            ctx.fillRect(x - d / 2, y - d / 2, d, d);
                }
                Connections {
                    target: Colors
                    function onRolesChanged() { grid.requestPaint(); }
                }
            }
        }

        Item {
            id: placed
            anchors.fill: parent

            Repeater {
                model: ScriptModel {
                    // A mod's widget waits, kept in the layout, while its mod is off.
                    values: root.layout.filter(w => Home.kinds.includes(w.kind)).map(w => w.id)
                }
                HomeWidget {
                    id: placedWidget
                    required property string modelData
                    widgetId: modelData
                    entry: root.layout.find(w => w.id === modelData) ?? null
                    screenName: root.screenName
                    editing: root.editing
                    wigglePhase: root.phase
                    wiggleAmount: wiggle.value
                    boundsWidth: root.width
                    boundsHeight: root.height
                    screenOffset: Qt.point(root.reserved[0] ?? 0, root.reserved[1] ?? 0)
                    screenSize: Qt.size(root.modelData?.width ?? root.width, root.modelData?.height ?? root.height)
                    onDraggingChanged: root._dragging += dragging ? 1 : -1
                    onMenuRequested: at => root.showMenu(entry, at)
                    carried: root.carrying && Home.carryId === modelData
                    carryAt: root.carryAt
                    Connections {
                        target: carryInput
                        function onPutDown() {
                            if (placedWidget.carried)
                                placedWidget.putDown();
                        }
                    }
                }
            }
        }
    }

    // While a widget rides on the pointer: it follows every move, a click puts it down where
    // its outline shows (snapped to the grid) and selects it; a right-click takes it back out.
    MouseArea {
        id: carryInput
        signal putDown
        anchors.fill: parent
        z: 2
        enabled: root.carrying
        visible: enabled
        hoverEnabled: true
        acceptedButtons: Qt.LeftButton | Qt.RightButton
        cursorShape: Qt.ClosedHandCursor
        onPositionChanged: mouse => root.carryAt = Qt.point(mouse.x, mouse.y)
        onEntered: root.carryAt = Qt.point(mouseX, mouseY)
        onClicked: mouse => {
            if (mouse.button === Qt.RightButton) {
                Home.cancelCarry();
                return;
            }
            root.carryAt = Qt.point(mouse.x, mouse.y);
            putDown();
            Home.endCarry();
        }
    }
}
