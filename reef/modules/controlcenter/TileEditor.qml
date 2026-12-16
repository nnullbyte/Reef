import QtQuick
import qs.theme
import qs.services
import qs.components

// The control center's tiles while it's being customized (its edit state): the tiles in
// their four-column layout, each with a remove badge on its top-left. Drag one to a new
// place (the others make room as it moves), click it (or Enter) to switch it between small
// and large, and the badge (or Delete) takes it out. Arrow keys move the focused one.
// Every change is saved at once (QuickTiles → Config controlCenter).
Item {
    id: layout

    readonly property real gap: Tokens.space2
    readonly property real tileH: Tokens.tileHeight
    readonly property real cell: (width - gap * (QuickTiles.columns - 1)) / QuickTiles.columns
    // While dragging: the order with the dragged tile moved to where it would land.
    property string dragging: ""
    property int dropIndex: -1
    readonly property var shown: {
        const o = QuickTiles.order.slice();
        if (dragging === "" || dropIndex < 0)
            return o;
        o.splice(o.indexOf(dragging), 1);
        o.splice(Math.min(dropIndex, o.length), 0, dragging);
        return o;
    }
    readonly property var slots: QuickTiles.slots(shown)
    implicitHeight: Math.max(1, QuickTiles.pack(shown).length) * (tileH + gap) - gap

    function slotX(id) { const s = slots[id]; return s ? s.col * (cell + gap) : 0; }
    function slotY(id) { const s = slots[id]; return s ? s.row * (tileH + gap) : 0; }
    function slotW(id) { const s = slots[id]; return s ? s.span * cell + (s.span - 1) * gap : 0; }

    // The index in the order whose slot is nearest to (x, y).
    function nearest(id, x, y) {
        const others = QuickTiles.order.filter(t => t !== id);
        let best = 0, bestD = Infinity;
        for (let i = 0; i <= others.length; i++) {
            const trial = others.slice();
            trial.splice(i, 0, id);
            const s = QuickTiles.slots(trial)[id];
            const cx = s.col * (cell + gap) + (s.span * cell + (s.span - 1) * gap) / 2;
            const cy = s.row * (tileH + gap) + tileH / 2;
            const d = (cx - x) * (cx - x) + (cy - y) * (cy - y);
            if (d < bestD) {
                bestD = d;
                best = i;
            }
        }
        return best;
    }

    function moveBy(id, step) {
        const o = QuickTiles.order.slice();
        const i = o.indexOf(id), j = Math.max(0, Math.min(o.length - 1, i + step));
        if (i === j)
            return;
        o.splice(i, 1);
        o.splice(j, 0, id);
        QuickTiles.setOrder(o);
    }

    StyledText {
        anchors.centerIn: parent
        visible: QuickTiles.order.length === 0
        style: "bodyMd"
        color: Colors.on.surfaceVariant
        text: I18n.tr("No tiles")
    }

    Repeater {
        model: QuickTiles.order

        Item {
            id: tile
            required property string modelData
            required property int index
            readonly property bool on: QuickTiles.checked(modelData)
            readonly property bool large: QuickTiles.wide(modelData)
            readonly property bool held: tileDrag.active

            width: wSpring.value
            height: layout.tileH
            z: held ? 2 : 1

            Spring { id: mx; spec: Motion.spatialDefault; target: layout.slotX(tile.modelData) }
            Spring { id: my; spec: Motion.spatialDefault; target: layout.slotY(tile.modelData) }
            Spring { id: wSpring; spec: Motion.spatialDefault; target: layout.slotW(tile.modelData) }
            // Where the drag started and its offset, kept here: the others reflow under it
            // while it moves, and DragHandler zeroes its translation as it lets go.
            property real startX: 0
            property real startY: 0
            property real dx: 0
            property real dy: 0
            x: held ? startX + dx : mx.value
            y: held ? startY + dy : my.value
            scale: held && !Motion.reduceMotion ? 1.05 : 1

            activeFocusOnTab: true
            Accessible.role: Accessible.Button
            Accessible.name: QuickTiles.label(modelData) + ", " + (large ? I18n.tr("large") : I18n.tr("small")) + ", " + I18n.tr("%1 of %2", index + 1, QuickTiles.order.length)
            Keys.onLeftPressed: layout.moveBy(modelData, -1)
            Keys.onRightPressed: layout.moveBy(modelData, 1)
            Keys.onUpPressed: layout.moveBy(modelData, -2)
            Keys.onDownPressed: layout.moveBy(modelData, 2)
            Keys.onReturnPressed: QuickTiles.toggleSize(modelData)
            Keys.onSpacePressed: QuickTiles.toggleSize(modelData)
            Keys.onDeletePressed: QuickTiles.remove(modelData)

            DragHandler {
                id: tileDrag
                target: null
                cursorShape: Qt.ClosedHandCursor
                onActiveChanged: {
                    if (active) {
                        tile.startX = mx.value;
                        tile.startY = my.value;
                        tile.dx = 0;
                        tile.dy = 0;
                        layout.dragging = tile.modelData;
                    } else {
                        // Spring from where it was let go into its new place.
                        mx.restartFrom(tile.startX + tile.dx);
                        my.restartFrom(tile.startY + tile.dy);
                        const order = layout.shown;
                        layout.dragging = "";
                        layout.dropIndex = -1;
                        QuickTiles.setOrder(order);
                    }
                }
                onActiveTranslationChanged: {
                    if (!active)
                        return;
                    tile.dx = activeTranslation.x;
                    tile.dy = activeTranslation.y;
                    layout.dropIndex = layout.nearest(tile.modelData, tile.startX + tile.dx + tile.width / 2, tile.startY + tile.dy + tile.height / 2);
                }
            }
            HoverHandler {
                id: hover
                cursorShape: Qt.OpenHandCursor
            }
            TapHandler {
                onTapped: QuickTiles.toggleSize(tile.modelData)
            }

            Spring {
                id: corner
                spec: Motion.spatialFast
                target: tile.on ? Tokens.pill(tile.height) : Tokens.radiusTile
            }
            Rectangle {
                anchors.fill: parent
                radius: corner.value
                color: tile.on ? Colors.primaryContainer : Colors.surfaceContainerHigh
                border.width: tile.activeFocus || tile.held ? 2 : 0
                border.color: Colors.primary
                Rectangle {
                    anchors.fill: parent
                    radius: parent.radius
                    color: tile.on ? Colors.on.primaryContainer : Colors.on.surface
                    opacity: hover.hovered ? Tokens.stateHoverOpacity : 0
                }
            }
            Row {
                anchors.verticalCenter: parent.verticalCenter
                anchors.horizontalCenter: tile.large ? undefined : parent.horizontalCenter
                x: tile.large ? Tokens.tilePadding : 0
                width: tile.large ? tile.width - Tokens.tilePadding * 2 : implicitWidth
                spacing: Tokens.space3
                Icon {
                    anchors.verticalCenter: parent.verticalCenter
                    name: QuickTiles.icon(tile.modelData)
                    filled: tile.on
                    size: Tokens.iconLg
                    color: tile.on ? Colors.on.primaryContainer : Colors.on.surface
                }
                StyledText {
                    anchors.verticalCenter: parent.verticalCenter
                    visible: tile.large
                    width: parent.width - Tokens.iconLg - parent.spacing
                    style: "tileLabel"
                    elide: Text.ElideRight
                    color: tile.on ? Colors.on.primaryContainer : Colors.on.surface
                    text: QuickTiles.label(tile.modelData)
                }
            }

            // Remove badge, on the tile's top-left corner.
            Item {
                x: -Tokens.editOutlineGap
                y: -Tokens.editOutlineGap
                width: Tokens.editBadge
                height: Tokens.editBadge
                Accessible.role: Accessible.Button
                Accessible.name: I18n.tr("Remove %1", QuickTiles.label(tile.modelData))
                Rectangle {
                    anchors.fill: parent
                    radius: Tokens.pill(width)
                    color: badgeMouse.containsMouse ? Colors.surfaceContainerHighest : Colors.surfaceContainerHigh
                    border.width: Tokens.editOutline
                    border.color: Colors.primary
                }
                Icon {
                    anchors.centerIn: parent
                    name: "remove"
                    size: Tokens.editBadgeIcon
                    color: Colors.primary
                }
                MouseArea {
                    id: badgeMouse
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: QuickTiles.remove(tile.modelData)
                }
            }
        }
    }
}
