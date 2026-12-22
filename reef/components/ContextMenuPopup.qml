import QtQuick
import qs.theme

// A context menu shown inside a window (ContextMenu, placed and animated): fill the window
// with it. Apps (Notes, Coral, Calendar, Dive) use it in their own windows; ContextMenuHost
// uses it for the desktop's menus (ContextMenus). It opens at a point (the pointer), flipping
// to stay inside, or beside a rect (a button, a cay) on `side`: below | above | left | right.
// A click anywhere else closes it (and goes no further).
//
//   ContextMenuPopup { id: menu; anchors.fill: parent }
//   menu.show(model, { at: Qt.point(x, y) })   menu.show(model, { beside: item, side: "below" })
Item {
    id: root

    property bool open: false
    property var model: []
    property var header: null
    // Where: a point (w = h = 0) or a rect to sit beside, in this item's coordinates.
    property rect anchorRect: Qt.rect(0, 0, 0, 0)
    property string side: "below"
    property string align: "center"       // above or below something: center | start | end (which edges meet)
    property bool dense: false            // smaller rows and text (ContextMenu.dense)
    signal dismissed

    function show(model, opts) {
        opts = opts ?? {};
        root.model = model;
        root.header = opts.header ?? null;
        root.side = opts.side ?? "below";
        root.align = opts.align ?? "center";
        if (opts.beside) {
            const p = opts.beside.mapToItem(root, 0, 0), q = opts.beside.mapToItem(root, opts.beside.width, opts.beside.height);
            anchorRect = Qt.rect(p.x, p.y, q.x - p.x, q.y - p.y);
        } else {
            const at = opts.at ?? Qt.point(width / 2, height / 2);
            anchorRect = Qt.rect(at.x, at.y, 0, 0);
        }
        open = true;
    }
    function hide() {
        if (!open)
            return;
        open = false;
        dismissed();
    }
    onOpenChanged: {
        if (open) {
            menu.reset();
            pop.restartFrom(Motion.reduceMotion ? 1 : 0.9);
            focusMenu.restart();
        }
    }
    Timer {
        id: focusMenu
        interval: 1
        onTriggered: menu.forceActiveFocus()
    }

    MouseArea {
        id: catcher
        anchors.fill: parent
        enabled: root.open
        visible: root.open
        acceptedButtons: Qt.AllButtons
        onPressed: root.hide()
    }

    // ── placement ───────────────────────────────────────────────
    readonly property bool atPoint: anchorRect.width === 0 && anchorRect.height === 0
    readonly property real gap: Tokens.space1
    function clamp(v, lo, hi) { return Math.max(lo, Math.min(hi, v)); }
    readonly property bool flipX: atPoint ? anchorRect.x + menu.width > width - Tokens.space2
        : side === "right" ? anchorRect.x + anchorRect.width + gap + menu.width > width - Tokens.space2
        : side === "left" ? anchorRect.x - gap - menu.width < Tokens.space2
        : false
    readonly property bool flipY: atPoint ? anchorRect.y + menu.height > height - Tokens.space2
        : side === "below" ? anchorRect.y + anchorRect.height + gap + menu.height > height - Tokens.space2
        : side === "above" ? anchorRect.y - gap - menu.height < Tokens.space2
        : false
    readonly property real menuX: atPoint ? (flipX ? anchorRect.x - menu.width : anchorRect.x)
        : side === "right" ? (flipX ? anchorRect.x - gap - menu.width : anchorRect.x + anchorRect.width + gap)
        : side === "left" ? (flipX ? anchorRect.x + anchorRect.width + gap : anchorRect.x - gap - menu.width)
        : align === "start" ? anchorRect.x
        : align === "end" ? anchorRect.x + anchorRect.width - menu.width
        : anchorRect.x + anchorRect.width / 2 - menu.width / 2
    readonly property real menuY: atPoint ? (flipY ? anchorRect.y - menu.height : anchorRect.y)
        : side === "below" ? (flipY ? anchorRect.y - gap - menu.height : anchorRect.y + anchorRect.height + gap)
        : side === "above" ? (flipY ? anchorRect.y + anchorRect.height + gap : anchorRect.y - gap - menu.height)
        : anchorRect.y + anchorRect.height / 2 - menu.height / 2

    Spring {
        id: fade
        spec: Motion.effectsFast
        target: root.open ? 1 : 0
    }
    Spring {
        id: pop
        spec: Motion.spatialFast
        target: root.open ? 1 : 0.95
    }

    ContextMenu {
        id: menu
        model: root.model
        dense: root.dense
        header: root.header
        maxHeight: root.height - Tokens.space2 * 2
        x: root.clamp(root.menuX, Tokens.space2, root.width - width - Tokens.space2)
        y: root.clamp(root.menuY, Tokens.space2, root.height - height - Tokens.space2)
        transformOrigin: root.atPoint ? (root.flipY ? (root.flipX ? Item.BottomRight : Item.BottomLeft) : (root.flipX ? Item.TopRight : Item.TopLeft))
            : root.side === "below" ? (root.flipY ? Item.Bottom : Item.Top)
            : root.side === "above" ? (root.flipY ? Item.Top : Item.Bottom)
            : root.side === "right" ? (root.flipX ? Item.Right : Item.Left)
            : (root.flipX ? Item.Left : Item.Right)
        opacity: fade.value
        scale: pop.value
        visible: opacity > 0.01
        enabled: root.open
        onCloseRequested: root.hide()
    }
    // The card on screen, for a window's input mask and blur.
    readonly property ContextMenu card: menu
}
