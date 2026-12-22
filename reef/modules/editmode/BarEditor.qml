import QtQuick
import QtQuick.Shapes
import QtQuick.Effects
import qs.theme
import qs.services
import qs.components
import qs.modules.bar

// Edit mode → Bars, on the screen itself (SURFACES.md → Edit mode → Bars). Drawn over the bar
// components (edit mode's surface is above them), from where each bar reports itself and its
// cays (BarCays.geometry):
//   - every component gets a dashed primary outline edit-outline-gap outside it (solid and
//     thicker when selected) with a remove badge (not on the main bar). A click selects it
//     (its card opens above the island); dragging it moves it to a free place on any edge.
//   - every cay is a handle: a click selects it (a ring and a remove badge), dragging it moves
//     it within its bar, to another bar, or off the bars (back to the tray). With a cay
//     selected: Left/Right move it, Shift+Left/Right to the next zone, Delete takes it off.
//   - while a cay is dragged, a primary marker shows where it lands; while a preset or a bar
//     is dragged, the free places it fits light up as dashed slots (a full-width one fits an
//     empty edge; a fit one any free start, middle or end place). A chip rides on the pointer.
// Drops apply live (BarLayout); the bars spring into place.
Item {
    id: root

    required property string screenName
    property bool active: false
    anchors.fill: parent

    // The component and the cay selected (BarLayout ids, BarCays ids).
    property string selected: ""
    property string selectedCay: ""
    readonly property var geos: active ? BarCays.geometryOn(screenName) : []
    function geoOf(id) {
        return geos.find(g => g.compId === id) ?? null;
    }
    // The Repeaters run on id lists that change only when ids come or go (a JS array model is
    // rebuilt on every change, which would drop a drag or the keyboard while the bars move).
    property var geoIds: []
    onGeosChanged: {
        const ids = geos.map(g => g.compId).sort();
        if (JSON.stringify(ids) !== JSON.stringify(geoIds))
            geoIds = ids;
    }
    readonly property var emptyGeo: ({ compId: "", rect: { x: 0, y: 0, w: 0, h: 0 }, cays: [], zones: { start: [], center: [], end: [] }, vertical: false, fit: false, length: 0 })

    onActiveChanged: {
        cancelDrag();
        selectedCay = "";
        selected = active ? (BarLayout.main?.id ?? "") : "";
    }
    onSelectedChanged: if (selected !== "") BarCays.target = selected
    // A removed component isn't selected any more.
    Connections {
        target: BarLayout
        function onIdsChanged() {
            if (root.selected !== "" && !BarLayout.ids.includes(root.selected))
                root.selected = BarLayout.main?.id ?? "";
        }
    }

    // ── dragging ────────────────────────────────────────────────
    // { kind: "cay" | "preset" | "comp", id, icon, label, from (a cay's component) }
    property var drag: null
    property point at: Qt.point(0, 0)
    property var target: null
    readonly property bool dragging: drag !== null
    function startDrag(d, p) {
        drag = d;
        at = p;
        target = computeTarget(p);
    }
    function moveDrag(p) {
        if (!drag)
            return;
        at = p;
        target = computeTarget(p);
    }
    function endDrag(p) {
        if (!drag)
            return;
        const d = drag, t = computeTarget(p);
        cancelDrag();
        if (d.kind === "cay") {
            if (t) {
                BarLayout.moveCay(d.id === "spacer" && !d.from ? BarCays.nextSpacer() : d.id, d.from ?? "", t.compId, t.zone, t.index);
                selected = t.compId;
                selectedCay = d.id === "spacer" && !d.from ? "" : d.id;
            } else if (d.from) {
                BarCays.remove(d.id, d.from);
                selectedCay = "";
            }
        } else if (t) {
            if (d.kind === "preset")
                selected = BarLayout.add(d.id, t.edge, t.place);
            else
                BarLayout.place(d.id, screenName, t.edge, t.place === "full" ? "full" : "fit", t.place === "full" ? undefined : t.place);
        }
    }
    function cancelDrag() {
        drag = null;
        target = null;
    }

    // Where a drag at `p` would land: a cay → { compId, zone, index, marker }; a preset or a
    // bar → { edge, place, rect } (null: nowhere).
    function computeTarget(p) {
        if (!drag)
            return null;
        return drag.kind === "cay" ? cayTarget(p) : slotTarget(p);
    }
    function distance(p, r) {
        const dx = Math.max(r.x - p.x, 0, p.x - (r.x + r.w));
        const dy = Math.max(r.y - p.y, 0, p.y - (r.y + r.h));
        return Math.hypot(dx, dy);
    }
    function cayTarget(p) {
        let best = null, bestD = Tokens.editDropReach;
        for (const g of geos) {
            const d = distance(p, g.rect);
            if (d <= bestD) {
                best = g;
                bestD = d;
            }
        }
        if (!best)
            return null;
        const g = best;
        const along = g.vertical ? p.y : p.x;
        const rectOf = id => g.cays.find(c => c.id === id) ?? null;
        const mid = r => g.vertical ? r.y + r.h / 2 : r.x + r.w / 2;
        // The zone: the one of the cay under the pointer, else by thirds of the edge.
        let zone = g.fit ? "start" : "";
        if (!g.fit) {
            for (const z of ["start", "center", "end"])
                for (const id of g.zones[z] ?? []) {
                    const r = rectOf(id);
                    if (r && distance(p, r) < 1)
                        zone = z;
                }
            if (zone === "") {
                const t = along / Math.max(1, g.length);
                zone = t < 1 / 3 ? "start" : t > 2 / 3 ? "end" : "center";
            }
        }
        const ids = (g.fit ? [].concat(g.zones.start, g.zones.center, g.zones.end) : g.zones[zone] ?? []).filter(id => id !== drag.id);
        let index = 0, markAt = along;
        for (let i = 0; i < ids.length; i++) {
            const r = rectOf(ids[i]);
            if (!r)
                continue;
            if (mid(r) < along) {
                index = i + 1;
                markAt = (g.vertical ? r.y + r.h : r.x + r.w) + Tokens.space1;
            } else {
                if (index === i)
                    markAt = (g.vertical ? r.y : r.x) - Tokens.space1;
                break;
            }
        }
        const t = Tokens.editOutlineSelected;
        const marker = g.vertical ? { x: g.rect.x, y: markAt - t / 2, w: g.rect.w, h: t } : { x: markAt - t / 2, y: g.rect.y, w: t, h: g.rect.h };
        return { compId: g.compId, zone: zone, index: index, marker: marker };
    }

    // ── places for a bar ────────────────────────────────────────
    // The free places a dragged preset or bar fits, as screen rects along each edge.
    readonly property real slotDepth: Tokens.cayHeight + Tokens.space2 * 2
    readonly property var slots: {
        if (!drag || drag.kind === "cay")
            return [];
        const comp = drag.kind === "comp" ? BarLayout.component(screenName, drag.id) : null;
        const preset = drag.kind === "preset" ? BarLayout.presets[drag.id] : null;
        const wantsFull = (comp ?? preset)?.width === "full";
        const out = [];
        for (const e of BarLayout.edges) {
            // A menu bar is a top or bottom thing.
            if (drag.id === "menubar" && (e === "left" || e === "right"))
                continue;
            const free = BarLayout.freePlaces(screenName, e, comp?.id ?? "");
            const places = wantsFull ? free.filter(f => f === "full") : free.filter(f => f !== "full").concat(free.includes("full") ? ["start", "center", "end"] : []);
            for (const pl of [...new Set(places)])
                out.push({ edge: e, place: pl, rect: slotRect(e, pl) });
        }
        return out;
    }
    function slotRect(edge, place) {
        const vertical = edge === "left" || edge === "right";
        const len = vertical ? height : width;
        const inset = Tokens.radiusXl + Tokens.space2;
        const span = len - inset * 2;
        const third = (span - Tokens.space2 * 2) / 3;
        const a = place === "full" ? inset : inset + ({ start: 0, center: 1, end: 2 })[place] * (third + Tokens.space2);
        const l = place === "full" ? span : third;
        const d = slotDepth;
        if (edge === "bottom")
            return { x: a, y: height - d - Tokens.space1, w: l, h: d };
        if (edge === "top")
            return { x: a, y: Tokens.space1, w: l, h: d };
        if (edge === "left")
            return { x: Tokens.space1, y: a, w: d, h: l };
        return { x: width - d - Tokens.space1, y: a, w: d, h: l };
    }
    function slotTarget(p) {
        let best = null, bestD = Tokens.editDropReach;
        for (const s of slots) {
            const d = distance(p, s.rect);
            if (d < bestD) {
                best = s;
                bestD = d;
            }
        }
        return best;
    }

    // ── keyboard on a selected cay ──────────────────────────────
    function nudgeCay(compId, id, step, zoneStep) {
        const c = BarLayout.all.find(x => x.id === compId);
        if (!c)
            return;
        const z = BarCays.zonesOf(BarCays.clean(c.cays));
        const zones = ["start", "center", "end"];
        let zone = zones.find(k => z[k].includes(id));
        let index = z[zone].indexOf(id);
        if (zoneStep !== 0 && c.width === "full") {
            const n = zones.indexOf(zone) + zoneStep;
            if (n < 0 || n > 2)
                return;
            zone = zones[n];
            index = zoneStep > 0 ? 0 : z[zone].length;
        } else {
            index = Math.max(0, Math.min(z[zone].length - 1, index + step));
        }
        BarLayout.moveCay(id, c.id, c.id, zone, index);
    }

    // ── drawing ─────────────────────────────────────────────────
    // A click on bare screen deselects the cay (the component stays selected).
    MouseArea {
        anchors.fill: parent
        enabled: root.active
        onClicked: root.selectedCay = ""
    }

    // The slots for a dragged preset or bar.
    Repeater {
        model: root.slots
        Item {
            required property var modelData
            readonly property bool hot: root.target && root.target.edge === modelData.edge && root.target.place === modelData.place
            x: modelData.rect.x
            y: modelData.rect.y
            width: modelData.rect.w
            height: modelData.rect.h
            Rectangle {
                anchors.fill: parent
                radius: Tokens.pill(Math.min(width, height))
                color: Qt.alpha(Colors.primary, parent.hot ? 0.24 : 0.08)
            }
            DashedRect {
                anchors.fill: parent
                corner: Tokens.pill(Math.min(width, height))
                solid: parent.hot
            }
        }
    }

    // Each component: its outline, and its cays' handles.
    Repeater {
        model: root.geoIds
        Item {
            id: compItem
            required property string modelData
            readonly property var g: root.geoOf(modelData) ?? root.emptyGeo
            property var cayIds: []
            onGChanged: {
                const ids = g.cays.map(c => c.id).filter(id => id !== Mods.previewId).sort();
                if (JSON.stringify(ids) !== JSON.stringify(cayIds))
                    cayIds = ids;
            }
            readonly property bool isSelected: root.selected === g.compId
            readonly property bool moving: root.drag?.kind === "comp" && root.drag.id === g.compId
            readonly property real gap: Tokens.editOutlineGap
            x: g.rect.x - gap
            y: g.rect.y - gap
            width: g.rect.w + gap * 2
            height: g.rect.h + gap * 2
            opacity: moving ? 0.4 : 1

            DashedRect {
                anchors.fill: parent
                corner: Tokens.pill(Math.min(width, height))
                solid: compItem.isSelected
            }
            // The outline's ring takes the bar itself: select, or drag it elsewhere.
            DragArea {
                anchors.fill: parent
                onTapped: {
                    root.selected = compItem.g.compId;
                    root.selectedCay = "";
                }
                onDragStarted: p => root.startDrag({ kind: "comp", id: compItem.g.compId, icon: BarLayout.iconOf(compItem.g.compId), label: BarLayout.nameOf(compItem.g.compId) }, p)
                onDragMoved: p => root.moveDrag(p)
                onDropped: p => root.endDrag(p)
                Accessible.role: Accessible.Button
                Accessible.name: BarLayout.nameOf(compItem.g.compId)
            }
            RemoveBadge {
                visible: true
                x: -width / 3
                y: -height / 3
                label: I18n.tr("Remove %1", BarLayout.nameOf(compItem.g.compId))
                onClicked: BarLayout.remove(compItem.g.compId)
            }

            // The cay being made (services/Maker): only shown.
            DashedRect {
                readonly property var r: compItem.g.cays.find(c => c.id === Mods.previewId) ?? null
                visible: r !== null
                x: (r?.x ?? 0) - compItem.x - Tokens.editOutlineGap
                y: (r?.y ?? 0) - compItem.y - Tokens.editOutlineGap
                width: (r?.w ?? 0) + Tokens.editOutlineGap * 2
                height: (r?.h ?? 0) + Tokens.editOutlineGap * 2
                corner: Tokens.pill(Math.min(width, height))
            }

            Repeater {
                model: compItem.cayIds
                Item {
                    id: handle
                    required property string modelData
                    readonly property string cayId: modelData
                    readonly property var r: compItem.g.cays.find(c => c.id === modelData) ?? { x: 0, y: 0, w: 0, h: 0 }
                    readonly property bool isSelected: root.selectedCay === cayId
                    readonly property bool moving: root.drag?.kind === "cay" && root.drag.id === cayId
                    x: r.x - compItem.x
                    y: r.y - compItem.y
                    width: r.w
                    height: r.h
                    opacity: moving ? 0.35 : 1

                    activeFocusOnTab: root.active
                    Accessible.role: Accessible.Button
                    Accessible.name: (BarCays.labels[BarCays.kind(cayId)] ?? cayId) + (isSelected ? ", " + I18n.tr("selected") : "")
                    Keys.onReturnPressed: root.selectedCay = cayId
                    Keys.onSpacePressed: root.selectedCay = cayId
                    Keys.onLeftPressed: event => root.nudgeCay(compItem.g.compId, cayId, -1, event.modifiers & Qt.ShiftModifier ? -1 : 0)
                    Keys.onRightPressed: event => root.nudgeCay(compItem.g.compId, cayId, 1, event.modifiers & Qt.ShiftModifier ? 1 : 0)
                    Keys.onUpPressed: event => root.nudgeCay(compItem.g.compId, cayId, -1, event.modifiers & Qt.ShiftModifier ? -1 : 0)
                    Keys.onDownPressed: event => root.nudgeCay(compItem.g.compId, cayId, 1, event.modifiers & Qt.ShiftModifier ? 1 : 0)
                    Keys.onDeletePressed: BarCays.remove(cayId, compItem.g.compId)
                    onActiveFocusChanged: if (activeFocus) {
                        root.selected = compItem.g.compId;
                        root.selectedCay = cayId;
                    }

                    Rectangle {
                        anchors.fill: parent
                        anchors.margins: -Tokens.spaceHalf
                        radius: Tokens.pill(Math.min(width, height))
                        color: Qt.alpha(Colors.primary, cayDrag.containsMouse && !handle.isSelected ? Tokens.stateHoverOpacity * 2 : 0)
                        border.width: handle.isSelected || handle.activeFocus ? Tokens.editOutlineSelected : 0
                        border.color: Colors.primary
                    }
                    DragArea {
                        id: cayDrag
                        anchors.fill: parent
                        onTapped: {
                            root.selected = compItem.g.compId;
                            root.selectedCay = handle.cayId;
                        }
                        onDragStarted: p => root.startDrag({ kind: "cay", id: handle.cayId, from: compItem.g.compId, icon: BarCays.icons[BarCays.kind(handle.cayId)] ?? "", label: BarCays.labels[BarCays.kind(handle.cayId)] ?? "" }, p)
                        onDragMoved: p => root.moveDrag(p)
                        onDropped: p => root.endDrag(p)
                    }
                    RemoveBadge {
                        visible: handle.isSelected
                        x: parent.width - width * 2 / 3
                        y: -height / 3
                        label: I18n.tr("Remove %1", BarCays.labels[BarCays.kind(handle.cayId)] ?? "")
                        onClicked: {
                            BarCays.remove(handle.cayId, compItem.g.compId);
                            root.selectedCay = "";
                        }
                    }
                }
            }
        }
    }

    // Where a dragged cay lands.
    Rectangle {
        readonly property var m: root.target?.marker ?? null
        visible: m !== null
        x: m?.x ?? 0
        y: m?.y ?? 0
        width: m?.w ?? 0
        height: m?.h ?? 0
        radius: Tokens.pill(Math.min(width, height))
        color: Colors.primary
    }

    // The chip riding on the pointer.
    Item {
        visible: root.dragging
        x: root.at.x - width / 2
        y: root.at.y - height - Tokens.space2
        width: ghostRow.implicitWidth + Tokens.space3 * 2
        height: Tokens.chipHeight
        RectangularShadow {
            anchors.fill: parent
            radius: Tokens.pill(height)
            offset.x: Colors.shadowMenu.x
            offset.y: Colors.shadowMenu.y
            blur: Colors.shadowMenu.blur
            color: Colors.shadowMenu.color
        }
        Rectangle {
            anchors.fill: parent
            radius: Tokens.pill(height)
            color: root.target ? Colors.primaryContainer : Colors.surfaceContainerHigh
        }
        Row {
            id: ghostRow
            anchors.centerIn: parent
            spacing: Tokens.space2
            Icon {
                anchors.verticalCenter: parent.verticalCenter
                name: root.drag?.icon ?? ""
                size: Tokens.iconSm
                color: root.target ? Colors.on.primaryContainer : Colors.on.surface
            }
            StyledText {
                anchors.verticalCenter: parent.verticalCenter
                style: "chipLabel"
                color: root.target ? Colors.on.primaryContainer : Colors.on.surface
                text: root.drag?.label ?? ""
            }
        }
    }

    // ── pieces ──────────────────────────────────────────────────
    component DashedRect: Shape {
        id: dashed
        property real corner: 0
        property bool solid: false
        preferredRendererType: Shape.CurveRenderer
        ShapePath {
            fillColor: "transparent"
            strokeColor: Colors.primary
            strokeWidth: solid ? Tokens.editOutlineSelected : Tokens.editOutline
            strokeStyle: solid ? ShapePath.SolidLine : ShapePath.DashLine
            dashPattern: [Tokens.editDash / Tokens.editOutline, Tokens.editDash / Tokens.editOutline]
            PathRectangle {
                x: Tokens.editOutline / 2
                y: Tokens.editOutline / 2
                width: Math.max(0, dashed.width - Tokens.editOutline)
                height: Math.max(0, dashed.height - Tokens.editOutline)
                radius: Math.max(0, dashed.corner - Tokens.editOutline / 2)
            }
        }
    }
    // A click (tapped) or a drag past a few pixels (started, moved, dropped; screen points).
    component DragArea: MouseArea {
        id: area
        signal tapped
        signal dragStarted(point p)
        signal dragMoved(point p)
        signal dropped(point p)
        property point pressAt
        property bool dragging: false
        hoverEnabled: true
        preventStealing: true
        cursorShape: dragging ? Qt.ClosedHandCursor : Qt.OpenHandCursor
        onPressed: mouse => {
            pressAt = Qt.point(mouse.x, mouse.y);
            dragging = false;
        }
        onPositionChanged: mouse => {
            if (!pressed)
                return;
            const p = mapToItem(null, mouse.x, mouse.y);
            if (!dragging && Math.hypot(mouse.x - pressAt.x, mouse.y - pressAt.y) > Tokens.space2) {
                dragging = true;
                dragStarted(p);
            } else if (dragging) {
                dragMoved(p);
            }
        }
        onReleased: mouse => {
            if (dragging) {
                dragging = false;
                dropped(mapToItem(null, mouse.x, mouse.y));
            } else {
                tapped();
            }
        }
        onCanceled: {
            if (dragging) {
                dragging = false;
                root.cancelDrag();
            }
        }
    }
    component RemoveBadge: Rectangle {
        id: badge
        property string label: ""
        signal clicked
        width: Tokens.iconXs + Tokens.space1
        height: width
        radius: Tokens.pill(width)
        color: badgeMouse.containsMouse ? Colors.errorContainer : Colors.surfaceContainerHighest
        border.width: 1
        border.color: Colors.outlineVariant
        Icon {
            anchors.centerIn: parent
            name: "close"
            size: Tokens.iconXs
            color: badgeMouse.containsMouse ? Colors.on.errorContainer : Colors.on.surface
        }
        Accessible.role: Accessible.Button
        Accessible.name: label
        MouseArea {
            id: badgeMouse
            anchors.fill: parent
            anchors.margins: -Tokens.space1
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: badge.clicked()
        }
    }
}
