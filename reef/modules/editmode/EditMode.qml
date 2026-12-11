import QtQuick
import QtQuick.Effects
import Qt.labs.folderlistmodel
import Quickshell
import Quickshell.Wayland
import Quickshell.Widgets
import qs.theme
import qs.services
import qs.components
import qs.modules
import qs.modules.bar

// Edit mode (SURFACES.md → Edit mode). A row of separate islands in the bar's place, one
// per section (Home widgets, Control center, Bar, Wallpaper) plus Settings and Done. The bar
// slides off its edge to make room, and comes back while the bar or the wallpaper is edited.
// Each island keeps its own size: hovering one grows it to show its name, and opening a
// section grows only that island into the section while the others slide aside.
//   - Home widgets: a tile per widget. Hovering one grows it up out of the island into a
//     card above it with its size, its main option and Add (+); Add puts the widget on the
//     desktop under the pointer, riding on it until a click puts it down (Desktop.qml). A
//     widget selected on the desktop shows its settings in a card above the island.
//   - Control center: the control center opens in its edit state and the islands move to
//     the bottom-left, out of its way.
//   - Bar: a toggle per bar setting (hovering one shows its name and a check when on) and
//     Reorder, which turns the whole Bar island into the cay order.
//   - Wallpaper: the wallpaper switcher, a strip of pictures from the wallpaper's folder
//     with the selected one's name; arrows and the wheel step through them. Pictures run
//     under the island's sides and blur out there while there's more strip beyond.
// Editing the bar or the wallpaper with the bar along the bottom, the islands fly to the top
// and the Island steps aside to the top-left (PanelState.editAtTop). Escape steps back (a
// carried widget, a widget's card, the cay order, the section), then leaves; so do Done,
// the Island's Done and Super+Shift+E. Left/Right go through the islands and what's open
// in them, Up into what's above (the strip, a widget's card) and Down back.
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
    exclusionMode: ExclusionMode.Ignore
    color: "transparent"
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.namespace: "reef-editmode"

    readonly property string screenName: (modelData?.name ?? "")
    readonly property bool open: PanelState.panel === "editMode" && PanelState.screenName === screenName
    readonly property string section: open ? PanelState.editSection : ""
    readonly property var monitor: Config.monitor(screenName)
    readonly property string barEdge: monitor.barPosition
    readonly property real barZone: monitor.showBar ? PanelState.barZone : 0
    // The control center opens from the left beside a right-edge bar (ControlCenter.qml).
    readonly property bool ccFromLeft: monitor.showBar && barEdge === "right"
    // Where the desktop starts on the screen (beside a left bar): Home's coordinates.
    readonly property real desktopX: PanelState.barReserve(screenName, "left")
    readonly property real desktopY: PanelState.barReserve(screenName, "top")

    // Bar section: its island is the cay order.
    property bool ordering: false
    onSectionChanged: {
        if (section !== "bar")
            ordering = false;
        hoverKind = "";
        if (section === "wallpaper") {
            syncWallpaper();
            focusStrip.restart();
        }
    }

    // ── where the islands sit ───────────────────────────────────
    readonly property bool atTop: PanelState.editAtTop(screenName)
    readonly property real gap: Tokens.space2
    readonly property real pad: (Tokens.editIslandHeight - Tokens.editIslandButton) / 2
    // Room the Island takes at the top-left while the islands are at the top.
    readonly property real islandAside: Tokens.space4 + Tokens.islandEditingWidth + Tokens.space4
    readonly property var islands: [homeIsland, controlCenterIsland, barIsland, wallpaperIsland, settingsIsland, doneIsland]
    readonly property real totalWidth: homeIsland.width + controlCenterIsland.width + barIsland.width
        + wallpaperIsland.width + settingsIsland.width + doneIsland.width + gap * 5
    // Centered on the screen; at the bottom corner away from the control center; centered
    // in what a side bar leaves; clear of the Island at the top-left.
    readonly property bool besideBar: (section === "bar" || section === "wallpaper") && (barEdge === "left" || barEdge === "right")
    readonly property real centerX: section === "controlCenter" ? (ccFromLeft ? width - Tokens.space4 - totalWidth / 2 : Tokens.space4 + totalWidth / 2)
        : atTop ? Math.max(width / 2, islandAside + totalWidth / 2)
        : besideBar ? (barEdge === "left" ? (barZone + width) / 2 : (width - barZone) / 2) : width / 2
    function islandX(index) {
        let x = centerSpring.value - totalWidth / 2;
        for (let i = 0; i < index; i++)
            x += islands[i].width + gap;
        return x;
    }
    function islandY(h, hidden) {
        const bottom = height - Tokens.space2 - h;
        return bottom + (Tokens.space2 - bottom) * toTop.value + (atTop ? -hidden : hidden);
    }

    Spring {
        id: fade
        spec: Motion.effectsDefault
        target: root.open ? 1 : 0
    }
    Spring {
        id: toTop
        spec: Motion.spatialSlow
        target: root.atTop ? 1 : 0
    }
    Spring {
        id: centerSpring
        spec: Motion.spatialDefault
        target: root.centerX
    }
    visible: open || fade.value > 0.01

    // ── keyboard ────────────────────────────────────────────────
    // The control center takes the keyboard while its tiles are edited beside the islands.
    WlrLayershell.keyboardFocus: open && section !== "controlCenter" ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None
    onOpenChanged: {
        if (open) {
            focusFirst.restart();
            if (Home.selected(screenName) !== null)
                PanelState.editSection = "home";
        } else {
            hoverKind = "";
        }
    }
    // The keyboard starts on the window itself (nothing lit); Tab goes to the first island.
    Timer {
        id: focusFirst
        interval: 1
        onTriggered: keys.forceActiveFocus()
    }
    Item {
        id: keys
        focus: true
        // The first arrow goes to the islands (Left from the end of the row).
        Keys.onLeftPressed: doneIsland.forceActiveFocus()
        Keys.onRightPressed: homeIsland.forceActiveFocus()
        Keys.onUpPressed: homeIsland.forceActiveFocus()
        Keys.onDownPressed: homeIsland.forceActiveFocus()
    }

    // ── arrow keys ──────────────────────────────────────────────
    // Left/Right go through the islands and what's open in them (Tab's order, the row's
    // order on screen); Up goes into what's above (the wallpaper strip, a widget's card)
    // and Down comes back. Enter or Space uses what has the keyboard.
    function within(item, area) {
        for (let p = item; p; p = p.parent)
            if (p === area)
                return true;
        return false;
    }
    function islandOf(item) {
        for (let p = item; p; p = p.parent)
            if (islands.indexOf(p) >= 0)
                return p;
        return null;
    }
    function usable(item) {
        return item.visible && item.enabled && item.opacity > 0.01;
    }
    function stepFocus(from, forward) {
        let it = from;
        for (let i = 0; i < 400; i++) {
            it = it.nextItemInFocusChain(forward);
            if (!it || it === from)
                return;
            if (islandOf(it) && usable(it)) {
                it.forceActiveFocus();
                return;
            }
        }
    }
    function focusFirstIn(area) {
        let it = area;
        for (let i = 0; i < 400; i++) {
            it = it.nextItemInFocusChain(true);
            if (!it || (i > 0 && it === area))
                return false;
            if (it !== area && within(it, area) && usable(it)) {
                it.forceActiveFocus();
                return true;
            }
        }
        return false;
    }
    function focusUp(from) {
        if (section === "wallpaper" && islandOf(from) === wallpaperIsland && strip)
            strip.forceActiveFocus();
        else if (hoverKind !== "")
            focusFirstIn(hoverCard);
        else if (selectedCard.showing)
            focusFirstIn(selectedCard);
    }
    Shortcut {
        sequence: "Escape"
        enabled: root.open
        onActivated: root.back()
    }
    function back() {
        if (Home.carryScreen === screenName && Home.carryId !== "")
            Home.cancelCarry();
        else if (hoverKind !== "")
            hoverKind = "";
        else if (ordering)
            ordering = false;
        else if (PanelState.editSection !== "")
            PanelState.editSection = "";
        else
            PanelState.closeAll();
    }

    // A widget selected on the desktop opens the Home widgets section with its settings.
    Connections {
        target: Home
        function onSelectedIdChanged() {
            if (root.open && Home.selectedScreen === root.screenName && Home.selectedId !== "")
                PanelState.editSection = "home";
        }
    }

    // ── input and blur ──────────────────────────────────────────
    mask: Region {
        Region { item: homeIsland }
        Region { item: controlCenterIsland }
        Region { item: barIsland }
        Region { item: wallpaperIsland }
        Region { item: settingsIsland }
        Region { item: doneIsland }
        Region { item: hoverMask }
        Region { item: selectedMask }
    }
    // An empty item anchors the region: with every part below off (solid, or fading) the
    // region would otherwise be empty, which the compositor takes as the whole surface.
    Item { id: noBlur }
    BackgroundEffect.blurRegion: Region {
        Region { item: noBlur }
        FrostRegion {
            bounds: Qt.rect(0, 0, root.width, root.height)
            area: Qt.rect(homeIsland.x, homeIsland.y, homeIsland.width, homeIsland.height)
            cornerRadius: homeIsland.radius
            shown: fade.value > 0.5
        }
        FrostRegion {
            bounds: Qt.rect(0, 0, root.width, root.height)
            area: Qt.rect(controlCenterIsland.x, controlCenterIsland.y, controlCenterIsland.width, controlCenterIsland.height)
            cornerRadius: controlCenterIsland.radius
            shown: fade.value > 0.5
        }
        FrostRegion {
            bounds: Qt.rect(0, 0, root.width, root.height)
            area: Qt.rect(barIsland.x, barIsland.y, barIsland.width, barIsland.height)
            cornerRadius: barIsland.radius
            shown: fade.value > 0.5
        }
        FrostRegion {
            bounds: Qt.rect(0, 0, root.width, root.height)
            area: Qt.rect(wallpaperIsland.x, wallpaperIsland.y, wallpaperIsland.width, wallpaperIsland.height)
            cornerRadius: wallpaperIsland.radius
            shown: fade.value > 0.5
        }
        FrostRegion {
            bounds: Qt.rect(0, 0, root.width, root.height)
            area: Qt.rect(settingsIsland.x, settingsIsland.y, settingsIsland.width, settingsIsland.height)
            cornerRadius: settingsIsland.radius
            shown: fade.value > 0.5
        }
        FrostRegion {
            bounds: Qt.rect(0, 0, root.width, root.height)
            area: Qt.rect(doneIsland.x, doneIsland.y, doneIsland.width, doneIsland.height)
            cornerRadius: doneIsland.radius
            shown: fade.value > 0.5
        }
        FrostRegion {
            bounds: Qt.rect(0, 0, root.width, root.height)
            area: Qt.rect(selectedCard.x, selectedCard.y, selectedCard.width, selectedCard.height)
            cornerRadius: Tokens.radiusXl
            shown: selectedCard.visible && selectedCard.opacity > 0.5
        }
    }

    // ── the islands ─────────────────────────────────────────────
    readonly property string settingsPage: ({ home: "widgets", bar: "bar", wallpaper: "look" })[section] ?? ""

    EditIsland {
        id: homeIsland
        index: 0
        key: "home"
        icon: "widgets"
        label: "Home widgets"
        body: homeBody
    }
    EditIsland {
        id: controlCenterIsland
        index: 1
        key: "controlCenter"
        icon: "tune"
        label: "Control center"
    }
    EditIsland {
        id: barIsland
        index: 2
        key: "bar"
        icon: ({ bottom: "bottom_panel_open", top: "top_panel_open", left: "left_panel_open", right: "right_panel_open" })[root.barEdge] ?? "bottom_panel_open"
        label: "Bar"
        body: barBody
        // Editing the cays: the zones and the cays to add stack above the island's name.
        stacked: root.ordering
    }
    EditIsland {
        id: wallpaperIsland
        index: 3
        key: "wallpaper"
        icon: "wallpaper"
        label: "Wallpaper"
        // Open, its name is the selected picture's.
        openLabel: root.wallpaperName !== "" ? root.wallpaperName : "Wallpaper"
        body: wallpaperBody
        stacked: true
    }
    EditIsland {
        id: settingsIsland
        index: 4
        icon: "settings"
        label: "Settings"
        onActivated: {
            const page = root.settingsPage;
            PanelState.closeAll();
            Actions.openSettings(page);
        }
    }
    EditIsland {
        id: doneIsland
        index: 5
        icon: "check"
        label: "Done"
        accent: true
        onActivated: PanelState.closeAll()
    }

    // One island: round, holding its button. Hovered (or focused) it grows to show its name.
    // A section's island, opened, grows into the section: its name, a divider and the
    // section's content beside it, or (stacked, the wallpaper) the content above its name.
    // It rises out of its edge as edit mode opens, a stagger step after the one before it.
    component EditIsland: Item {
        id: isl

        property int index: 0
        property string key: ""
        property string icon: ""
        property string label: ""
        property string openLabel: label
        property Component body: null
        property bool stacked: false
        property bool accent: false
        signal activated

        readonly property bool active: key !== "" && root.section === key
        readonly property bool hot: headerMouse.containsMouse || activeFocus
        readonly property bool named: active || hot
        readonly property Item content: bodyLoader.item
        readonly property real radius: Math.min(cornerSpring.value, height / 2)

        readonly property real headerWidth: Tokens.editIslandButton + (named ? nameText.implicitWidth + Tokens.space3 : 0)
        readonly property real bodyWidth: !active || !content ? 0
            : stacked ? content.implicitWidth
            : Tokens.space2 + Tokens.editOutline + Tokens.space2 + content.implicitWidth + Tokens.spaceHalf
        readonly property real bodyHeight: active && content && stacked ? content.implicitHeight + root.pad : 0

        Spring {
            id: widthSpring
            spec: Motion.spatialDefault
            target: (isl.stacked ? Math.max(isl.headerWidth, isl.bodyWidth) : isl.headerWidth + isl.bodyWidth) + root.pad * 2
        }
        Spring {
            id: heightSpring
            spec: Motion.spatialDefault
            target: Tokens.editIslandButton + isl.bodyHeight + root.pad * 2
        }
        Spring {
            id: cornerSpring
            spec: Motion.spatialDefault
            target: headerMouse.pressed ? Tokens.radiusMd : isl.stacked && isl.active ? Tokens.radiusXl : Tokens.editIslandHeight / 2
        }
        Spring {
            id: appear
            spec: Motion.spatialDefault
            target: 0
        }
        Timer {
            interval: Math.max(1, Motion.stagger(isl.index))
            running: root.open
            onTriggered: appear.target = 1
        }
        Connections {
            target: root
            function onOpenChanged() {
                if (!root.open)
                    appear.target = 0;
            }
        }

        width: widthSpring.value
        height: heightSpring.value
        x: root.islandX(index)
        y: root.islandY(height, (1 - appear.value) * (height + Tokens.space6))
        opacity: fade.value

        activeFocusOnTab: true
        Accessible.role: Accessible.Button
        Accessible.name: key !== "" ? (active ? openLabel + ", open" : label) : label
        Keys.onReturnPressed: toggle()
        Keys.onEnterPressed: toggle()
        Keys.onSpacePressed: toggle()
        // Arrows from the island or anything in it that doesn't take them itself.
        Keys.onLeftPressed: root.stepFocus(isl.Window.activeFocusItem ?? isl, false)
        Keys.onRightPressed: root.stepFocus(isl.Window.activeFocusItem ?? isl, true)
        Keys.onUpPressed: root.focusUp(isl.Window.activeFocusItem ?? isl)
        Keys.onDownPressed: {}
        function toggle() {
            if (key === "")
                activated();
            else
                PanelState.editSection = active ? "" : key;
        }

        RectangularShadow {
            anchors.fill: parent
            radius: isl.radius
            offset.x: Colors.shadowFloat.x
            offset.y: Colors.shadowFloat.y
            blur: Colors.shadowFloat.blur
            color: Colors.shadowFloat.color
            cached: true
            visible: !Colors.frosted
        }
        ColorSpring {
            id: islandColor
            spec: Motion.effectsFast
            target: isl.accent && isl.hot ? Colors.primaryContainer
                : isl.hot && !isl.active ? Colors.surfaceContainerHigh
                : Colors.surfaceContainer
        }
        Rectangle {
            anchors.fill: parent
            radius: isl.radius
            color: isl.accent && isl.hot ? islandColor.value : Colors.chrome(islandColor.value)
            border.width: isl.activeFocus ? 2 : Colors.frosted ? 1 : 0
            border.color: isl.activeFocus ? Colors.primary : Colors.frostEdge
        }

        // Its content is clipped to its round shape (the wallpapers run under its sides).
        ClippingRectangle {
            anchors.fill: parent
            radius: isl.radius
            color: "transparent"

            // Its icon and name (along the bottom when stacked).
            Item {
                id: header
                x: root.pad
                y: isl.height - root.pad - Tokens.editIslandButton
                width: isl.headerWidth
                height: Tokens.editIslandButton

                Icon {
                    x: (Tokens.editIslandButton - width) / 2
                    anchors.verticalCenter: parent.verticalCenter
                    name: isl.icon
                    filled: isl.active
                    size: Tokens.iconMd
                    color: isl.active || isl.accent ? Colors.primary : isl.hot ? Colors.on.surface : Colors.on.surfaceVariant
                }
                StyledText {
                    id: nameText
                    x: Tokens.editIslandButton - Tokens.spaceHalf
                    anchors.verticalCenter: parent.verticalCenter
                    style: "tileLabel"
                    color: Colors.on.surface
                    text: isl.active ? isl.openLabel : isl.label
                    opacity: nameFade.value
                    visible: opacity > 0.01
                    Spring {
                        id: nameFade
                        spec: Motion.effectsFast
                        target: isl.named ? 1 : 0
                    }
                }
                MouseArea {
                    id: headerMouse
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: isl.toggle()
                }
            }

            // The divider between the name and the section.
            Rectangle {
                visible: !isl.stacked && bodyFade.value > 0.01
                opacity: bodyFade.value
                x: root.pad + isl.headerWidth + Tokens.space2
                anchors.verticalCenter: parent.verticalCenter
                width: Tokens.editOutline
                height: Tokens.iconSm
                radius: width / 2
                color: Colors.outlineVariant
            }

            // The section itself, built while it shows.
            Spring {
                id: bodyFade
                spec: Motion.effectsDefault
                target: isl.active && isl.content ? 1 : 0
            }
            Loader {
                id: bodyLoader
                x: isl.stacked ? root.pad : root.pad + isl.headerWidth + Tokens.space2 * 2 + Tokens.editOutline
                y: isl.stacked ? root.pad : root.pad + (Tokens.editIslandButton - height) / 2
                active: isl.body !== null && (isl.active || bodyFade.value > 0.01)
                sourceComponent: isl.body
                opacity: bodyFade.value
            }
        }
    }

    // ── Home widgets ────────────────────────────────────────────
    // The widget whose tile is hovered (its card grows out of the island above it).
    property string hoverKind: ""
    property Item hoverTile: null
    function hoverOn(tile) {
        hoverClose.stop();
        hoverTile = tile;
        hoverKind = tile.kind;
    }
    function hoverOff() {
        hoverClose.restart();
    }
    Timer {
        id: hoverClose
        interval: Tokens.menuCloseDelay
        onTriggered: {
            // Not while the pointer or the keyboard is on the tile or in its card.
            const focused = keys.Window.activeFocusItem;
            if (!cardHover.hovered && !(root.hoverTile?.hovered ?? false)
                    && !(root.hoverTile && focused === root.hoverTile) && !root.within(focused, hoverCard))
                root.hoverKind = "";
        }
    }
    // Adds the widget under the pointer (screen coordinates), riding on it until a click.
    function addCarried(kind, size, option, at) {
        const id = Home.addCarried(screenName, kind, size, Qt.point(at.x - desktopX, at.y - desktopY));
        if (option)
            Home.setOption(screenName, id, option.key, option.value);
        hoverKind = "";
    }
    // From the keyboard: near the top-left, selected.
    function addPlaced(kind) {
        Home.select(screenName, Home.place(screenName, kind));
        hoverKind = "";
    }

    Component {
        id: homeBody
        Row {
            spacing: Tokens.space1
            Repeater {
                model: Home.kinds
                WidgetTile {
                    required property string modelData
                    kind: modelData
                }
            }
        }
    }

    component WidgetTile: Item {
        id: tile
        property string kind
        readonly property bool hovered: tileMouse.containsMouse
        readonly property bool open: root.hoverKind === kind && root.hoverTile === tile
        width: Tokens.editIslandButton
        height: Tokens.editIslandButton

        activeFocusOnTab: true
        Accessible.role: Accessible.Button
        Accessible.name: "Add " + Home.labels[kind] + " widget"
        Keys.onReturnPressed: root.addPlaced(kind)
        Keys.onEnterPressed: root.addPlaced(kind)
        Keys.onSpacePressed: root.addPlaced(kind)
        onActiveFocusChanged: activeFocus ? root.hoverOn(tile) : root.hoverOff()

        ColorSpring {
            id: tileColor
            spec: Motion.effectsFast
            target: tile.open || tile.hovered ? Colors.primaryContainer : Colors.surfaceContainerHighest
        }
        Spring {
            id: tileCorner
            spec: Motion.spatialFast
            target: tileMouse.pressed ? Tokens.radiusSm : tile.open || tile.hovered ? tile.height / 2 : Tokens.radiusMd
        }
        Rectangle {
            anchors.fill: parent
            radius: tileCorner.value
            color: tileColor.value
            border.width: tile.activeFocus ? 2 : 0
            border.color: Colors.primary
        }
        Icon {
            anchors.centerIn: parent
            name: Home.icons[tile.kind] ?? "widgets"
            filled: tile.open
            size: Tokens.iconMd
            color: tile.open || tile.hovered ? Colors.on.primaryContainer : Colors.on.surfaceVariant
        }
        MouseArea {
            id: tileMouse
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onContainsMouseChanged: containsMouse ? root.hoverOn(tile) : root.hoverOff()
            onClicked: mouse => {
                const p = mapToItem(null, mouse.x, mouse.y);
                root.addCarried(tile.kind, hoverCard.size, hoverCard.chosenOption, p);
            }
        }
    }

    // The hovered tile's card: it grows out of the tile, up and wide, to sit above the Home
    // widgets island (never over it), with the widget's size, its main option, and its icon,
    // name and Add. Leaving it and the tile folds it back into the tile.
    Item {
        id: hoverCard
        // Down goes back to its tile.
        Keys.onDownPressed: (root.hoverTile ?? homeIsland).forceActiveFocus()

        property string kind: ""
        property string size: "medium"
        property var optionValue: undefined
        readonly property var spec: (Home.optionSpecs[kind] ?? []).find(o => o.type === "choice") ?? null
        readonly property var chosenOption: spec && optionValue !== undefined && optionValue !== spec.default ? { key: spec.key, value: optionValue } : null

        Connections {
            target: root
            function onHoverKindChanged() {
                if (root.hoverKind !== "" && root.hoverKind !== hoverCard.kind) {
                    hoverCard.kind = root.hoverKind;
                    hoverCard.size = "medium";
                    hoverCard.optionValue = undefined;
                }
            }
        }

        // 0: folded into the tile; 1: the card.
        Spring {
            id: cardOpen
            spec: Motion.spatialDefault
            target: root.hoverKind !== "" ? 1 : 0
        }
        readonly property real t: Math.max(0, cardOpen.value)
        Spring {
            id: cardContent
            spec: Motion.effectsDefault
            target: root.hoverKind !== "" && cardOpen.value > 0.6 ? 1 : 0
        }

        // The tile's place on the screen (it moves with its island).
        readonly property rect from: {
            const t = root.hoverTile;
            void (homeIsland.x + homeIsland.y + homeIsland.width + (t?.x ?? 0));
            if (!t)
                return Qt.rect(0, 0, 0, 0);
            const p = t.mapToItem(null, 0, 0);
            return Qt.rect(p.x, p.y, t.width, t.height);
        }
        readonly property real cardWidth: Tokens.editHoverWidth
        readonly property real cardHeight: cardColumn.implicitHeight + Tokens.space3 * 2
        readonly property real toX: Math.max(Tokens.space2, Math.min(root.width - cardWidth - Tokens.space2, from.x + from.width / 2 - cardWidth / 2))
        readonly property real toY: root.atTop ? homeIsland.y + homeIsland.height + root.gap : homeIsland.y - root.gap - cardHeight

        x: from.x + (toX - from.x) * t
        y: from.y + (toY - from.y) * t
        width: from.width + (cardWidth - from.width) * t
        height: from.height + (cardHeight - from.height) * t
        readonly property real radius: Tokens.radiusMd + (Tokens.radiusXl - Tokens.radiusMd) * Math.min(1, t)
        visible: cardOpen.value > 0.02 && root.hoverTile !== null
        opacity: fade.value

        RectangularShadow {
            anchors.fill: parent
            radius: hoverCard.radius
            offset.x: Colors.shadowMenu.x
            offset.y: Colors.shadowMenu.y
            blur: Colors.shadowMenu.blur
            color: Colors.shadowMenu.color
            opacity: hoverCard.t
            cached: true
        }
        // Solid: while it grows it lies over its island.
        Rectangle {
            anchors.fill: parent
            radius: hoverCard.radius
            color: Colors.surfaceContainerHigh
        }
        HoverHandler {
            id: cardHover
            onHoveredChanged: hovered ? hoverClose.stop() : root.hoverOff()
        }

        Item {
            anchors.fill: parent
            clip: true

            Column {
                id: cardColumn
                x: Tokens.space3
                y: Tokens.space3
                width: hoverCard.cardWidth - Tokens.space3 * 2
                spacing: Tokens.space2
                opacity: cardContent.value
                enabled: root.hoverKind !== ""

                // Its icon and name, and Add.
                Item {
                    width: parent.width
                    height: Tokens.editIslandButton
                    Icon {
                        id: cardIcon
                        x: Tokens.space1
                        anchors.verticalCenter: parent.verticalCenter
                        name: Home.icons[hoverCard.kind] ?? "widgets"
                        filled: true
                        size: Tokens.iconMd
                        color: Colors.primary
                    }
                    StyledText {
                        x: cardIcon.x + cardIcon.width + Tokens.space2
                        anchors.verticalCenter: parent.verticalCenter
                        width: parent.width - x - Tokens.editIslandButton - Tokens.space1
                        style: "tileLabel"
                        elide: Text.ElideRight
                        text: Home.labels[hoverCard.kind] ?? ""
                    }
                    CayButton {
                        anchors.right: parent.right
                        anchors.verticalCenter: parent.verticalCenter
                        size: Tokens.editIslandButton
                        icon: "add"
                        label: "Add " + (Home.labels[hoverCard.kind] ?? "widget")
                        selected: true
                        selectedColor: Colors.primary
                        selectedContentColor: Colors.on.primary
                        onClicked: {
                            const p = mapToItem(null, width / 2, height / 2);
                            root.addCarried(hoverCard.kind, hoverCard.size, hoverCard.chosenOption, p);
                        }
                    }
                }
                SegmentedButtons {
                    width: parent.width
                    label: "Size"
                    options: Home.sizes.map(v => ({ value: v, label: Home.sizeLabels[v] }))
                    current: hoverCard.size
                    onSelected: v => hoverCard.size = v
                }
                SegmentedButtons {
                    visible: hoverCard.spec !== null
                    width: parent.width
                    label: hoverCard.spec?.label ?? ""
                    options: hoverCard.spec?.choices ?? []
                    current: String(hoverCard.optionValue ?? hoverCard.spec?.default ?? "")
                    onSelected: v => hoverCard.optionValue = v
                }
            }
        }
    }
    Item {
        id: hoverMask
        x: hoverCard.x
        y: hoverCard.y
        width: hoverCard.visible ? hoverCard.width : 0
        height: hoverCard.visible ? hoverCard.height : 0
    }

    // The widget selected on the desktop: its size and options, in a card above its island.
    Item {
        id: selectedCard
        Keys.onDownPressed: homeIsland.forceActiveFocus()
        readonly property var entry: root.section === "home" && Home.carryId === "" ? Home.selected(root.screenName) : null
        readonly property var opts: Home.optionsOf(entry)
        property var shown: null
        onEntryChanged: if (entry) shown = entry
        readonly property bool showing: entry !== null && root.hoverKind === ""

        Spring {
            id: selOpen
            spec: Motion.spatialDefault
            target: selectedCard.showing ? 1 : 0
        }
        Spring {
            id: selFade
            spec: Motion.effectsDefault
            target: selectedCard.showing ? 1 : 0
        }
        Spring {
            id: selHeight
            spec: Motion.spatialDefault
            target: selColumn.implicitHeight + Tokens.space4 * 2
        }
        width: Tokens.editPanelWidth
        height: selHeight.value
        x: Math.max(Tokens.space2, Math.min(root.width - width - Tokens.space2, homeIsland.x + homeIsland.width / 2 - width / 2))
        y: root.atTop ? homeIsland.y + homeIsland.height + root.gap : homeIsland.y - root.gap - height
        scale: Motion.reduceMotion ? 1 : 0.9 + 0.1 * selOpen.value
        transformOrigin: root.atTop ? Item.Top : Item.Bottom
        opacity: selFade.value * fade.value
        visible: opacity > 0.01 && shown !== null
        enabled: showing

        Accessible.role: Accessible.Pane
        Accessible.name: (Home.labels[shown?.kind] ?? "Widget") + " settings"

        RectangularShadow {
            anchors.fill: parent
            radius: Tokens.radiusXl
            offset.x: Colors.shadowMenu.x
            offset.y: Colors.shadowMenu.y
            blur: Colors.shadowMenu.blur
            color: Colors.shadowMenu.color
            cached: true
            visible: !Colors.frosted
        }
        Rectangle {
            anchors.fill: parent
            radius: Tokens.radiusXl
            color: Colors.chrome(Colors.surfaceContainer)
            border.width: Colors.frosted ? 1 : 0
            border.color: Colors.frostEdge
        }
        Item {
            anchors.fill: parent
            clip: true
            Column {
                id: selColumn
                x: Tokens.space4
                y: Tokens.space4
                width: parent.width - Tokens.space4 * 2
                spacing: Tokens.space2_5

                Item {
                    width: parent.width
                    height: Tokens.chipHeight
                    Icon {
                        id: selIcon
                        anchors.verticalCenter: parent.verticalCenter
                        name: Home.icons[selectedCard.shown?.kind] ?? "widgets"
                        filled: true
                        size: Tokens.iconMd
                        color: Colors.primary
                    }
                    StyledText {
                        x: selIcon.width + Tokens.space2
                        anchors.verticalCenter: parent.verticalCenter
                        style: "cardTitle"
                        text: Home.labels[selectedCard.shown?.kind] ?? ""
                    }
                    Row {
                        anchors.right: parent.right
                        anchors.verticalCenter: parent.verticalCenter
                        spacing: Tokens.space1
                        Chip {
                            text: "Remove"
                            onClicked: Home.remove(root.screenName, selectedCard.shown.id)
                        }
                        Chip {
                            tone: "accent"
                            text: "Close"
                            onClicked: Home.select("", "")
                        }
                    }
                }

                SegmentedButtons {
                    width: parent.width
                    label: "Size"
                    options: Home.sizes.map(v => ({ value: v, label: Home.sizeLabels[v] }))
                    current: selectedCard.shown?.size ?? "medium"
                    onSelected: v => Home.setSize(root.screenName, selectedCard.shown.id, v)
                }

                Repeater {
                    model: selectedCard.shown ? Home.optionSpecs[selectedCard.shown.kind] ?? [] : []

                    Column {
                        id: option
                        required property var modelData
                        width: parent.width
                        spacing: Tokens.space1

                        StyledText {
                            visible: option.modelData.type !== "switch"
                            style: "tileSublabel"
                            color: Colors.on.surfaceVariant
                            text: option.modelData.label
                        }
                        SegmentedButtons {
                            visible: option.modelData.type === "choice"
                            width: parent.width
                            label: option.modelData.label
                            options: option.modelData.choices ?? []
                            current: String(selectedCard.opts[option.modelData.key] ?? "")
                            onSelected: v => Home.setOption(root.screenName, selectedCard.shown.id, option.modelData.key, v)
                        }
                        SwitchRow {
                            visible: option.modelData.type === "switch"
                            width: parent.width
                            text: option.modelData.label
                            checked: selectedCard.opts[option.modelData.key] === true
                            onToggled: Home.setOption(root.screenName, selectedCard.shown.id, option.modelData.key, !checked)
                        }
                        Chip {
                            visible: option.modelData.type === "file"
                            text: {
                                const p = String(selectedCard.opts[option.modelData.key] ?? "");
                                return p !== "" ? p.slice(p.lastIndexOf("/") + 1) : "Choose a picture";
                            }
                            onClicked: {
                                const key = option.modelData.key, screen = root.screenName;
                                FilePicker.open({ title: "Choose a picture", images: true }, paths => {
                                    const e = Home.selected(screen);
                                    if (e)
                                        Home.setOption(screen, e.id, key, paths[0]);
                                });
                            }
                        }
                    }
                }
            }
        }
    }
    Item {
        id: selectedMask
        x: selectedCard.x
        y: selectedCard.y
        width: selectedCard.visible ? selectedCard.width : 0
        height: selectedCard.visible ? selectedCard.height : 0
    }

    // ── Bar ─────────────────────────────────────────────────────
    readonly property var otherScreens: Quickshell.screens.map(s => s.name).filter(n => n !== screenName)
    readonly property var barToggles: [
        // The edge, on this monitor: one button that moves the bar on round the screen
        // (clockwise), showing where it is now.
        { icon: ({ bottom: "bottom_panel_open", right: "right_panel_open", top: "top_panel_open", left: "left_panel_open" })[barEdge],
            label: ({ bottom: "Bar along the bottom", right: "Bar on the right", top: "Bar along the top", left: "Bar on the left" })[barEdge],
            on: false,
            run: () => Config.setMonitor(screenName, "barPosition", ({ bottom: "left", left: "top", top: "right", right: "bottom" })[barEdge]) },
        { icon: "view_day", label: "Unified bar", on: BarLayout.main.style === "unified",
            run: () => BarLayout.setUnified(BarLayout.main.id, BarLayout.main.style !== "unified") },
        { icon: "call_to_action", label: "Island as a notch", on: monitor.islandStyle === "notch",
            run: () => Config.options.island.style = monitor.islandStyle === "notch" ? "island" : "notch" },
        { icon: "ads_click", label: "Status menus on hover", on: Config.options.bar.statusMenusOnHover,
            run: () => Config.options.bar.statusMenusOnHover = !Config.options.bar.statusMenusOnHover },
        // Off, with a warning, while a bar has no room to move aside (the setting is kept).
        { icon: "width", label: "Panels push the bar", on: Config.options.bar.panelsPushBar && !BarCays.pushBlocked,
            warning: BarCays.pushBlocked ? "Not enough room on the bar" : "",
            run: () => Config.options.bar.panelsPushBar = !Config.options.bar.panelsPushBar }
    ].concat(otherScreens.length > 0 ? [
        { icon: "desktop_windows", label: "Bar on other monitors", on: otherScreens.every(n => Config.monitor(n).showBar),
            run: () => {
                const on = !otherScreens.every(n => Config.monitor(n).showBar);
                for (const n of otherScreens)
                    Config.setMonitor(n, "showBar", on);
            } }
    ] : [])

    // The toggles, or (Reorder) the cay order in their place: the island morphs between them.
    Component {
        id: barBody
        Item {
            id: barContent
            implicitWidth: root.ordering ? editor.implicitWidth : toggles.implicitWidth
            implicitHeight: root.ordering ? editor.implicitHeight : Tokens.editIslandButton

            Row {
                id: toggles
                spacing: Tokens.space1
                opacity: togglesFade.value
                visible: opacity > 0.01
                enabled: !root.ordering
                Spring {
                    id: togglesFade
                    spec: Motion.effectsFast
                    target: root.ordering ? 0 : 1
                }
                Repeater {
                    model: root.barToggles
                    SettingTile {
                        required property var modelData
                        required property int index
                        icon: modelData.icon
                        label: modelData.label
                        on: modelData.on
                        warning: modelData.warning ?? ""
                        onActivated: root.barToggles[index].run()
                    }
                }
                SettingTile {
                    icon: "edit"
                    label: "Edit cays"
                    toggle: false
                    onActivated: root.ordering = true
                }
            }

            // Editing the cays: the bar's zones (drag, arrows, remove badges) with Done, and
            // the cays that can be added under them.
            Column {
                id: editor
                spacing: Tokens.space3
                opacity: orderFade.value
                visible: opacity > 0.01
                enabled: root.ordering
                Spring {
                    id: orderFade
                    spec: Motion.effectsFast
                    target: root.ordering ? 1 : 0
                }
                Row {
                    id: orderRow
                    spacing: Tokens.space3
                    CayOrder {
                        id: cayOrder
                        anchors.verticalCenter: parent.verticalCenter
                        vertical: root.barEdge === "left" || root.barEdge === "right"
                    }
                    CayButton {
                        anchors.verticalCenter: parent.verticalCenter
                        size: Tokens.editIslandButton
                        icon: "check"
                        label: "Done editing cays"
                        selected: true
                        onClicked: root.ordering = false
                    }
                }
                CayPicker {
                    id: cayPicker
                    width: Math.max(orderRow.implicitWidth, Tokens.searchWidth)
                }
            }

            Timer {
                id: focusOrder
                interval: 1
                onTriggered: cayOrder.nextItemInFocusChain(true)?.forceActiveFocus()
            }
            Connections {
                target: root
                function onOrderingChanged() {
                    if (root.ordering)
                        focusOrder.restart();
                }
            }
        }
    }

    // A bar setting: round, filled when on. Hovered (or focused) it grows to show its name
    // and, when on, a check; a click toggles it.
    component SettingTile: Item {
        id: setting
        property string icon
        property string label
        property bool on: false
        property bool toggle: true
        // Set while the setting can't apply: shown in `error` in place of the name, and the
        // tile can't be toggled.
        property string warning: ""
        readonly property bool blocked: warning !== ""
        signal activated

        readonly property bool hot: settingMouse.containsMouse || activeFocus
        readonly property real openWidth: Tokens.editIslandButton + settingText.implicitWidth + Tokens.space2
            + (toggle && on ? Tokens.iconSm + Tokens.space2 : Tokens.space1)
        Spring {
            id: settingWidth
            spec: Motion.spatialDefault
            target: setting.hot ? setting.openWidth : Tokens.editIslandButton
        }
        width: settingWidth.value
        height: Tokens.editIslandButton

        activeFocusOnTab: true
        Accessible.role: toggle ? Accessible.CheckBox : Accessible.Button
        Accessible.name: label
        Accessible.description: warning
        Accessible.checkable: toggle
        Accessible.checked: on
        Keys.onReturnPressed: if (!blocked) activated()
        Keys.onSpacePressed: if (!blocked) activated()

        ColorSpring {
            id: settingColor
            spec: Motion.effectsDefault
            target: setting.toggle && setting.on ? Colors.primaryContainer
                : setting.hot ? Colors.surfaceContainerHighest : Qt.alpha(Colors.surfaceContainerHighest, 0)
        }
        Spring {
            id: settingCorner
            spec: Motion.spatialFast
            target: settingMouse.pressed ? Tokens.radiusMd : setting.toggle && !setting.on && !setting.hot ? Tokens.radiusMd : Tokens.editIslandButton / 2
        }
        Rectangle {
            anchors.fill: parent
            radius: Math.min(settingCorner.value, height / 2)
            color: settingColor.value
            border.width: setting.activeFocus ? 2 : setting.toggle && !setting.on ? 1 : 0
            border.color: setting.activeFocus ? Colors.primary : Colors.outlineVariant
        }
        Item {
            anchors.fill: parent
            clip: true
            Icon {
                x: (Tokens.editIslandButton - width) / 2
                anchors.verticalCenter: parent.verticalCenter
                name: setting.blocked ? "warning" : setting.icon
                filled: setting.on
                size: Tokens.iconMd
                color: setting.blocked ? Colors.error : setting.toggle && setting.on ? Colors.on.primaryContainer : Colors.on.surfaceVariant
            }
            StyledText {
                id: settingText
                x: Tokens.editIslandButton - Tokens.spaceHalf
                anchors.verticalCenter: parent.verticalCenter
                style: "tileLabel"
                color: setting.blocked ? Colors.error : setting.toggle && setting.on ? Colors.on.primaryContainer : Colors.on.surface
                text: setting.blocked ? setting.warning : setting.label
                opacity: settingFade.value
                Spring {
                    id: settingFade
                    spec: Motion.effectsFast
                    target: setting.hot ? 1 : 0
                }
            }
            Icon {
                x: settingText.x + settingText.implicitWidth + Tokens.space2
                anchors.verticalCenter: parent.verticalCenter
                visible: setting.toggle && setting.on
                name: "check"
                size: Tokens.iconSm
                color: Colors.on.primaryContainer
                opacity: settingFade.value
            }
        }
        MouseArea {
            id: settingMouse
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: setting.blocked ? Qt.ArrowCursor : Qt.PointingHandCursor
            onClicked: if (!setting.blocked) setting.activated()
        }
    }

    // ── Wallpaper ───────────────────────────────────────────────
    // The pictures in the wallpaper's folder (look.wallpaperFolder, or the folder of the
    // wallpaper in use, or ~/Pictures/Wallpapers with Reef's own), the one in use first when
    // it's elsewhere. One is selected (ringed): the arrow keys and the wheel step the
    // selection, and it's set once it rests (wallpaper-apply-delay); a click sets one at once.
    // The island's name is the selected picture's. The last tile picks any picture.
    readonly property string wallpaperFolder: {
        const set = Config.options.look.wallpaperFolder;
        if (set !== "")
            return set;
        const w = Config.wallpaper;
        if (w !== Config.defaultWallpaper)
            return w.slice(0, w.lastIndexOf("/"));
        return Quickshell.env("HOME") + "/Pictures/Wallpapers";
    }
    FolderListModel {
        id: wallpaperFiles
        folder: "file://" + root.wallpaperFolder
        nameFilters: ["*.png", "*.jpg", "*.jpeg", "*.webp", "*.bmp", "*.PNG", "*.JPG", "*.JPEG", "*.WEBP"]
        showDirs: false
        sortField: FolderListModel.Name
    }
    readonly property var wallpapers: {
        const list = [];
        for (let i = 0; i < wallpaperFiles.count; i++)
            list.push(String(wallpaperFiles.get(i, "filePath")));
        if (!list.includes(Config.wallpaper))
            list.unshift(Config.wallpaper);
        return list;
    }
    property int wallpaperIndex: 0
    readonly property string wallpaperName: {
        const p = wallpapers[wallpaperIndex] ?? "";
        const file = p.slice(p.lastIndexOf("/") + 1);
        const dot = file.lastIndexOf(".");
        return dot > 0 ? file.slice(0, dot) : file;
    }
    function syncWallpaper() {
        if (wallpaperApply.running)
            return;
        wallpaperIndex = Math.max(0, wallpapers.indexOf(Config.wallpaper));
    }
    onWallpapersChanged: syncWallpaper()
    Connections {
        target: Config
        function onWallpaperChanged() { root.syncWallpaper(); }
    }
    function stepWallpaper(by) {
        const i = Math.max(0, Math.min(wallpapers.length - 1, wallpaperIndex + by));
        if (i === wallpaperIndex)
            return;
        wallpaperIndex = i;
        wallpaperApply.restart();
    }
    function chooseWallpaper(index) {
        wallpaperApply.stop();
        wallpaperIndex = index;
        applyWallpaper();
    }
    function applyWallpaper() {
        const p = wallpapers[wallpaperIndex];
        if (p && p !== Config.wallpaper)
            Config.options.look.wallpaper = p;
    }
    Timer {
        id: wallpaperApply
        interval: Tokens.wallpaperApplyDelay
        onTriggered: root.applyWallpaper()
    }
    // The strip is as wide as there's room for beside the other islands (and the Island).
    readonly property real stripRoom: width - Tokens.space4 * 2 - (atTop ? islandAside : 0)
        - 5 * (Tokens.editIslandHeight + gap) - pad * 2
    property Item strip: null
    Timer {
        id: focusStrip
        interval: 1
        onTriggered: root.strip?.forceActiveFocus()
    }

    Component {
        id: wallpaperBody
        // The strip's place on the island. The pictures run on under the island's sides,
        // out to its edges: scrolled, the ones going under a side blur out there.
        Item {
            id: stripBox
            implicitWidth: Math.min(stripRow.implicitWidth, Tokens.wallpaperStripWidth, root.stripRoom)
            implicitHeight: Tokens.wallpaperThumbHeight
            width: implicitWidth
            height: implicitHeight

            Flickable {
                id: strip
                Component.onCompleted: {
                    root.strip = strip;
                    contentX = scroll.value;
                }
                readonly property real step: Tokens.wallpaperThumbWidth + Tokens.space2
                readonly property real minX: -leftMargin
                readonly property real maxX: Math.max(minX, contentWidth - width + rightMargin)
                x: -root.pad
                width: parent.width + root.pad * 2
                height: parent.height
                leftMargin: root.pad
                rightMargin: root.pad
                contentWidth: stripRow.implicitWidth
                flickableDirection: Flickable.HorizontalFlick
                boundsBehavior: Flickable.StopAtBounds
                clip: true

                activeFocusOnTab: true
                Accessible.role: Accessible.List
                Accessible.name: "Wallpapers, " + root.wallpaperName
                Keys.onLeftPressed: root.stepWallpaper(-1)
                Keys.onRightPressed: root.stepWallpaper(1)
                Keys.onUpPressed: {}
                Keys.onDownPressed: wallpaperIsland.forceActiveFocus()
                Keys.onReturnPressed: root.chooseWallpaper(root.wallpaperIndex)
                Keys.onEnterPressed: root.chooseWallpaper(root.wallpaperIndex)
                Keys.onSpacePressed: root.chooseWallpaper(root.wallpaperIndex)

                // The selected picture stays in view, centered where it can be.
                Spring {
                    id: scroll
                    spec: Motion.spatialDefault
                    target: Math.max(strip.minX, Math.min(strip.maxX,
                        root.wallpaperIndex * strip.step - (strip.width - Tokens.wallpaperThumbWidth) / 2))
                    onValueChanged: if (!strip.moving) strip.contentX = value
                }
                // Dragged: carry on from where it was left (the next step springs from there).
                onMovementEnded: {
                    scroll.value = contentX;
                    scroll.velocity = 0;
                }
                // The wheel steps through the pictures (a notch each; a touchpad adds up).
                property real wheelSum: 0
                WheelHandler {
                    acceptedDevices: PointerDevice.Mouse | PointerDevice.TouchPad
                    onWheel: event => {
                        strip.wheelSum += event.angleDelta.y || event.angleDelta.x;
                        while (Math.abs(strip.wheelSum) >= 120) {
                            root.stepWallpaper(strip.wheelSum > 0 ? -1 : 1);
                            strip.wheelSum -= strip.wheelSum > 0 ? 120 : -120;
                        }
                    }
                }

                Row {
                    id: stripRow
                    spacing: Tokens.space2
                    Repeater {
                        model: root.wallpapers
                        WallpaperThumb {
                            required property string modelData
                            required property int index
                            path: modelData
                            popIndex: index
                        }
                    }
                    WallpaperThumb {
                        browse: true
                        popIndex: root.wallpapers.length
                    }
                }
            }

            // Drawn twice from one picture of the strip (the strip itself still takes the
            // pointer): sharp, and blurred under a side where pictures run under it. Each
            // side blurs in as far as there's more strip beyond it.
            ShaderEffectSource {
                id: stripPicture
                sourceItem: strip
                hideSource: true
                live: true
                visible: false
            }
            readonly property real leftBlur: Math.max(0, Math.min(1, (strip.contentX - strip.minX) / Tokens.wallpaperEdgeWidth))
            readonly property real rightBlur: Math.max(0, Math.min(1, (strip.maxX - strip.contentX) / Tokens.wallpaperEdgeWidth))
            Item {
                id: edgeMask
                x: strip.x
                width: strip.width
                height: strip.height
                visible: false
                layer.enabled: true
                Rectangle {
                    width: Tokens.wallpaperEdgeWidth
                    height: parent.height
                    opacity: stripBox.leftBlur
                    gradient: Gradient {
                        orientation: Gradient.Horizontal
                        GradientStop { position: 0; color: "white" }
                        GradientStop { position: 1; color: "transparent" }
                    }
                }
                Rectangle {
                    x: parent.width - width
                    width: Tokens.wallpaperEdgeWidth
                    height: parent.height
                    opacity: stripBox.rightBlur
                    gradient: Gradient {
                        orientation: Gradient.Horizontal
                        GradientStop { position: 0; color: "transparent" }
                        GradientStop { position: 1; color: "white" }
                    }
                }
            }
            MultiEffect {
                x: strip.x
                width: strip.width
                height: strip.height
                source: stripPicture
                autoPaddingEnabled: false
                maskEnabled: true
                maskInverted: true
                maskSource: edgeMask
                maskThresholdMin: 0.5
                maskSpreadAtMin: 1
            }
            MultiEffect {
                x: strip.x
                width: strip.width
                height: strip.height
                visible: stripBox.leftBlur > 0 || stripBox.rightBlur > 0
                source: stripPicture
                autoPaddingEnabled: false
                blurEnabled: true
                blur: 1
                blurMax: Tokens.wallpaperEdgeBlur
                maskEnabled: true
                maskSource: edgeMask
                maskThresholdMin: 0.5
                maskSpreadAtMin: 1
            }
        }
    }

    component WallpaperThumb: Item {
        id: thumb
        property string path: ""
        property bool browse: false
        property int popIndex: 0
        readonly property bool selected: !browse && popIndex === root.wallpaperIndex
        readonly property bool inUse: !browse && path === Config.wallpaper
        width: Tokens.wallpaperThumbWidth
        height: Tokens.wallpaperThumbHeight

        Accessible.role: Accessible.Button
        Accessible.name: browse ? "Choose a picture" : path.slice(path.lastIndexOf("/") + 1) + (inUse ? ", in use" : "")
        function choose() {
            if (!browse) {
                root.chooseWallpaper(popIndex);
                return;
            }
            FilePicker.open({ title: "Choose a wallpaper", images: true, folder: root.wallpaperFolder },
                paths => Config.options.look.wallpaper = paths[0]);
        }

        // Pops in one after another as the section opens.
        Spring {
            id: thumbPop
            spec: Motion.spatialBouncy
            target: 0
        }
        Timer {
            interval: Math.max(1, Motion.contentFadeDelay + Motion.stagger(thumb.popIndex))
            running: true
            onTriggered: thumbPop.target = 1
        }
        scale: Motion.reduceMotion ? 1 : 0.9 + 0.1 * Math.max(0, thumbPop.value)
        opacity: Math.min(1, Math.max(0, thumbPop.value))

        Spring {
            id: thumbCorner
            spec: Motion.spatialFast
            target: thumbMouse.pressed ? Tokens.radiusMd : thumb.selected ? Tokens.radiusXl : Tokens.radiusLg
        }
        ClippingRectangle {
            anchors.fill: parent
            radius: thumbCorner.value
            color: Colors.surfaceContainerHighest
            Image {
                anchors.fill: parent
                visible: !thumb.browse
                source: thumb.browse || thumb.path === "" ? "" : "file://" + thumb.path
                fillMode: Image.PreserveAspectCrop
                asynchronous: true
                sourceSize.width: Tokens.wallpaperThumbWidth * 2
                sourceSize.height: Tokens.wallpaperThumbHeight * 2
            }
            Rectangle {
                anchors.fill: parent
                color: Colors.on.surface
                opacity: thumbMouse.pressed ? Tokens.statePressedOpacity : thumbMouse.containsMouse ? Tokens.stateHoverOpacity : 0
            }
            Icon {
                anchors.centerIn: parent
                visible: thumb.browse
                name: "add_photo_alternate"
                size: Tokens.iconLg
                color: Colors.on.surfaceVariant
            }
        }
        // The selected one: a primary ring. The one in use: a check in its corner.
        Rectangle {
            anchors.fill: parent
            radius: thumbCorner.value
            color: "transparent"
            border.width: thumb.selected ? Tokens.overviewRing : 0
            border.color: Colors.primary
        }
        Rectangle {
            visible: thumb.inUse
            x: parent.width - width - Tokens.space2
            y: Tokens.space2
            width: Tokens.editBadge
            height: Tokens.editBadge
            radius: width / 2
            color: Colors.primary
            Icon {
                anchors.centerIn: parent
                name: "check"
                size: Tokens.editBadgeIcon
                color: Colors.on.primary
            }
        }
        MouseArea {
            id: thumbMouse
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: thumb.choose()
        }
    }
}
