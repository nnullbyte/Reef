import QtQuick
import Quickshell
import Quickshell.Wayland
import qs.theme
import qs.services
import qs.components
import qs.modules

// The desktop layer (screens/Home, screens/EditMode): home widgets on a bottom-layer
// surface over the wallpaper, inside the free desktop (it keeps clear of the bar's
// exclusive zone). In edit mode the widgets shrink toward the right to make room for the
// edit panel, so the whole desktop stays in reach (right edge included), an
// edit-scrim of black dims the wallpaper, every widget gets its dashed outline and
// remove badge and wiggles, and a widget thumbnail dropped here adds that widget.
// Edit mode shows the home screen: if the monitor's workspace has windows, it goes to an
// empty one (Workspaces.goHome) and comes back when edit mode ends. While a widget is
// dragged, dots show the home-grid it snaps to.
PanelWindow {
    id: root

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
    // A note on the desktop takes typing when clicked.
    WlrLayershell.keyboardFocus: layout.some(w => w.kind === "notes") && !editing ? WlrKeyboardFocus.OnDemand : WlrKeyboardFocus.None

    onEditingChanged: {
        editing ? Workspaces.goHome(screenName) : Workspaces.leaveHome(screenName);
        if (!editing && Home.selectedScreen === screenName)
            Home.select("", "");
    }

    property int _dragging: 0
    readonly property bool anyDragging: _dragging > 0

    // The whole desktop takes input: the widgets, drops while editing, and a right-click
    // anywhere for the home menu (windows sit above this layer, so only bare desktop gets it).
    mask: Region {
        item: everything
    }
    Item {
        id: everything
        anchors.fill: parent
    }

    // ── the right-click menu ────────────────────────────────────
    HomeMenu {
        id: menu
        modelData: root.modelData
    }
    Connections {
        target: Home
        function onMenuRequested(screen, id) {
            if (screen !== root.screenName || root.editing)
                return;
            const entry = id !== "" ? root.layout.find(w => w.id === id) : null;
            entry ? menu.showWidget(entry, root.width / 2, root.height / 2) : menu.showDesktop(root.width / 2, root.height / 2);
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
                menu.showDesktop(mouse.x, mouse.y);
        }
    }

    // ── edit mode ───────────────────────────────────────────────
    Spring {
        id: push
        spec: Motion.spatialDefault
        target: root.editing && Config.options.bar.panelsPushBar ? Tokens.editPanelWidth : 0
    }
    Spring {
        id: scrim
        spec: Motion.effectsSlow
        target: root.editing ? 1 : 0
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

    // The whole desktop, scaled into the space right of the edit panel while it's open.
    Item {
        id: widgets
        width: root.width
        height: root.height
        transformOrigin: Item.Right
        scale: root.width > 0 ? (root.width - push.value) / root.width : 1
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
                    values: root.layout.map(w => w.id)
                }
                HomeWidget {
                    required property string modelData
                    widgetId: modelData
                    entry: root.layout.find(w => w.id === modelData) ?? null
                    screenName: root.screenName
                    editing: root.editing
                    wigglePhase: root.phase
                    wiggleAmount: wiggle.value
                    boundsWidth: root.width
                    boundsHeight: root.height
                    onDraggingChanged: root._dragging += dragging ? 1 : -1
                    onMenuRequested: at => menu.showWidget(entry, at.x, at.y)
                }
            }
        }
    }
}
