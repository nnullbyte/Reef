import QtQuick
import QtQuick.Effects
import Quickshell
import Quickshell.Widgets
import qs.theme
import qs.services
import qs.components
import qs.modules

// The app menu (SURFACES.md → Bar → Dock; Search): right-click a Dock tile or an app in
// search, or press the Menu key (Shift+F10) on one. The same card also shows a plain list of
// actions with no header (showList), detached from a cay: the System Menu cay's menu. A surface-container-high radius-xl
// card with shadow-menu, drawn in the bar's surface: the app's icon and name, then Open /
// New window, the app's own actions, Pin to Dock / Unpin from Dock, Hide from search (from
// search) and Close window. It pops from its anchor (spatial-fast scale, effects-fast
// fade). Up/Down move, Enter picks, Escape or a click anywhere else closes it.
Item {
    id: root

    // The bar's edge: the menu opens on the bar's inner side of its anchor.
    property string edge: "bottom"
    readonly property bool _side: edge === "left" || edge === "right"
    readonly property bool open: _open
    // The app: { id, entry } (entry may be null for a window without a desktop entry).
    property var app: null
    property string source: "dock"          // dock | search | list
    // A plain list (showList): [{ icon, text, danger?, run } | { separator: true }], or null.
    property var list: null
    property string listName: ""
    // After the menu closes (the bar hands the keyboard back).
    signal dismissed

    property bool _open: false
    // The anchor in the parent's coordinates: a tile (rect) or the pointer (w = h = 0).
    property rect _anchor: Qt.rect(0, 0, 0, 0)

    readonly property string appId: app?.entry?.id ?? app?.id ?? ""
    readonly property var windows: _open || opacity > 0 ? Apps.windowsOf(appId) : []

    readonly property var actions: {
        if (list)
            return list;
        const out = [];
        const e = app?.entry;
        if (!app)
            return out;
        const leaving = () => { if (root.source === "search") PanelState.closeAll(); };
        if (e)
            out.push({ icon: windows.length > 0 ? "add" : "open_in_new", text: windows.length > 0 ? "New window" : "Open", run: () => { Apps.launch(e); leaving(); } });
        for (const a of Array.from(e?.actions ?? []))
            out.push({ icon: "arrow_forward", text: a.name, run: () => { a.execute(); leaving(); } });
        if (e) {
            const pinned = Apps.isPinned(e.id);
            out.push({ icon: pinned ? "keep_off" : "keep", text: pinned ? "Unpin from Dock" : "Pin to Dock", run: () => Apps.togglePin(e.id) });
        }
        if (e && root.source === "search")
            out.push({ icon: "visibility_off", text: "Hide from search", run: () => Apps.setHidden(e.id, true) });
        if (windows.length > 0)
            out.push({ icon: "close", text: windows.length > 1 ? `Close ${windows.length} windows` : "Close window", run: () => Apps.closeWindows(root.appId) });
        return out;
    }

    // Opens for `app` next to `item` (a Dock tile), or at `point` in `item` (the pointer).
    function show(app, source, item, point) {
        root.list = null;
        root.app = app;
        root.source = source;
        _place(item, point);
    }
    // Opens a plain list of `items` next to `item` (a cay), named `name` for screen readers.
    function showList(items, name, item) {
        root.app = null;
        root.list = items;
        root.listName = name;
        root.source = "list";
        _place(item, null);
    }
    function _place(item, point) {
        const p = point ? item.mapToItem(parent, point.x, point.y) : item.mapToItem(parent, 0, 0);
        // Its far corner mapped too: a tile on a Compact or Large bar is drawn scaled.
        const q = item.mapToItem(parent, item.width, item.height);
        _anchor = point ? Qt.rect(p.x, p.y, 0, 0) : Qt.rect(p.x, p.y, q.x - p.x, q.y - p.y);
        _open = true;
        pop.restartFrom(Motion.reduceMotion ? 1 : 0.85);
        focusFirst.restart();
    }

    function hide() {
        if (!_open)
            return;
        _open = false;
        dismissed();
    }

    Timer {
        id: focusFirst
        interval: 1
        onTriggered: root.focusRow(-1, 1)
    }

    // Focuses the next row after `from` going `step` (±1), skipping separators, wrapping.
    function focusRow(from, step) {
        const n = rows.count;
        for (let i = 1; i <= n; i++) {
            const r = rows.itemAt(((from + step * i) % n + n) % n);
            if (r && !r.separator) {
                r.forceActiveFocus();
                return;
            }
        }
    }

    // ── placement ───────────────────────────────────────────────
    readonly property bool _atPointer: _anchor.width === 0 && _anchor.height === 0
    readonly property real _maxX: parent ? parent.width - width - Tokens.space2 : 0
    readonly property real _maxY: parent ? parent.height - height - Tokens.space2 : 0
    function _clamp(v, lo, hi) { return Math.max(lo, Math.min(hi, v)); }

    width: Tokens.appMenuWidth
    height: column.implicitHeight + Tokens.space2 * 2
    x: _atPointer ? _clamp(edge === "right" ? _anchor.x - width : _anchor.x, Tokens.space2, _maxX)
        : edge === "left" ? _anchor.x + _anchor.width + Tokens.space2
        : edge === "right" ? _anchor.x - width - Tokens.space2
        : _clamp(_anchor.x + _anchor.width / 2 - width / 2, Tokens.space2, _maxX)
    y: _atPointer ? (edge !== "top" && _anchor.y - height >= Tokens.space2 ? _anchor.y - height : _clamp(_anchor.y, Tokens.space2, _maxY))
        : _side ? _clamp(_anchor.y + _anchor.height / 2 - height / 2, Tokens.space2, _maxY)
        : edge === "top" ? _anchor.y + _anchor.height + Tokens.space2
        : _anchor.y - height - Tokens.space2
    transformOrigin: _atPointer ? (edge === "top" ? Item.TopLeft : edge === "right" ? Item.BottomRight : Item.BottomLeft)
        : edge === "left" ? Item.Left : edge === "right" ? Item.Right : edge === "top" ? Item.Top : Item.Bottom

    opacity: fade.value
    scale: pop.value
    visible: opacity > 0.01
    enabled: _open

    Spring {
        id: fade
        spec: Motion.effectsFast
        target: root._open ? 1 : 0
    }
    Spring {
        id: pop
        spec: Motion.spatialFast
        target: root._open ? 1 : 0.92
    }

    Accessible.role: Accessible.PopupMenu
    Accessible.name: list ? listName : (app?.entry?.name ?? app?.id ?? "App") + " menu"

    RectangularShadow {
        anchors.fill: card
        radius: card.radius
        offset.x: Colors.shadowMenu.x
        offset.y: Colors.shadowMenu.y
        blur: Colors.shadowMenu.blur
        color: Colors.shadowMenu.color
        cached: true
        visible: !Colors.frosted
    }
    // Frosted: see-through over the bar's blur, edged with a hairline.
    Rectangle {
        id: card
        anchors.fill: parent
        radius: Tokens.radiusXl
        color: Colors.chrome(Colors.surfaceContainerHigh)
        border.width: Colors.frosted ? 1 : 0
        border.color: Colors.frostEdge
    }

    Column {
        id: column
        x: Tokens.space2
        y: Tokens.space2
        width: parent.width - Tokens.space2 * 2
        spacing: Tokens.spaceHalf

        // Header: the app's icon and name.
        Row {
            visible: root.app !== null
            x: Tokens.space2
            height: Tokens.appMenuRow + Tokens.space1
            spacing: Tokens.space3
            AppIcon {
                anchors.verticalCenter: parent.verticalCenter
                implicitSize: Tokens.appMenuIcon
                source: root.app ? Apps.iconFor(root.app) : ""
            }
            StyledText {
                anchors.verticalCenter: parent.verticalCenter
                width: column.width - Tokens.appMenuIcon - Tokens.space3 - Tokens.space4
                style: "tileLabel"
                elide: Text.ElideRight
                text: root.app ? Apps.nameFor(root.app) : ""
            }
        }

        Repeater {
            id: rows
            model: root.actions

            Item {
                id: row
                required property var modelData
                required property int index
                readonly property bool separator: modelData.separator ?? false
                readonly property bool danger: modelData.danger ?? false
                width: column.width
                height: separator ? Tokens.space2 : Tokens.appMenuRow

                activeFocusOnTab: root._open && !separator
                Accessible.ignored: separator
                Accessible.role: Accessible.MenuItem
                Accessible.name: modelData.text ?? ""
                function pick() {
                    const run = modelData.run;
                    root.hide();
                    run();
                }
                Keys.onReturnPressed: pick()
                Keys.onEnterPressed: pick()
                Keys.onSpacePressed: pick()
                Keys.onUpPressed: root.focusRow(index, -1)
                Keys.onDownPressed: root.focusRow(index, 1)
                Keys.onEscapePressed: root.hide()

                Rectangle {
                    visible: !row.separator
                    anchors.fill: parent
                    radius: Tokens.radiusLg
                    color: Qt.alpha(Colors.on.surface, rowMouse.pressed ? Tokens.statePressedOpacity : rowMouse.containsMouse ? Tokens.stateHoverOpacity : 0)
                    border.width: row.activeFocus ? 2 : 0
                    border.color: Colors.primary
                }
                Row {
                    visible: !row.separator
                    x: Tokens.space3
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: Tokens.space3
                    Icon {
                        anchors.verticalCenter: parent.verticalCenter
                        name: row.modelData.icon ?? ""
                        size: Tokens.iconSm
                        color: row.danger ? Colors.error : Colors.on.surfaceVariant
                    }
                    StyledText {
                        anchors.verticalCenter: parent.verticalCenter
                        width: row.width - Tokens.iconSm - Tokens.space3 * 3
                        style: "segmentLabel"
                        color: row.danger ? Colors.error : Colors.on.surface
                        elide: Text.ElideRight
                        text: row.modelData.text ?? ""
                    }
                }
                MouseArea {
                    id: rowMouse
                    visible: !row.separator
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: row.pick()
                }
            }
        }
    }
}
