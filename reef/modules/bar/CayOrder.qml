import QtQuick
import qs.theme
import qs.services
import qs.components

// The bar's cays as chips, in bar order, grouped in three trays: the bar's zones (Left /
// Middle / Right along the bottom or top, Top / Middle / Bottom on a side): edit mode's Bar
// section and Settings → Bar & Island. Each chip shows the cay's icon and name. Drag a chip to a new place, into another tray
// to change its zone (the others make room as it moves; an empty tray takes it too), or move
// the focused one with the arrow keys; Delete (or its remove badge) takes it off the bar.
// A cay the bar has folded away for lack of room is dimmed with a warning. Changes apply live.
Item {
    id: root

    // The bar this edits runs down a side: the trays are named Top / Middle / Bottom.
    property bool vertical: false
    // The chips' fill: a step above whatever they sit on (the trays a step below them).
    property color chipColor: Colors.surfaceContainerHigh
    property color trayColor: Colors.surfaceContainerLow
    // The chip pointed at or focused, for a caption line elsewhere ("" for none).
    readonly property string hot: hovered !== "" ? hovered : focused
    property string hovered: ""
    property string focused: ""

    readonly property real gap: Tokens.space1
    readonly property real pad: Tokens.space1
    readonly property real zoneGap: Tokens.space2
    readonly property real cell: Tokens.editIslandButton
    readonly property real captionHeight: Tokens.space5
    readonly property var list: BarCays.list
    readonly property var zoneNames: vertical ? [I18n.tr("Top"), I18n.tr("Middle"), I18n.tr("Bottom")] : [I18n.tr("Left"), I18n.tr("Middle"), I18n.tr("Right")]

    property string dragging: ""
    property int dropIndex: -1
    // Chip widths as measured: { key: width }.
    property var widths: ({})
    function setWidth(id, w) {
        if (widths[id] === w)
            return;
        const o = Object.assign({}, widths);
        o[id] = w;
        widths = o;
    }
    function widthOf(id) {
        return id.startsWith("|") ? 0 : (widths[id] ?? cell);
    }

    // The zone dividers have their own keys ("|a", "|b") so they can be told apart.
    function keyed(l) {
        let n = 0;
        return l.map(id => id === "|" ? (n++ === 0 ? "|a" : "|b") : id);
    }
    function unkeyed(l) {
        return l.map(id => id.startsWith("|") ? "|" : id);
    }
    readonly property var keys: keyed(list)
    readonly property var preview: {
        const o = keys.slice();
        if (dragging === "" || dropIndex < 0)
            return o;
        o.splice(o.indexOf(dragging), 1);
        o.splice(Math.min(dropIndex, o.length), 0, dragging);
        return o;
    }

    // Lays a list out: each chip's x, each tray's span, the total. An empty tray keeps a
    // chip's width so there's somewhere to drop into it.
    function arrange(l) {
        const at = {}, trays = [];
        let x = 0, start = 0, count = 0;
        const close = () => {
            if (count === 0)
                x += cell;
            else
                x -= gap;
            x += pad;
            trays.push({ x: start, w: x - start });
        };
        x = pad;
        for (const k of l) {
            if (k.startsWith("|")) {
                close();
                at[k] = x;
                x += zoneGap;
                start = x;
                x += pad;
                count = 0;
                continue;
            }
            at[k] = x;
            x += widthOf(k) + gap;
            count++;
        }
        close();
        return { at: at, trays: trays, total: x };
    }
    readonly property var placed: arrange(preview)

    implicitWidth: placed.total
    implicitHeight: captionHeight + cell + pad * 2
    Accessible.role: Accessible.List
    Accessible.name: I18n.tr("Cays on the bar")

    function save(k) {
        BarCays.save(unkeyed(k));
    }
    function moveBy(id, step) {
        const o = keys.slice();
        const i = o.indexOf(id), j = Math.max(0, Math.min(o.length - 1, i + step));
        if (i === j)
            return;
        o.splice(i, 1);
        o.splice(j, 0, id);
        save(o);
    }
    function zoneName(id) {
        const z = BarCays.zoneOf(id);
        return ({ start: zoneNames[0], center: zoneNames[1], end: zoneNames[2] })[z] ?? "";
    }

    // ── the trays ───────────────────────────────────────────────
    Repeater {
        model: 3
        Item {
            id: tray
            required property int index
            readonly property var span: root.placed.trays[index] ?? { x: 0, w: 0 }
            Spring {
                id: trayX
                spec: Motion.spatialDefault
                target: tray.span.x
            }
            Spring {
                id: trayW
                spec: Motion.spatialDefault
                target: tray.span.w
            }
            x: trayX.value
            width: trayW.value
            height: root.height

            StyledText {
                x: Tokens.space2
                width: parent.width - x
                height: root.captionHeight
                verticalAlignment: Text.AlignVCenter
                style: "labelSm"
                color: Colors.on.surfaceVariant
                elide: Text.ElideRight
                text: root.zoneNames[tray.index]
            }
            Rectangle {
                y: root.captionHeight
                width: parent.width
                height: root.cell + root.pad * 2
                radius: Tokens.pill(height)
                color: root.trayColor
                border.width: 1
                border.color: Colors.outlineVariant
            }
        }
    }

    // ── the chips ───────────────────────────────────────────────
    Repeater {
        model: root.keys.filter(k => !k.startsWith("|"))

        Item {
            id: chip
            required property string modelData
            readonly property string kind: BarCays.kind(modelData)
            readonly property bool held: chipDrag.active
            readonly property bool folded: BarCays.isFolded(modelData)
            // Where the drag started and its offset (the others reflow under it).
            property real startX: 0
            property real dx: 0

            width: Math.ceil(Tokens.space3 + Tokens.iconSm + Tokens.space2 + Math.max(name.implicitWidth, role.visible ? role.implicitWidth : 0) + Tokens.space4)
            height: root.cell
            y: root.captionHeight + root.pad
            z: held ? 2 : 0
            onWidthChanged: root.setWidth(modelData, width)
            Component.onCompleted: root.setWidth(modelData, width)

            Spring {
                id: sx
                spec: Motion.spatialDefault
                target: root.placed.at[chip.modelData] ?? 0
            }
            x: held ? startX + dx : sx.value

            activeFocusOnTab: true
            onActiveFocusChanged: {
                if (activeFocus)
                    root.focused = modelData;
                else if (root.focused === modelData)
                    root.focused = "";
            }
            Accessible.role: Accessible.ListItem
            Accessible.name: I18n.tr("%1, %2 of the bar", BarCays.labels[kind], root.zoneName(modelData)) + (folded ? I18n.tr(", folded away: not enough room") : "")
            Keys.onLeftPressed: root.moveBy(modelData, -1)
            Keys.onRightPressed: root.moveBy(modelData, 1)
            Keys.onDeletePressed: BarCays.remove(modelData, BarCays.targetId)
            Keys.onPressed: event => {
                if (event.key === Qt.Key_Backspace) {
                    BarCays.remove(modelData, BarCays.targetId);
                    event.accepted = true;
                }
            }

            DragHandler {
                id: chipDrag
                target: null
                yAxis.enabled: false
                cursorShape: Qt.ClosedHandCursor
                onActiveTranslationChanged: {
                    if (!active)
                        return;
                    chip.dx = activeTranslation.x;
                    // The place among the others whose middle the chip's middle has passed
                    // (a tray's divider counts, so an empty tray takes it).
                    const centre = chip.startX + chip.dx + chip.width / 2;
                    const others = root.keys.filter(k => k !== chip.modelData);
                    const at = root.arrange(others).at;
                    let i = others.length;
                    for (let j = 0; j < others.length; j++) {
                        const k = others[j];
                        const w = k.startsWith("|") ? root.zoneGap : root.widthOf(k);
                        if (centre < at[k] + w / 2) {
                            i = j;
                            break;
                        }
                    }
                    root.dropIndex = i;
                }
                onActiveChanged: {
                    if (active) {
                        chip.startX = sx.value;
                        chip.dx = 0;
                        root.dragging = chip.modelData;
                        root.dropIndex = root.keys.indexOf(chip.modelData);
                    } else {
                        sx.restartFrom(chip.startX + chip.dx);
                        const o = root.preview;
                        root.dragging = "";
                        root.dropIndex = -1;
                        root.save(o);
                    }
                }
            }
            HoverHandler {
                cursorShape: Qt.OpenHandCursor
                onHoveredChanged: {
                    if (hovered)
                        root.hovered = chip.modelData;
                    else if (root.hovered === chip.modelData)
                        root.hovered = "";
                }
            }

            Rectangle {
                anchors.fill: parent
                radius: Tokens.pill(height)
                color: chip.held ? Colors.secondaryContainer : root.chipColor
                opacity: chip.folded && !chip.held ? Tokens.disabledOpacity : 1
                border.width: chip.activeFocus || chip.held ? 2 : chip.folded ? 1 : 0
                border.color: chip.folded && !chip.activeFocus && !chip.held ? Colors.error : Colors.primary
            }
            Icon {
                x: Tokens.space3
                anchors.verticalCenter: parent.verticalCenter
                name: chip.folded ? "warning" : BarCays.icons[chip.kind] ?? ""
                size: Tokens.iconSm
                color: chip.folded ? Colors.error : chip.held ? Colors.on.secondaryContainer : Colors.on.surface
            }
            Column {
                x: Tokens.space3 + Tokens.iconSm + Tokens.space2
                anchors.verticalCenter: parent.verticalCenter
                StyledText {
                    id: name
                    style: "chipLabel"
                    color: chip.held ? Colors.on.secondaryContainer : Colors.on.surface
                    text: BarCays.labels[chip.kind] ?? chip.kind
                }
                StyledText {
                    id: role
                    style: "labelSm"
                    color: chip.folded ? Colors.error : chip.held ? Colors.on.secondaryContainer : Colors.on.surfaceVariant
                    // Only a folded cay gets a second line.
                    visible: chip.folded
                    text: I18n.tr("Doesn't fit")
                }
            }
            // The remove badge.
            Rectangle {
                x: chip.width - width + Tokens.spaceHalf
                y: -Tokens.spaceHalf
                width: Tokens.iconXs
                height: width
                radius: Tokens.pill(width)
                color: badgeMouse.containsMouse ? Colors.errorContainer : Colors.surfaceContainerHighest
                border.width: 1
                border.color: Colors.outlineVariant
                Icon {
                    anchors.centerIn: parent
                    name: "remove"
                    size: Tokens.iconXs - Tokens.spaceHalf * 2
                    color: badgeMouse.containsMouse ? Colors.on.errorContainer : Colors.on.surface
                }
                MouseArea {
                    id: badgeMouse
                    anchors.fill: parent
                    anchors.margins: -Tokens.spaceHalf
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    Accessible.role: Accessible.Button
                    Accessible.name: I18n.tr("Remove %1", BarCays.labels[chip.kind] ?? "")
                    onClicked: BarCays.remove(chip.modelData, BarCays.targetId)
                }
            }
        }
    }
}
