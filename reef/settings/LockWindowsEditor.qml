import QtQuick
import QtQuick.Effects
import qs.theme
import qs.services
import qs.components
import qs.modules.lock

// Settings → Lock screen → Windowed: the windowed password as it looks, scaled to fit, and
// edited in place (SURFACES.md → Settings → Lock screen). Your window sits between the
// side windows on the lock screen's background, with their real widgets (LockSideWindow).
//
//   Your window: click its left, middle or right to align your picture and name there
//     (lock.windowAlign); with it focused, Left and Right do the same.
//   A widget: click to select it; drag it to another place or the other window. Selected,
//     the controls below change its size, move it, or remove it. With it focused: Enter
//     selects, Up/Down move it earlier or later, Left/Right to that side's window, Delete
//     removes it.
//   A side window (or its outline, when empty): click to choose where new widgets go;
//     the chips below add them.
//
// Everything saves as it changes (services/LockWidgets, lock.windows.left / right).
Rectangle {
    id: root

    readonly property var lock: Config.options.lock
    readonly property string align: lock.windowAlign

    // What's selected: { kind: "middle" } | { kind: "window", side } | { kind: "tile", side, index }.
    property var selection: ({ kind: "window", side: "left" })
    readonly property string targetSide: selection.side ?? "left"
    readonly property var selectedEntry: selection.kind === "tile" ? (LockWidgets.entries(selection.side)[selection.index] ?? null) : null
    // A widget moved from the keyboard keeps the focus (its tile is made anew where it lands).
    property bool refocus: false

    function select(s) {
        selection = s;
    }
    function edit(side, fn) {
        const e = LockWidgets.entries(side).map(x => Object.assign({}, x));
        fn(e);
        LockWidgets.save(side, e);
    }
    // Moves a widget to `toSide` before `toIndex` (-1: the end) and keeps it selected.
    function move(fromSide, fromIndex, toSide, toIndex) {
        const from = LockWidgets.entries(fromSide).map(x => Object.assign({}, x));
        const moved = from.splice(fromIndex, 1)[0];
        if (!moved)
            return;
        const to = fromSide === toSide ? from : LockWidgets.entries(toSide).map(x => Object.assign({}, x));
        let at = toIndex < 0 || toIndex > to.length ? to.length : toIndex;
        to.splice(at, 0, moved);
        if (fromSide !== toSide)
            LockWidgets.save(fromSide, from);
        LockWidgets.save(toSide, to);
        select({ kind: "tile", side: toSide, index: at });
    }
    function remove(side, index) {
        edit(side, e => e.splice(index, 1));
        select({ kind: "window", side: side });
    }

    implicitHeight: column.implicitHeight + Tokens.settingsCardPadding * 2
    radius: Tokens.radiusXl
    color: Colors.surfaceContainerHigh
    Accessible.role: Accessible.Grouping
    Accessible.name: I18n.tr("Windowed password")

    Column {
        id: column
        x: Tokens.settingsCardPadding
        y: Tokens.settingsCardPadding
        width: parent.width - Tokens.settingsCardPadding * 2
        spacing: Tokens.settingsCardGap

        // ── the stage, at the lock screen's own sizes, scaled to fit ──
        Item {
            id: frame
            width: parent.width
            height: Math.round(stage.height * stage.scale)

            ShapeImage {
                anchors.fill: parent
                shape: "squircle"
                source: WallpaperPreview.url
                color: Colors.surfaceContainerHighest
                // The lock screen's background: blurred, unless it shows the wallpaper as is.
                layer.enabled: root.lock.background === "blur" && Performance.blur
                layer.effect: MultiEffect {
                    blurEnabled: true
                    blur: 1
                    blurMax: Tokens.space8
                }
            }

            Item {
                id: stage

                readonly property real margin: Tokens.space8
                readonly property real winW: Tokens.lockWindowWidth
                readonly property real winH: Tokens.lockWindowHeight
                readonly property real winX: margin + Tokens.lockSideWidth + Tokens.lockWindowGap
                readonly property real winY: margin
                readonly property real winPad: Tokens.space5

                width: Tokens.lockSideWidth * 2 + Tokens.lockWindowGap * 2 + winW + margin * 2
                height: winH + margin * 2
                scale: frame.width / width
                transformOrigin: Item.TopLeft

                SideWindow {
                    id: leftSide
                    editor: root
                    stageItem: stage
                    drag: dragState
                    side: "left"
                    x: stage.winX - Tokens.lockWindowGap - width
                }
                SideWindow {
                    id: rightSide
                    editor: root
                    stageItem: stage
                    drag: dragState
                    side: "right"
                    x: stage.winX + stage.winW + Tokens.lockWindowGap
                }
                MiddleWindow {
                    editor: root
                    stageItem: stage
                    x: stage.winX
                    y: stage.winY
                    width: stage.winW
                    height: stage.winH
                }

                // The widget being dragged, under the pointer.
                Rectangle {
                    id: ghost
                    property string kind: ""
                    visible: kind !== ""
                    z: 10
                    radius: Tokens.radiusXl
                    color: Colors.primaryContainer
                    opacity: 0.9
                    Column {
                        anchors.centerIn: parent
                        spacing: Tokens.space2
                        Icon {
                            anchors.horizontalCenter: parent.horizontalCenter
                            name: LockWidgets.icons[ghost.kind] ?? "widgets"
                            size: Tokens.iconLg
                            filled: true
                            color: Colors.on.primaryContainer
                        }
                        StyledText {
                            anchors.horizontalCenter: parent.horizontalCenter
                            style: "titleMd"
                            color: Colors.on.primaryContainer
                            text: LockWidgets.labels[ghost.kind] ?? ""
                        }
                    }
                }
            }
        }

        // ── what's selected ──
        // Your window: its alignment (as clicking it does).
        Column {
            visible: root.selection.kind === "middle"
            width: parent.width
            spacing: Tokens.space2
            StyledText {
                style: "rowLabel"
                text: I18n.tr("Your window")
            }
            SegmentedButtons {
                width: parent.width
                label: I18n.tr("Your window's alignment")
                options: [{ value: "left", label: I18n.tr("Left") }, { value: "center", label: I18n.tr("Center") }, { value: "right", label: I18n.tr("Right") }]
                current: root.align
                onSelected: v => Config.options.lock.windowAlign = v
            }
        }

        // A widget: size, order, window, remove (a photo also picks its picture).
        Column {
            visible: root.selectedEntry !== null
            width: parent.width
            spacing: Tokens.space3

            readonly property var entry: root.selectedEntry
            readonly property string label: entry ? (LockWidgets.labels[entry.kind] ?? entry.kind) : ""
            readonly property int index: root.selection.index ?? 0
            readonly property int count: LockWidgets.entries(root.targetSide).length
            readonly property string other: root.targetSide === "left" ? "right" : "left"

            Item {
                width: parent.width
                height: Tokens.listRowHeight
                ListRow {
                    width: parent.width - tileButtons.width - Tokens.space2
                    icon: LockWidgets.icons[parent.parent.entry?.kind] ?? "widgets"
                    title: parent.parent.label
                    subtitle: root.targetSide === "left" ? I18n.tr("Left window") : I18n.tr("Right window")
                }
                Row {
                    id: tileButtons
                    anchors.right: parent.right
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: Tokens.spaceHalf
                    readonly property var info: parent.parent
                    CayButton {
                        icon: "arrow_upward"
                        label: I18n.tr("Move %1 earlier", tileButtons.info.label)
                        filled: false
                        enabled: tileButtons.info.index > 0
                        opacity: enabled ? 1 : Tokens.disabledOpacity
                        onClicked: root.move(root.targetSide, tileButtons.info.index, root.targetSide, tileButtons.info.index - 1)
                    }
                    CayButton {
                        icon: "arrow_downward"
                        label: I18n.tr("Move %1 later", tileButtons.info.label)
                        filled: false
                        enabled: tileButtons.info.index < tileButtons.info.count - 1
                        opacity: enabled ? 1 : Tokens.disabledOpacity
                        onClicked: root.move(root.targetSide, tileButtons.info.index, root.targetSide, tileButtons.info.index + 1)
                    }
                    CayButton {
                        icon: root.targetSide === "left" ? "arrow_forward" : "arrow_back"
                        label: tileButtons.info.other === "left" ? I18n.tr("Move %1 to the left window", tileButtons.info.label) : I18n.tr("Move %1 to the right window", tileButtons.info.label)
                        filled: false
                        onClicked: root.move(root.targetSide, tileButtons.info.index, tileButtons.info.other, -1)
                    }
                    CayButton {
                        icon: "close"
                        label: I18n.tr("Remove %1", tileButtons.info.label)
                        filled: false
                        onClicked: root.remove(root.targetSide, tileButtons.info.index)
                    }
                }
            }
            StyledText {
                readonly property var info: parent
                visible: info.entry !== null && !LockWidgets.pack(LockWidgets.entries(root.targetSide)).tiles.some(t => t.index === info.index)
                width: parent.width
                wrapMode: Text.Wrap
                style: "bodyMd"
                color: Colors.error
                text: I18n.tr("It doesn't fit in this window; make it or the others smaller.")
            }
            SegmentedButtons {
                readonly property var info: parent
                visible: (LockWidgets.allowed[info.entry?.kind] ?? []).length > 1
                width: parent.width
                label: I18n.tr("%1 size", info.label)
                options: (LockWidgets.allowed[info.entry?.kind] ?? []).slice()
                    .sort((a, b) => LockWidgets.sizes.indexOf(a) - LockWidgets.sizes.indexOf(b))
                    .map(v => ({ value: v, label: LockWidgets.sizeLabels[v] }))
                current: info.entry?.size ?? ""
                onSelected: v => root.edit(root.targetSide, e => e[info.index].size = v)
            }
            PillButton {
                readonly property var info: parent
                visible: info.entry?.kind === "photo"
                text: info.entry?.options?.path ? I18n.tr("Change picture") : I18n.tr("Choose picture")
                onClicked: {
                    const side = root.targetSide, i = info.index;
                    FilePicker.open({ title: I18n.tr("Choose a picture"), images: true },
                        paths => root.edit(side, e => e[i].options = Object.assign({}, e[i].options, { path: paths[0] })));
                }
            }
        }

        // A side window: what doesn't fit, and the widgets to add to it.
        Column {
            visible: root.selection.kind === "window"
            width: parent.width
            spacing: Tokens.space2

            readonly property int dropped: LockWidgets.pack(LockWidgets.entries(root.targetSide)).dropped

            StyledText {
                style: "rowLabel"
                text: root.targetSide === "left" ? I18n.tr("Add to the left window") : I18n.tr("Add to the right window")
            }
            StyledText {
                visible: parent.dropped > 0
                width: parent.width
                wrapMode: Text.Wrap
                style: "bodyMd"
                color: Colors.error
                text: parent.dropped === 1 ? I18n.tr("One widget doesn't fit; make some smaller.") : I18n.tr("%1 widgets don't fit; make some smaller.", parent.dropped)
            }
            Flow {
                width: parent.width
                spacing: Tokens.space2
                Repeater {
                    model: LockWidgets.kinds
                    Chip {
                        required property string modelData
                        text: "+ " + (LockWidgets.labels[modelData] ?? modelData)
                        neutralColor: Colors.surfaceContainerHighest
                        onClicked: {
                            const side = root.targetSide;
                            root.edit(side, e => e.push({ kind: modelData }));
                            root.select({ kind: "tile", side: side, index: LockWidgets.entries(side).length - 1 });
                        }
                    }
                }
            }
        }
    }

    // ── your window ─────────────────────────────────────────────
    component MiddleWindow: Item {
        id: middle
        required property Item editor
        required property Item stageItem

        readonly property bool selected: editor.selection.kind === "middle"
        readonly property real avatarX: editor.align === "left" ? stageItem.winPad
            : editor.align === "right" ? width - stageItem.winPad - Tokens.lockAvatar : (width - Tokens.lockAvatar) / 2
        readonly property int textAlign: editor.align === "left" ? Text.AlignLeft : editor.align === "right" ? Text.AlignRight : Text.AlignHCenter

        activeFocusOnTab: true
        Accessible.role: Accessible.Button
        Accessible.name: I18n.tr("Your window, aligned %1", editor.align === "left" ? I18n.tr("left") : editor.align === "right" ? I18n.tr("right") : I18n.tr("center"))
        Keys.onLeftPressed: Config.options.lock.windowAlign = editor.align === "right" ? "center" : "left"
        Keys.onRightPressed: Config.options.lock.windowAlign = editor.align === "left" ? "center" : "right"
        Keys.onReturnPressed: editor.select({ kind: "middle" })
        Keys.onSpacePressed: editor.select({ kind: "middle" })
        onActiveFocusChanged: if (activeFocus) editor.select({ kind: "middle" })

        RectangularShadow {
            anchors.fill: parent
            radius: Tokens.radius2xl
            offset.x: Colors.shadowMenu.x
            offset.y: Colors.shadowMenu.y
            blur: Colors.shadowMenu.blur
            color: Colors.shadowMenu.color
            cached: true
        }
        Rectangle {
            anchors.fill: parent
            radius: Tokens.radius2xl
            color: Colors.chrome(Colors.surfaceContainer)
            border.width: Colors.frosted ? 1 : 0
            border.color: Colors.frostEdge
        }

        // Where a click would align it: the third under the pointer.
        Rectangle {
            readonly property int third: alignMouse.containsMouse ? Math.max(0, Math.min(2, Math.floor(alignMouse.mouseX / (middle.width / 3)))) : -1
            visible: third >= 0
            x: third * middle.width / 3 + Tokens.space2
            y: Tokens.space2
            width: middle.width / 3 - Tokens.space4
            height: middle.height - Tokens.lockWindowField - stageItem.winPad - Tokens.space4
            radius: Tokens.radiusXl
            color: Colors.on.surface
            opacity: Tokens.stateHoverOpacity
        }

        Item {
            id: person
            anchors.fill: parent
            ShapeImage {
                id: avatar
                x: xSpring.value
                y: Tokens.space8 + Tokens.space2
                width: Tokens.lockAvatar
                height: Tokens.lockAvatar
                shape: Config.options.user.shape
                source: Lock.avatar
                icon: "person"
                iconSize: Tokens.lockAvatar / 2
                color: Colors.primaryContainer
                iconColor: Colors.on.primaryContainer
                Spring {
                    id: xSpring
                    spec: Motion.spatialDefault
                    target: middle.avatarX
                }
            }
            Column {
                x: stageItem.winPad
                y: avatar.y + avatar.height + Tokens.space4
                width: parent.width - stageItem.winPad * 2
                spacing: Tokens.spaceHalf
                StyledText {
                    width: parent.width
                    horizontalAlignment: middle.textAlign
                    elide: Text.ElideRight
                    style: "lockWindowName"
                    text: Lock.displayName
                }
                StyledText {
                    width: parent.width
                    visible: Config.options.user.handle && Lock.userName !== ""
                    horizontalAlignment: middle.textAlign
                    elide: Text.ElideRight
                    style: "bodyMd"
                    color: Colors.on.surfaceVariant
                    text: "@" + Lock.userName
                }
            }
            // The password field, as on the lock screen (a few shapes typed).
            Rectangle {
                x: stageItem.winPad
                y: middle.height - stageItem.winPad - height
                width: middle.width - stageItem.winPad * 2
                height: Tokens.lockWindowField
                radius: Tokens.pill(height)
                color: Colors.surfaceContainerHigh
                Row {
                    x: Tokens.space4
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: Tokens.space1
                    Repeater {
                        model: 4
                        ShapeItem {
                            required property int index
                            width: Tokens.passwordShape
                            height: Tokens.passwordShape
                            radii: Shapes.sample(Shapes.passwordSequence[index % Shapes.passwordSequence.length] ?? "circle", width, height)
                            color: Colors.on.surface
                        }
                    }
                }
                Rectangle {
                    anchors.right: parent.right
                    anchors.rightMargin: (parent.height - height) / 2
                    anchors.verticalCenter: parent.verticalCenter
                    width: Tokens.lockIslandButton
                    height: Tokens.lockIslandButton
                    radius: Tokens.pill(height)
                    color: Colors.primary
                    Icon {
                        anchors.centerIn: parent
                        name: "arrow_forward"
                        size: Tokens.iconMd
                        color: Colors.on.primary
                    }
                }
            }
        }

        Ring {
            stageScale: middle.stageItem.scale
            selected: middle.selected
            focused: middle.activeFocus
            radius: Tokens.radius2xl
        }

        MouseArea {
            id: alignMouse
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: mouse => {
                const third = Math.max(0, Math.min(2, Math.floor(mouse.x / (width / 3))));
                Config.options.lock.windowAlign = ["left", "center", "right"][third];
                middle.forceActiveFocus();
                editor.select({ kind: "middle" });
            }
        }
    }

    // ── a side window, its widgets selectable and draggable ─────
    component SideWindow: Item {
        id: sideItem

        required property Item editor
        required property Item stageItem
        required property QtObject drag
        property string side: "left"
        readonly property var entries: LockWidgets.entries(side)
        readonly property var packed: LockWidgets.pack(entries)
        readonly property bool empty: packed.tiles.length === 0
        readonly property bool selected: editor.selection.kind === "window" && editor.selection.side === side
        readonly property bool dropTarget: drag.active && drag.overSide === side

        width: Tokens.lockSideWidth
        height: empty ? Tokens.lockSideHeight : window.height
        y: stageItem.winY + (stageItem.winH - height) / 2
        // A step behind your window, as on the lock screen.
        transformOrigin: side === "left" ? Item.Right : Item.Left
        scale: Tokens.lockSideDepth

        LockSideWindow {
            id: window
            side: sideItem.side
            load: true
            open: true
        }

        // Empty: an outline where the window would be (the lock screen shows none).
        Rectangle {
            visible: sideItem.empty
            anchors.fill: parent
            radius: Tokens.radius2xl
            color: Colors.chrome(Colors.surfaceContainerLow)
            opacity: 0.6
            border.width: 2 / stageItem.scale
            border.color: Colors.outlineVariant
            Icon {
                anchors.centerIn: parent
                name: "add"
                size: Tokens.iconLg
                color: Colors.on.surfaceVariant
            }
        }

        // Clicking the window (not a widget) picks it for adding.
        MouseArea {
            anchors.fill: parent
            cursorShape: Qt.PointingHandCursor
            onClicked: editor.select({ kind: "window", side: sideItem.side })
        }
        Ring {
            stageScale: sideItem.stageItem.scale
            selected: sideItem.selected || sideItem.dropTarget
            focused: false
            radius: Tokens.radius2xl
        }

        Repeater {
            model: sideItem.packed.tiles

            Item {
                id: tileArea
                required property var modelData
                required property int index
                readonly property int entryIndex: modelData.index
                readonly property string label: LockWidgets.labels[modelData.entry.kind] ?? modelData.entry.kind
                readonly property bool selected: sideItem.editor.selection.kind === "tile" && sideItem.editor.selection.side === sideItem.side && sideItem.editor.selection.index === entryIndex

                x: window.pad + modelData.col * (window.cell + window.gap)
                y: window.pad + modelData.row * (window.cell + window.gap)
                width: modelData.cols * window.cell + (modelData.cols - 1) * window.gap
                height: modelData.rows * window.cell + (modelData.rows - 1) * window.gap
                opacity: sideItem.drag.active && sideItem.drag.side === sideItem.side && sideItem.drag.index === entryIndex ? 0.35 : 1

                activeFocusOnTab: true
                Accessible.role: Accessible.Button
                Accessible.name: label + ", " + (LockWidgets.sizeLabels[modelData.entry.size] ?? "") + ", " + (sideItem.side === "left" ? I18n.tr("Left window") : I18n.tr("Right window"))
                Accessible.selected: selected
                onActiveFocusChanged: if (activeFocus) sideItem.editor.select({ kind: "tile", side: sideItem.side, index: entryIndex })
                Keys.onReturnPressed: sideItem.editor.select({ kind: "tile", side: sideItem.side, index: entryIndex })
                Keys.onSpacePressed: sideItem.editor.select({ kind: "tile", side: sideItem.side, index: entryIndex })
                function keyMove(toSide, to) {
                    sideItem.editor.refocus = true;
                    sideItem.editor.move(sideItem.side, entryIndex, toSide, to);
                }
                Component.onCompleted: if (selected && sideItem.editor.refocus) {
                    sideItem.editor.refocus = false;
                    forceActiveFocus();
                }
                Keys.onUpPressed: if (entryIndex > 0) keyMove(sideItem.side, entryIndex - 1)
                Keys.onDownPressed: if (entryIndex < sideItem.entries.length - 1) keyMove(sideItem.side, entryIndex + 1)
                Keys.onLeftPressed: if (sideItem.side === "right") keyMove("left", -1)
                Keys.onRightPressed: if (sideItem.side === "left") keyMove("right", -1)
                Keys.onDeletePressed: sideItem.editor.remove(sideItem.side, entryIndex)

                Rectangle {
                    anchors.fill: parent
                    radius: Tokens.radiusXl
                    color: Colors.on.surface
                    opacity: tileMouse.pressed ? Tokens.statePressedOpacity : tileMouse.containsMouse ? Tokens.stateHoverOpacity : 0
                }
                Ring {
                    stageScale: sideItem.stageItem.scale
                    selected: tileArea.selected
                    focused: tileArea.activeFocus
                    radius: Tokens.radiusXl
                }

                MouseArea {
                    id: tileMouse
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: sideItem.drag.active ? Qt.ClosedHandCursor : Qt.OpenHandCursor
                    preventStealing: true
                    property point start
                    onPressed: mouse => {
                        start = Qt.point(mouse.x, mouse.y);
                        tileArea.forceActiveFocus();
                        sideItem.editor.select({ kind: "tile", side: sideItem.side, index: tileArea.entryIndex });
                    }
                    onPositionChanged: mouse => {
                        if (!pressed)
                            return;
                        const p = mapToItem(sideItem.stageItem, mouse.x, mouse.y);
                        if (!sideItem.drag.active) {
                            if (Math.hypot(mouse.x - start.x, mouse.y - start.y) * sideItem.stageItem.scale < Qt.styleHints.startDragDistance)
                                return;
                            sideItem.drag.begin(sideItem.side, tileArea.entryIndex, tileArea.modelData.entry.kind, tileArea.width, tileArea.height);
                        }
                        sideItem.drag.update(p);
                    }
                    onReleased: mouse => {
                        if (sideItem.drag.active)
                            sideItem.drag.drop(mapToItem(sideItem.stageItem, mouse.x, mouse.y));
                    }
                    onCanceled: sideItem.drag.cancel()
                }
            }
        }
    }

    // A selection or focus ring around an area of the stage (2 px on screen, whatever the scale).
    component Ring: Rectangle {
        required property real stageScale
        property bool selected: false
        property bool focused: false
        anchors.fill: parent
        anchors.margins: -border.width
        color: "transparent"
        radius: Tokens.radiusXl
        border.width: (selected ? 3 : 2) / stageScale
        border.color: Colors.primary
        opacity: selected || focused ? 1 : 0
        Behavior on opacity {
            MotionAnimation { spec: Motion.effectsFast }
        }
    }

    // ── dragging a widget ───────────────────────────────────────
    QtObject {
        id: dragState
        property bool active: false
        property string side: ""
        property int index: -1
        property string overSide: ""

        function begin(s, i, kind, w, h) {
            side = s;
            index = i;
            ghost.kind = kind;
            ghost.width = w * Tokens.lockSideDepth;
            ghost.height = h * Tokens.lockSideDepth;
            active = true;
        }
        function windowAt(p) {
            for (const w of [leftSide, rightSide]) {
                const r = w.mapToItem(stage, 0, 0, w.width, w.height);
                if (p.x >= r.x && p.x <= r.x + r.width && p.y >= r.y && p.y <= r.y + r.height)
                    return w;
            }
            return null;
        }
        function update(p) {
            ghost.x = p.x - ghost.width / 2;
            ghost.y = p.y - ghost.height / 2;
            overSide = windowAt(p)?.side ?? "";
        }
        // Into the window under the pointer, before the first widget at or after the cell
        // it's over (the grid packs in reading order); anywhere else puts it back.
        function drop(p) {
            const w = windowAt(p);
            const from = side, fromIndex = index;
            cancel();
            if (!w)
                return;
            const local = stage.mapToItem(w, p.x, p.y);
            const step = Tokens.lockCell + Tokens.space3;
            const col = local.x < w.width / 2 ? 0 : 1;
            const row = Math.max(0, Math.floor((local.y - Tokens.space4) / step));
            const key = row * 2 + col;
            let to = -1;
            for (const t of w.packed.tiles) {
                const i = t.index;
                if (w.side === from && i === fromIndex)
                    continue;
                if (t.row * 2 + t.col >= key) {
                    to = i;
                    break;
                }
            }
            if (w.side === from) {
                if (to < 0)
                    to = w.entries.length - 1;
                else if (to > fromIndex)
                    to -= 1;
                if (to === fromIndex)
                    return;
            }
            root.move(from, fromIndex, w.side, to);
        }
        function cancel() {
            active = false;
            overSide = "";
            ghost.kind = "";
        }
    }
}
