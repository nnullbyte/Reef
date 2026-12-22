import QtQuick
import QtQuick.Effects
import Quickshell
import Quickshell.Widgets
import qs.theme
import qs.services

// A context menu (SURFACES.md → Context menus): Pixel / Material 3 Expressive. Related rows sit
// on one card and groups are separate cards space-1 apart (no dividers). A row is an outlined
// icon and its label; a check or a chevron at its end; `error` when it destroys something.
// It fits its longest row (context-menu-min-width … max-width). Drawn by ContextMenuPopup
// (in an app's window) or ContextMenuHost (on the desktop, through ContextMenus).
//
// The model is a list of groups, each a list of rows (or one flat list, split at
// { separator: true }). A row:
//   { icon, text, run, danger?, checked?, enabled?, submenu? }   submenu: a model, or a function
//   image: a picture in place of the icon (a tray app's); keepOpen: run without closing (the
//   owner changes the model, as the Tray menu does to go into its submenus); opens: a chevron
//   at its end (Right picks it too)
//   { segmented: { label, options: [{ value, label }], current, select: v => …, closes? } }
//   { buttons: [{ icon, label, selected?, run }], label }   a row of icon buttons (picking one closes)
// header: { icon | iconSource, title } shows first on the top level, not clickable.
//
// Keyboard: Up/Down (and Home/End) move, Enter/Space pick, Right/Left go into and out of a
// submenu (or step a segmented row), Escape goes back or closes, a letter jumps to a row.
Item {
    id: root

    property var model: []
    property var header: null
    property real maxHeight: Infinity
    // Icons in menus and Compact menus (Settings → Look → Menus).
    readonly property bool icons: Config.options.menus.icons
    // Dense: smaller still, in an app whose own controls are (the Coral app).
    property bool dense: false
    readonly property real iconSize: dense ? Tokens.iconXs : Tokens.contextMenuIcon
    readonly property string rowStyle: dense ? "rowLabel" : "bodyLg"
    readonly property real rowHeight: dense ? Tokens.coralSideRow : Config.options.menus.compact ? Tokens.contextMenuRowCompact : Tokens.contextMenuRow
    // Asked to close: a row was picked (its action runs right after), or Escape.
    signal closeRequested

    // ── the model ───────────────────────────────────────────────
    function groupsOf(m) {
        if (typeof m === "function")
            m = m();
        if (!m || m.length === 0)
            return [];
        const list = Array.from(m);
        if (Array.isArray(list[0]))
            return list.map(g => Array.from(g)).filter(g => g.length > 0);
        if (list[0].group)
            return list.map(g => Array.from(g.group)).filter(g => g.length > 0);
        const out = [[]];
        for (const r of list) {
            if (r.separator) {
                if (out[out.length - 1].length > 0)
                    out.push([]);
            } else {
                out[out.length - 1].push(r);
            }
        }
        return out.filter(g => g.length > 0);
    }
    // The levels opened so far: [{ groups, title }]; the last one is shown.
    property var stack: [{ groups: groupsOf(model), title: "" }]
    onModelChanged: reset()
    function reset() {
        stack = [{ groups: groupsOf(model), title: "" }];
        current = firstFocusable(1);
        _seg = ({});
        _btn = ({});
        keyboardUsed = false;
    }
    readonly property var level: stack[stack.length - 1]
    readonly property bool atTop: stack.length === 1
    // A submenu starts with a Back row named after it.
    readonly property var groups: atTop ? level.groups
        : [[{ icon: "arrow_back", text: level.title, back: true }].concat(level.groups[0] ?? [])].concat(level.groups.slice(1))
    // Every row of the shown level in order, and where each group starts in that order.
    readonly property var flat: groups.reduce((a, g) => a.concat(g), [])
    readonly property var starts: {
        const out = [];
        let n = 0;
        for (const g of groups) {
            out.push(n);
            n += g.length;
        }
        return out;
    }

    // ── state ───────────────────────────────────────────────────
    property int current: -1
    // The keyboard has moved through it: the current row shows its focus ring (a pointer
    // opening shows nothing until it points at a row).
    property bool keyboardUsed: false
    // Segmented rows chosen while open (the model doesn't rebind): { index: value }.
    property var _seg: ({})
    function focusable(i) {
        const r = flat[i];
        return !!r && (r.enabled ?? true);
    }
    function firstFocusable(step) {
        const n = flat.length;
        for (let k = 0; k < n; k++) {
            const i = step > 0 ? k : n - 1 - k;
            if (focusable(i))
                return i;
        }
        return -1;
    }
    function move(step) {
        const n = flat.length;
        for (let k = 1; k <= n; k++) {
            const i = ((current + step * k) % n + n) % n;
            if (focusable(i)) {
                current = i;
                return;
            }
        }
    }

    Spring {
        id: slide
        spec: Motion.spatialDefault
        target: 0
    }
    property int _dir: 1
    function enter(row) {
        const groups = groupsOf(row.submenu);
        if (groups.length === 0)
            return;
        _dir = 1;
        stack = stack.concat([{ groups: groups, title: row.text ?? "" }]);
        current = firstFocusable(1);
        slide.restartFrom(1);
    }
    function back() {
        if (atTop)
            return;
        _dir = -1;
        stack = stack.slice(0, -1);
        current = firstFocusable(1);
        slide.restartFrom(1);
    }
    function activate(i) {
        const r = flat[i];
        if (!r || !(r.enabled ?? true) || r.segmented)
            return;
        Sounds.click();
        if (r.buttons) {
            const b = r.buttons[_btn[i] ?? 0];
            closeRequested();
            b?.run?.();
            return;
        }
        if (r.back) {
            back();
            return;
        }
        if (r.submenu) {
            enter(r);
            return;
        }
        if (r.keepOpen) {
            r.run?.();
            return;
        }
        const run = r.run;
        closeRequested();
        if (run)
            run();
    }
    // A button row's focused button: { index: button }.
    property var _btn: ({})
    function stepSegment(i, step) {
        const bs = flat[i]?.buttons;
        if (bs) {
            _btn = Object.assign({}, _btn, { [i]: Math.max(0, Math.min(bs.length - 1, (_btn[i] ?? 0) + step)) });
            return true;
        }
        const s = flat[i]?.segmented;
        if (!s)
            return false;
        const opts = s.options;
        const cur = _seg[i] ?? s.current;
        const k = Math.max(0, Math.min(opts.length - 1, opts.findIndex(o => o.value === cur) + step));
        pickSegment(i, opts[k].value);
        return true;
    }
    function pickSegment(i, v) {
        Sounds.tick();
        const s = flat[i]?.segmented;
        if (!s)
            return;
        _seg = Object.assign({}, _seg, { [i]: v });
        if (s.closes)
            closeRequested();
        s.select(v);
    }

    // ── keyboard ────────────────────────────────────────────────
    focus: true
    Keys.onUpPressed: {
        keyboardUsed = true;
        move(-1);
    }
    Keys.onDownPressed: {
        keyboardUsed = true;
        move(1);
    }
    Keys.onPressed: event => {
        if (event.key === Qt.Key_Home) {
            current = firstFocusable(1);
        } else if (event.key === Qt.Key_End) {
            current = firstFocusable(-1);
        } else if (event.key === Qt.Key_Return || event.key === Qt.Key_Enter || event.key === Qt.Key_Space) {
            activate(current);
        } else if (event.key === Qt.Key_Right) {
            if (!stepSegment(current, 1) && flat[current]?.submenu)
                enter(flat[current]);
            else if (flat[current]?.opens)
                activate(current);
        } else if (event.key === Qt.Key_Left) {
            if (!stepSegment(current, -1))
                back();
        } else if (event.key === Qt.Key_Escape) {
            if (atTop)
                closeRequested();
            else
                back();
        } else if (event.text.length === 1 && event.text.trim() !== "") {
            // Type-ahead: the next row starting with that letter.
            const c = event.text.toLowerCase();
            const n = flat.length;
            for (let k = 1; k <= n; k++) {
                const i = (current + k) % n;
                if (focusable(i) && (flat[i].text ?? "").toLowerCase().startsWith(c)) {
                    current = i;
                    break;
                }
            }
        } else {
            return;
        }
        keyboardUsed = true;
        event.accepted = true;
    }

    // ── size ────────────────────────────────────────────────────
    FontMetrics {
        id: fm
        font: Type.font(root.rowStyle, undefined, QsWindow.window?.textScale ?? 1)
    }
    function rowWidth(r) {
        if (r.segmented)
            return Tokens.contextMenuMinWidth;
        if (r.buttons)
            return Tokens.space3 * 2 + r.buttons.length * (Tokens.appTool + Tokens.spaceHalf);
        return Tokens.space4 * 2 + (r.image || (icons && r.icon) ? iconSize + Tokens.space3 : 0) + fm.advanceWidth(r.text ?? "")
            + (r.submenu || r.opens || r.checked !== undefined ? Tokens.space3 + Tokens.iconSm : 0);
    }
    readonly property real headerWidth: !header || !atTop ? 0 : Tokens.space4 * 2 + Tokens.appMenuIcon + Tokens.space3 + fm.advanceWidth(header.title ?? "")
    width: Math.max(Tokens.contextMenuMinWidth, Math.min(dense ? Tokens.coralSuggestWidth : Tokens.contextMenuMaxWidth, Math.ceil(flat.reduce((m, r) => Math.max(m, rowWidth(r)), headerWidth))))
    height: Math.min(column.implicitHeight, maxHeight)
    implicitWidth: width
    implicitHeight: height

    Accessible.role: Accessible.PopupMenu

    // Each group's card in this item's coordinates, for the window's blur (frosted, the
    // compositor blurs behind the cards only, not the gaps between them).
    readonly property var cardRects: {
        column.height;
        column.x;
        flick.contentY;
        const out = [];
        for (let i = 0; i < groupRepeater.count; i++) {
            const g = groupRepeater.itemAt(i);
            if (g)
                out.push(Qt.rect(column.x + g.x, g.y - flick.contentY, g.width, g.height));
        }
        return out;
    }

    // ── drawing ─────────────────────────────────────────────────
    Flickable {
        id: flick
        anchors.fill: parent
        contentHeight: column.implicitHeight
        interactive: contentHeight > height
        boundsBehavior: Flickable.StopAtBounds
        clip: interactive

        Column {
            id: column
            width: root.width
            spacing: Tokens.space1
            x: slide.value * root._dir * Tokens.space6
            opacity: 1 - slide.value * 0.6

            Repeater {
                id: groupRepeater
                model: root.groups
                Item {
                    id: groupCard
                    required property var modelData
                    required property int index
                    readonly property bool hasHeader: index === 0 && root.atTop && root.header !== null
                    width: root.width
                    height: rows.implicitHeight + Tokens.space1 * 2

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
                    Rectangle {
                        id: card
                        anchors.fill: parent
                        radius: Tokens.contextMenuRadius
                        color: Colors.chrome(Colors.surfaceContainerHigh)
                        border.width: Colors.frosted ? 1 : 0
                        border.color: Colors.frostEdge
                    }

                    Column {
                        id: rows
                        y: Tokens.space1
                        width: parent.width

                        // The thing the menu is about: its icon and name.
                        Item {
                            visible: groupCard.hasHeader
                            width: parent.width
                            height: visible ? root.rowHeight : 0
                            Rectangle {
                                id: headerIcon
                                x: Tokens.space4
                                anchors.verticalCenter: parent.verticalCenter
                                width: Tokens.appMenuIcon
                                height: Tokens.appMenuIcon
                                radius: Tokens.pill(width)
                                color: root.header?.iconSource ? "transparent" : Colors.secondaryContainer
                                Icon {
                                    visible: !root.header?.iconSource
                                    anchors.centerIn: parent
                                    name: root.header?.icon ?? ""
                                    size: Tokens.iconSm
                                    filled: true
                                    color: Colors.on.secondaryContainer
                                }
                                AppIcon {
                                    visible: !!root.header?.iconSource
                                    anchors.fill: parent
                                    implicitSize: Tokens.appMenuIcon
                                    source: root.header?.iconSource ?? ""
                                }
                            }
                            StyledText {
                                x: headerIcon.x + headerIcon.width + Tokens.space3
                                anchors.verticalCenter: parent.verticalCenter
                                width: parent.width - x - Tokens.space4
                                style: "tileLabel"
                                elide: Text.ElideRight
                                text: root.header?.title ?? ""
                            }
                        }

                        Repeater {
                            model: groupCard.modelData
                            Item {
                                id: row
                                required property var modelData
                                required property int index
                                readonly property int fi: (root.starts[groupCard.index] ?? 0) + index
                                readonly property bool isCurrent: root.current === fi
                                readonly property bool on: modelData.enabled ?? true
                                readonly property bool danger: modelData.danger ?? false
                                readonly property var seg: modelData.segmented ?? null
                                readonly property var btns: modelData.buttons ?? null
                                width: parent.width
                                height: seg ? Tokens.settingsButtonHeight + Tokens.space2 * 2 : btns ? Tokens.appTool + Tokens.space2 * 2 : root.rowHeight
                                opacity: on ? 1 : Tokens.disabledOpacity

                                Accessible.role: seg || btns ? Accessible.Grouping : modelData.checked !== undefined ? Accessible.CheckBox : Accessible.MenuItem
                                Accessible.name: seg ? seg.label : btns ? modelData.label ?? "" : modelData.text ?? ""
                                Accessible.checkable: modelData.checked !== undefined
                                Accessible.checked: modelData.checked ?? false

                                // The state layer: an inset pill.
                                Rectangle {
                                    visible: !row.seg && !row.btns
                                    x: Tokens.space1
                                    width: parent.width - Tokens.space1 * 2
                                    height: parent.height
                                    radius: Tokens.radiusMd
                                    color: Qt.alpha(row.danger ? Colors.error : Colors.on.surface,
                                        rowMouse.pressed ? Tokens.statePressedOpacity : row.isCurrent && row.on && (root.keyboardUsed || rowMouse.containsMouse) ? Tokens.stateHoverOpacity : 0)
                                    border.width: row.isCurrent && root.activeFocus && root.keyboardUsed ? 2 : 0
                                    border.color: Colors.primary
                                }
                                IconImage {
                                    visible: !row.seg && !row.btns && !!row.modelData.image
                                    x: Tokens.space4
                                    anchors.verticalCenter: parent.verticalCenter
                                    width: Tokens.contextMenuIcon
                                    height: Tokens.contextMenuIcon
                                    implicitSize: Tokens.contextMenuIcon * (QsWindow.window?.contentScale ?? 1)
                                    source: row.modelData.image ?? ""
                                    asynchronous: true
                                }
                                Icon {
                                    id: rowIcon
                                    visible: !row.seg && !row.btns && (!!row.modelData.image || (root.icons && !!row.modelData.icon))
                                    opacity: row.modelData.image ? 0 : 1
                                    x: Tokens.space4
                                    anchors.verticalCenter: parent.verticalCenter
                                    name: row.modelData.icon ?? ""
                                    size: root.iconSize
                                    color: row.danger ? Colors.error : Colors.on.surfaceVariant
                                }
                                StyledText {
                                    visible: !row.seg && !row.btns
                                    x: rowIcon.visible ? rowIcon.x + rowIcon.width + Tokens.space3 : Tokens.space4
                                    anchors.verticalCenter: parent.verticalCenter
                                    width: (trail.visible ? trail.x - Tokens.space3 : parent.width - Tokens.space4) - x
                                    style: root.rowStyle
                                    elide: Text.ElideRight
                                    color: row.danger ? Colors.error : Colors.on.surface
                                    text: row.modelData.text ?? ""
                                }
                                Icon {
                                    id: trail
                                    visible: !row.seg && !row.btns && (!!row.modelData.submenu || !!row.modelData.opens || row.modelData.checked === true)
                                    anchors.right: parent.right
                                    anchors.rightMargin: Tokens.space4
                                    anchors.verticalCenter: parent.verticalCenter
                                    name: row.modelData.submenu || row.modelData.opens ? "chevron_right" : "check"
                                    size: Tokens.iconSm
                                    color: row.modelData.submenu || row.modelData.opens ? Colors.on.surfaceVariant : Colors.primary
                                }
                                MouseArea {
                                    id: rowMouse
                                    visible: !row.seg && !row.btns
                                    anchors.fill: parent
                                    hoverEnabled: true
                                    cursorShape: row.on ? Qt.PointingHandCursor : Qt.ArrowCursor
                                    onContainsMouseChanged: if (containsMouse && row.on) root.current = row.fi
                                    onClicked: root.activate(row.fi)
                                }
                                Row {
                                    visible: !!row.btns
                                    anchors.centerIn: parent
                                    spacing: Tokens.spaceHalf
                                    Repeater {
                                        model: row.btns ?? []
                                        Item {
                                            id: btn
                                            required property var modelData
                                            required property int index
                                            width: Tokens.appTool
                                            height: Tokens.appTool
                                            CayButton {
                                                anchors.fill: parent
                                                size: Tokens.appTool
                                                icon: btn.modelData.icon
                                                label: btn.modelData.label
                                                selected: btn.modelData.selected ?? false
                                                onClicked: {
                                                    root._btn = Object.assign({}, root._btn, { [row.fi]: btn.index });
                                                    root.activate(row.fi);
                                                }
                                            }
                                            Rectangle {
                                                anchors.fill: parent
                                                radius: Tokens.pill(width)
                                                color: "transparent"
                                                border.width: row.isCurrent && root.keyboardUsed && (root._btn[row.fi] ?? 0) === btn.index ? 2 : 0
                                                border.color: Colors.primary
                                            }
                                        }
                                    }
                                }
                                SegmentedButtons {
                                    visible: !!row.seg
                                    x: Tokens.space3
                                    width: parent.width - Tokens.space3 * 2
                                    height: Tokens.settingsButtonHeight
                                    anchors.verticalCenter: parent.verticalCenter
                                    label: row.seg?.label ?? ""
                                    options: row.seg?.options ?? []
                                    current: root._seg[row.fi] ?? row.seg?.current ?? ""
                                    onSelected: v => root.pickSegment(row.fi, v)
                                }
                            }
                        }
                    }
                }
            }
        }
    }
}
