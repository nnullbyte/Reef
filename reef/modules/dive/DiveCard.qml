import QtQuick
import QtQuick.Effects
import qs.theme
import qs.services
import qs.components

// A Dive card (SURFACES.md → Dive; apps/Dive): surface-container, radius-xl, shadow-menu,
// with a header (the tinted icon, the name, Pin and Hide) that drags it. It snaps to
// dive-grid and keeps clear of the other cards; its place is saved in Config as fractions
// of the screen. Arrow keys on the header move it too (Shift for one grid step).
//
// Pinned and Dive closed: the header folds away, the card stays at dive-pinned opacity
// without its shadow (the window lets the pointer through).
//
//   DiveCard { cardId: "music"; icon: "music_note"; title: "Music"; open: …; order: 3; MusicContent {} }
Item {
    id: root

    required property string cardId
    property string icon: ""
    property string title: ""
    property string tint: "primary"
    property int order: 0
    property bool open: false
    property real cardWidth: Tokens.diveCardWidth
    // Whether it stays after Dive closes when pinned (the Crosshair card leaves only the
    // crosshair behind).
    property bool keepsPinned: true
    default property alias content: body.data

    readonly property var settings: { Dive.cards; return Dive.card(cardId); }
    readonly property bool wanted: settings.on && (open || (settings.pinned && keepsPinned))
    readonly property bool pinnedView: !open && settings.pinned && keepsPinned
    // Shown: while it's wanted, after its turn in the stagger.
    property bool shown: false
    onWantedChanged: {
        if (wanted) {
            appear.restart();
        } else {
            appear.stop();
            shown = false;
        }
    }
    Component.onCompleted: if (wanted) appear.restart()
    // Turned on from the drawer: moved off any card it would cover.
    readonly property bool isOn: settings.on
    onIsOnChanged: if (isOn && open) Qt.callLater(() => { if (root.covers()) root.settle(root.homeX, root.homeY); })
    // Shown over another card (default places, a smaller screen): moved off it, in the
    // stagger's order, so the first ones stay put.
    onShownChanged: if (shown && open && covers()) settle(homeX, homeY)
    Timer {
        id: appear
        interval: Motion.stagger(root.order)
        onTriggered: root.shown = true
    }

    width: cardWidth
    height: column.implicitHeight + Tokens.space3 + Tokens.space4
    visible: fade.value > 0.01
    enabled: shown && open
    opacity: fade.value
    scale: pop.value
    transformOrigin: Item.Top
    z: dragging ? 2 : 1

    Spring {
        id: fade
        spec: root.open ? Motion.effectsSlow : Motion.effectsFast
        target: root.shown ? (root.pinnedView ? Tokens.divePinnedOpacity : 1) : 0
    }
    Spring {
        id: pop
        spec: root.shown ? Motion.spatialBouncy : Motion.spatialFast
        target: root.shown ? 1 : 0.9
    }

    // ── place ──
    readonly property real grid: Tokens.diveGrid
    function clampX(v) { return Math.max(grid, Math.min((parent?.width ?? width) - width - grid, v)); }
    // Below the Dive bar.
    readonly property real topLimit: Tokens.space4 + Tokens.diveBarHeight + Tokens.space3
    function clampY(v) { return Math.max(topLimit, Math.min((parent?.height ?? height) - height - grid, v)); }
    readonly property real homeX: clampX(settings.x * (parent?.width ?? 0))
    readonly property real homeY: clampY(settings.y * (parent?.height ?? 0))
    property bool dragging: false
    property real dragX: 0
    property real dragY: 0
    Spring {
        id: px
        spec: Motion.spatialFast
        target: root.dragging ? root.dragX : root.homeX
    }
    Spring {
        id: py
        spec: Motion.spatialFast
        target: root.dragging ? root.dragY : root.homeY
    }
    x: px.value
    y: py.value

    function covers() {
        const g = grid;
        if ((parent?.width ?? 0) < width)
            return false;
        return (parent?.children ?? []).some(c => c !== root && c.cardId !== undefined && c.wanted
            && homeX < c.homeX + c.width + g && homeX + width + g > c.homeX && homeY < c.homeY + c.height + g && homeY + height + g > c.homeY);
    }

    // Snapped to the grid, then moved to the nearest place (down or up the same column
    // first, then other columns) where it covers no other shown card, and saved.
    function settle(nx, ny) {
        const g = grid, W = parent?.width ?? 0, H = parent?.height ?? 0;
        if (W < width || H < height)
            return;          // not laid out yet
        nx = clampX(Math.round(nx / g) * g);
        ny = clampY(Math.round(ny / g) * g);
        const others = (parent?.children ?? []).filter(c => c !== root && c.cardId !== undefined && c.wanted);
        const hits = (x0, y0) => others.some(c => x0 < c.homeX + c.width + g && x0 + width + g > c.homeX && y0 < c.homeY + c.height + g && y0 + height + g > c.homeY);
        const maxY = H - height - g;
        const column = x0 => {
            for (let d = 0; d <= H; d += g) {
                if (ny + d <= maxY && !hits(x0, ny + d))
                    return ny + d;
                if (ny - d >= topLimit && !hits(x0, ny - d))
                    return ny - d;
            }
            return -1;
        };
        const xs = [nx];
        for (let d = width + g; d < W; d += width + g)
            xs.push(clampX(nx + d), clampX(nx - d));
        for (const x0 of xs) {
            const y0 = column(x0);
            if (y0 >= 0) {
                nx = x0;
                ny = y0;
                break;
            }
        }
        Dive.setCard(cardId, { x: nx / Math.max(1, W), y: ny / Math.max(1, H) });
    }

    RectangularShadow {
        anchors.fill: card
        radius: card.radius
        offset.x: Colors.shadowMenu.x
        offset.y: Colors.shadowMenu.y
        blur: Colors.shadowMenu.blur
        color: Colors.shadowMenu.color
        cached: true
        opacity: root.pinnedView ? 0 : 1
    }
    Rectangle {
        id: card
        anchors.fill: parent
        radius: Tokens.radiusXl
        color: Colors.surfaceContainer
    }
    // Clicks on the card don't reach the background (which closes Dive).
    MouseArea {
        anchors.fill: parent
        enabled: root.open
    }

    Spring {
        id: headerSpring
        spec: Motion.spatialFast
        target: root.pinnedView ? 0 : Tokens.cayButton
    }

    Column {
        id: column
        x: Tokens.space4
        y: Tokens.space3
        width: root.width - Tokens.space4 * 2
        spacing: Tokens.space3 * Math.min(1, headerSpring.value / Tokens.cayButton)

        // ── header: drags the card ──
        Item {
            id: header
            width: parent.width
            height: headerSpring.value
            clip: true
            opacity: Math.min(1, headerSpring.value / Tokens.cayButton)
            visible: height > 0.5

            activeFocusOnTab: root.open
            Accessible.role: Accessible.Grouping
            Accessible.name: I18n.tr("%1 card. Arrow keys move it.", root.title)
            Keys.onPressed: event => {
                const step = root.grid * ((event.modifiers & Qt.ShiftModifier) ? 1 : 4);
                const d = { [Qt.Key_Left]: [-step, 0], [Qt.Key_Right]: [step, 0], [Qt.Key_Up]: [0, -step], [Qt.Key_Down]: [0, step] }[event.key];
                if (!d)
                    return;
                root.settle(root.homeX + d[0], root.homeY + d[1]);
                event.accepted = true;
            }
            Rectangle {
                anchors.fill: parent
                anchors.margins: -Tokens.spaceHalf
                radius: Tokens.radiusMd
                color: "transparent"
                border.width: header.activeFocus ? 2 : 0
                border.color: Colors.primary
            }

            MouseArea {
                anchors.fill: parent
                cursorShape: root.dragging ? Qt.ClosedHandCursor : Qt.OpenHandCursor
                property point grab
                onPressed: mouse => {
                    grab = Qt.point(mouse.x + header.x + column.x, mouse.y + header.y + column.y);
                    root.dragX = root.x;
                    root.dragY = root.y;
                    root.dragging = true;
                }
                onPositionChanged: mouse => {
                    if (!root.dragging)
                        return;
                    const p = mapToItem(root.parent, mouse.x, mouse.y);
                    root.dragX = p.x - grab.x;
                    root.dragY = p.y - grab.y;
                }
                onReleased: {
                    root.settle(root.dragX, root.dragY);
                    root.dragging = false;
                }
                onCanceled: root.dragging = false
            }

            Row {
                anchors.verticalCenter: parent.verticalCenter
                spacing: Tokens.space2_5
                Rectangle {
                    width: Tokens.cayButton
                    height: Tokens.cayButton
                    radius: Tokens.pill(width)
                    color: root.tint === "tertiary" ? Colors.tertiaryContainer : root.tint === "secondary" ? Colors.secondaryContainer : Colors.primaryContainer
                    Icon {
                        anchors.centerIn: parent
                        name: root.icon
                        size: Tokens.iconSm
                        color: root.tint === "tertiary" ? Colors.on.tertiaryContainer : root.tint === "secondary" ? Colors.on.secondaryContainer : Colors.on.primaryContainer
                    }
                }
                StyledText {
                    anchors.verticalCenter: parent.verticalCenter
                    style: "titleMdEmphasized"
                    text: root.title
                }
            }
            Row {
                anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter
                spacing: Tokens.space1
                CayButton {
                    icon: "push_pin"
                    label: root.settings.pinned ? I18n.tr("Unpin %1", root.title) : I18n.tr("Pin %1", root.title)
                    selected: root.settings.pinned
                    selectedColor: Colors.primary
                    selectedContentColor: Colors.on.primary
                    iconSize: Tokens.iconSm
                    onClicked: Dive.togglePin(root.cardId)
                }
                CayButton {
                    icon: "close"
                    label: I18n.tr("Hide %1", root.title)
                    iconSize: Tokens.iconSm
                    onClicked: Dive.setCard(root.cardId, { on: false, pinned: false })
                }
            }
        }

        Column {
            id: body
            width: parent.width
            spacing: Tokens.space3
        }
    }
}
