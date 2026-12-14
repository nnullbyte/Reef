pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Wayland

// The desktop's context menus (SURFACES.md → Context menus): one at a time on the whole
// desktop, drawn by that monitor's ContextMenuHost on the Overlay layer so nothing covers it.
// Owners pass their own items and points; they're turned into screen coordinates here.
//
//   ContextMenus.showAt(item, x, y, model, { header })          at a point in `item` (the pointer)
//   ContextMenus.showBeside(item, model, { side, header })      beside `item` (the Menu key, a button)
//   ContextMenus.hide()
// opts.onClosed runs once it closes (however it closes); opts.name names it for screen readers.
// See components/ContextMenu.qml for the model.
Singleton {
    id: root

    property bool open: false
    property string screen: ""
    property var model: []
    property var header: null
    property string name: ""
    // In the screen's coordinates: a point (w = h = 0) or a rect to sit beside.
    property rect anchorRect: Qt.rect(0, 0, 0, 0)
    property string side: "below"
    // Bumped on every show, so the host restarts its pop even when one was open.
    property int serial: 0
    property var _onClosed: null
    // Each monitor's host window ({ screen: window }), for focus grabs that must count a click
    // in the menu as inside (ContextMenuHost registers itself).
    property var hosts: ({})
    function registerHost(screen, w) {
        const h = Object.assign({}, hosts);
        if (w)
            h[screen] = w;
        else
            delete h[screen];
        hosts = h;
    }

    function showAt(item, x, y, model, opts) {
        const p = toScreen(item, x, y);
        _show(screenOf(item), Qt.rect(p.x, p.y, 0, 0), model, opts);
    }
    function showBeside(item, model, opts) {
        const p = toScreen(item, 0, 0), q = toScreen(item, item.width, item.height);
        _show(screenOf(item), Qt.rect(Math.min(p.x, q.x), Math.min(p.y, q.y), Math.abs(q.x - p.x), Math.abs(q.y - p.y)), model, opts);
    }
    // A new model for the open menu, in place (a live menu: the Tray's, as entries load).
    // `owner` must be what opened it (opts.owner), so a stale owner can't replace another's.
    property var owner: null
    function update(owner, model) {
        if (open && owner === root.owner)
            root.model = model;
    }
    // At a point on a screen (its own coordinates): for menus with no item to come from.
    function showOn(screen, x, y, model, opts) {
        _show(screen, Qt.rect(x, y, 0, 0), model, opts);
    }
    function hide() {
        if (!open)
            return;
        open = false;
        const f = _onClosed;
        _onClosed = null;
        if (f)
            f();
    }
    function _show(screen, rect, model, opts) {
        opts = opts ?? {};
        if (open)
            hide();
        root.screen = screen;
        root.model = model;
        root.header = opts.header ?? null;
        root.name = opts.name ?? opts.header?.title ?? I18n.tr("Menu");
        root.side = opts.side ?? "below";
        root.anchorRect = rect;
        root._onClosed = opts.onClosed ?? null;
        root.owner = opts.owner ?? null;
        serial++;
        open = true;
    }

    // ── screen coordinates ──────────────────────────────────────
    function screenOf(item) {
        return item?.QsWindow?.window?.screen?.name ?? "";
    }
    // Where a layer surface sits on its screen, from its anchors and margins; a surface that
    // keeps out of other surfaces' exclusive zones (ExclusionMode.Normal) sits in what they
    // leave (BarLayout's reserved strips).
    function windowOrigin(w) {
        const s = w?.screen;
        if (!s || w.anchors === undefined)
            return Qt.point(0, 0);
        const name = s.name;
        const usable = w.exclusionMode !== ExclusionMode.Ignore;
        const l = usable ? BarLayout.reserve(name, "left") : 0, r = usable ? BarLayout.reserve(name, "right") : 0;
        const t = usable ? BarLayout.reserve(name, "top") : 0, b = usable ? BarLayout.reserve(name, "bottom") : 0;
        const m = w.margins ?? {};
        const a = w.anchors;
        const x = a.left ? l + (m.left ?? 0) : a.right ? s.width - r - (m.right ?? 0) - w.width : l + (s.width - l - r - w.width) / 2;
        const y = a.top ? t + (m.top ?? 0) : a.bottom ? s.height - b - (m.bottom ?? 0) - w.height : t + (s.height - t - b - w.height) / 2;
        return Qt.point(x, y);
    }
    function toScreen(item, x, y) {
        const w = item?.QsWindow?.window;
        const p = item.mapToItem(null, x, y);
        const o = windowOrigin(w);
        return Qt.point(o.x + p.x, o.y + p.y);
    }
}
