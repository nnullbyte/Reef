import QtQuick
import QtQuick.Effects
import Qt.labs.folderlistmodel
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import Quickshell.Widgets
import qs.theme
import qs.services
import qs.components
import qs.modules
import qs.modules.bar
import qs.modules.island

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
//   - Bars: a tray of bars to add, the settings for every bar and the cays not on a bar;
//     the bars on screen get outlines and their cays handles (BarEditor) to select, drag and
//     drop; the selected bar's card (every option) sits above the island.
//   - Wallpaper: the wallpaper switcher, a strip of pictures from the wallpaper's folder
//     with the selected one's name; arrows and the wheel step through them. Pictures run
//     under the island's sides and blur out there while there's more strip beyond.
// Editing the bar or the wallpaper with the bar along the bottom, the islands fly to the top
// and the Island moves out of their way (Island placement). Escape steps back (a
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
    // Make your own shows in the section its kind belongs to (services/Maker).
    readonly property bool making: open && Maker.open && section === Maker.section
    readonly property var monitor: Config.monitor(screenName)
    readonly property string barEdge: BarLayout.firstEdge(screenName) || "bottom"
    readonly property real barZone: monitor.showBar ? PanelState.barZone : 0
    // The control center opens from the left beside a right-edge bar (ControlCenter.qml).
    readonly property bool ccFromLeft: monitor.showBar && barEdge === "right"
    // Where the desktop starts on the screen (beside a left bar): Home's coordinates.
    readonly property real desktopX: PanelState.barReserve(screenName, "left")
    readonly property real desktopY: PanelState.barReserve(screenName, "top")

    // Bars section: the tray's tile pointed at (its name shows as the island's).
    property string trayHot: ""
    onMakingChanged: if (making) Home.select("", "")
    onSectionChanged: {
        trayHot = "";
        if (section !== "bar")
            islandCard = false;
        hoverKind = "";
        if (section !== "" && section !== Maker.section)
            Maker.open = false;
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
        : atTop ? width / 2
        : besideBar ? (barEdge === "left" ? (barZone + width) / 2 : (width - barZone) / 2) : width / 2
    // The islands' row, for the Island to keep clear of (ScreenOccupancy): it moves aside
    // (Island placement) rather than the islands making room for it.
    readonly property var occupied: !open ? [] : [{ x: centerX - totalWidth / 2, y: islandY(rowHeight, 0), w: totalWidth, h: rowHeight }]
    readonly property real rowHeight: Math.max(homeIsland.height, controlCenterIsland.height, barIsland.height, wallpaperIsland.height, settingsIsland.height, doneIsland.height)
    onOccupiedChanged: ScreenOccupancy.set(screenName, "editMode", occupied)
    Component.onDestruction: ScreenOccupancy.clear(screenName, "editMode")

    function islandX(index) {
        let x = centerSpring.value - totalWidth / 2;
        for (let i = 0; i < index; i++)
            x += islands[i].width + gap;
        return x;
    }
    // While the bars show (Bars, Wallpaper) the islands keep clear of every bar on their edge.
    readonly property bool barsShown: section === "bar" || section === "wallpaper"
    readonly property real topClear: Tokens.space2 + (barsShown ? BarLayout.coverOn(screenName, "top") : PanelState.barReserve(screenName, "top"))
    readonly property real bottomClear: Tokens.space2 + (barsShown ? BarLayout.coverOn(screenName, "bottom") : 0)
    function islandY(h, hidden) {
        const bottom = height - bottomClear - h;
        return bottom + (topClear - bottom) * toTop.value + (atTop ? -hidden : hidden);
    }

    Spring {
        id: fade
        spec: Motion.effectsDefault
        target: root.open ? 1 : 0
        // Built as it opens (ScreenScope), so it fades in from nothing.
        from: 0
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
            Maker.open = false;
        }
    }
    // Edit mode is built when it opens (ScreenScope), already open: start as an opening does.
    Component.onCompleted: {
        if (open)
            openChanged();
        if (section !== "")
            sectionChanged();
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
        else if (making)
            focusFirstIn(makerPanel);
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
        else if (barEditor.dragging)
            barEditor.cancelDrag();
        else if (making)
            Maker.open = false;
        else if (barEditor.selectedCay !== "")
            barEditor.selectedCay = "";
        else if (PanelState.editSection !== "")
            PanelState.editSection = "";
        else
            PanelState.closeAll();
    }

    // A widget selected on the desktop opens the Home widgets section with its settings.
    Connections {
        target: Home
        function onSelectedIdChanged() {
            if (root.open && Home.selectedScreen === root.screenName && Home.selectedId !== "") {
                PanelState.editSection = "home";
                Maker.open = false;
            }
        }
    }

    // ── input and blur ──────────────────────────────────────────
    mask: Region {
        Region { item: homeIsland }
        Region { item: controlCenterIsland }
        Region { item: barIsland }
        // Editing the bars: the whole screen (the outlines and handles sit over the bars),
        // less the Island, whose Done must stay clickable under this overlay.
        Region {
            item: root.section === "bar" ? barEditor : null
            Region {
                item: root.section === "bar" && !barEditor.dragging ? islandHole : null
                intersection: Intersection.Subtract
            }
        }
        Region { item: barCardMask }
        Region { item: paletteMask }
        Region { item: wallpaperIsland }
        Region { item: settingsIsland }
        Region { item: doneIsland }
        Region { item: makerPanel.visible ? makerPanel : null }
        Region { item: makerSlot.item }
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
            area: Qt.rect(makerPanel.x, makerPanel.y, makerPanel.width, makerPanel.height)
            cornerRadius: Tokens.radiusXl
            shown: makerPanel.opacity > 0.5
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

    // Where the Island is (it moves aside and back): cut out of the Bars section's input.
    Item {
        id: islandHole
        Timer {
            interval: 100
            repeat: true
            running: root.section === "bar"
            triggeredOnStart: true
            onTriggered: {
                const r = IslandState.bodyRect(root.screenName, root.width);
                islandHole.x = r.x;
                islandHole.y = r.y;
                islandHole.width = r.w;
                islandHole.height = r.h;
            }
        }
    }
    // The bars' outlines, handles, drop marks and slots (under the islands and cards).
    BarEditor {
        id: barEditor
        screenName: root.screenName
        active: root.section === "bar"
        opacity: fade.value
        visible: active
    }

    EditIsland {
        id: homeIsland
        index: 0
        key: "home"
        icon: "widgets"
        label: I18n.tr("Home widgets")
        openLabel: root.trayHot !== "" || root.making ? I18n.tr("Make your own") : label
        body: homeBody
    }
    EditIsland {
        id: controlCenterIsland
        index: 1
        key: "controlCenter"
        icon: "tune"
        label: I18n.tr("Control center")
    }
    EditIsland {
        id: barIsland
        index: 2
        key: "bar"
        icon: ({ bottom: "bottom_panel_open", top: "top_panel_open", left: "left_panel_open", right: "right_panel_open" })[root.barEdge] ?? "bottom_panel_open"
        label: I18n.tr("Bars")
        // Open, its name is the tray tile pointed at.
        openLabel: root.trayHot !== "" ? root.trayHot : I18n.tr("Bars")
        openNameWidth: barNames.implicitWidth
        body: barBody
        // Bars to add and the settings for every bar, beside its name.
        stacked: false
    }
    EditIsland {
        id: wallpaperIsland
        index: 3
        key: "wallpaper"
        icon: "wallpaper"
        label: I18n.tr("Wallpaper")
        // Open, its name is the selected picture's.
        openLabel: root.wallpaperName !== "" ? root.wallpaperName : I18n.tr("Wallpaper")
        body: wallpaperBody
        stacked: true
    }
    EditIsland {
        id: settingsIsland
        index: 4
        icon: "settings"
        label: I18n.tr("Settings")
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
        label: I18n.tr("Done")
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
        // Open, the name takes this width whatever it says (0: its own). The Bars island
        // names the tile pointed at, and a name that changed width moved every tile.
        property real openNameWidth: 0
        property Component body: null
        property bool stacked: false
        property bool accent: false
        signal activated

        readonly property bool active: key !== "" && root.section === key
        readonly property bool hot: headerMouse.containsMouse || activeFocus
        readonly property bool named: active || hot
        readonly property Item content: bodyLoader.item
        readonly property real radius: Math.min(cornerSpring.value, height / 2)

        readonly property real headerWidth: Tokens.editIslandButton + (!named ? 0
            : (active && openNameWidth > 0 ? openNameWidth : nameText.implicitWidth) + Tokens.space3)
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
            target: headerMouse.pressed ? Tokens.radiusMd : isl.stacked && isl.active ? Tokens.radiusXl : Tokens.pill(Tokens.editIslandHeight)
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
        Accessible.name: key !== "" ? (active ? I18n.tr("%1, open", openLabel) : label) : label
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
                radius: Tokens.pill(width)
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
                model: Home.kinds.filter(k => !(k in Mods.widgets))
                WidgetTile {
                    required property string modelData
                    kind: modelData
                }
            }
            Rectangle {
                visible: modKinds.count > 0 || Config.options.mods.maker
                anchors.verticalCenter: parent.verticalCenter
                width: Tokens.editOutline
                height: Tokens.iconSm
                radius: Tokens.pill(width)
                color: Colors.outlineVariant
            }
            Repeater {
                id: modKinds
                model: Home.kinds.filter(k => k in Mods.widgets)
                WidgetTile {
                    required property string modelData
                    kind: modelData
                    fromMod: true
                }
            }
            MakeTile { what: "widget" }
        }
    }

    // Make your own, last in the widgets' tray and the cays' palette.
    component MakeTile: TrayTile {
        property string what
        visible: Config.options.mods.maker
        accent: true
        icon: "auto_awesome"
        label: I18n.tr("Make your own")
        onUsed: {
            Maker.start(what);
            PanelState.editSection = Maker.section;
        }
    }
    // The widget being made, where Save leaves it: on the grid, in what the panel leaves free.
    Loader {
        id: makerSlot
        function snap(v, from) { return from + Math.round((v - from) / Tokens.homeGrid) * Tokens.homeGrid; }
        x: snap(((root.width + root.desktopX - makerPanel.width - Tokens.space4) - width) / 2, root.desktopX)
        y: snap((root.height + root.desktopY - height) / 2, root.desktopY)
        active: root.making && Maker.kind === "widget" && Maker.ready
        sourceComponent: MakerSlot {}
    }
    MakerPanel {
        id: makerPanel
        showing: root.making
        room: root.sideRoom
        x: root.width - width - Tokens.space4 - (BarLayout.coverOn(root.screenName, "right") > 0 ? BarLayout.coverOn(root.screenName, "right") + Tokens.space2 : 0)
        y: root.atTop ? root.sideTop : root.sideBottom - height
        opacity: makerFade.value * fade.value
        visible: opacity > 0.01
        enabled: showing
        Keys.onDownPressed: (Maker.kind === "cay" ? barIsland : homeIsland).forceActiveFocus()
        onSaved: id => {
            if (Maker.kind === "cay")
                BarCays.add(id);
            else
                Home.select(root.screenName, Home.add(root.screenName, id, makerSlot.x - root.desktopX, makerSlot.y - root.desktopY, Maker.size));
        }
        onShowingChanged: if (!showing) keys.forceActiveFocus()
        Spring {
            id: makerFade
            spec: Motion.effectsDefault
            target: root.making ? 1 : 0
        }
    }

    component WidgetTile: Item {
        id: tile
        property string kind
        property bool fromMod: false
        readonly property bool hovered: tileMouse.containsMouse
        readonly property bool open: root.hoverKind === kind && root.hoverTile === tile
        width: Tokens.editIslandButton
        height: Tokens.editIslandButton

        activeFocusOnTab: true
        Accessible.role: Accessible.Button
        Accessible.name: I18n.tr("Add %1 widget", Home.labels[kind])
        Keys.onReturnPressed: root.addPlaced(kind)
        Keys.onEnterPressed: root.addPlaced(kind)
        Keys.onSpacePressed: root.addPlaced(kind)
        onActiveFocusChanged: activeFocus ? root.hoverOn(tile) : root.hoverOff()

        ColorSpring {
            id: tileColor
            spec: Motion.effectsFast
            target: tile.open || tile.hovered ? Colors.primaryContainer : tile.fromMod ? Colors.tertiaryContainer : Colors.surfaceContainerHighest
        }
        Spring {
            id: tileCorner
            spec: Motion.spatialFast
            target: tileMouse.pressed ? Tokens.radiusSm : tile.open || tile.hovered ? Tokens.pill(tile.height) : Tokens.radiusMd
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
            color: tile.open || tile.hovered ? Colors.on.primaryContainer : tile.fromMod ? Colors.on.tertiaryContainer : Colors.on.surfaceVariant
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
                    hoverCard.size = Home.defaultSize(root.hoverKind);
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
                        label: I18n.tr("Add %1", Home.labels[hoverCard.kind] ?? I18n.tr("widget"))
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
                    label: I18n.tr("Size")
                    options: Home.sizesOf(hoverCard.kind).map(v => ({ value: v, label: Home.sizeLabels[v] }))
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
        Accessible.name: I18n.tr("%1 settings", Home.labels[shown?.kind] ?? I18n.tr("Widget"))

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
                            text: I18n.tr("Remove")
                            onClicked: Home.remove(root.screenName, selectedCard.shown.id)
                        }
                        Chip {
                            tone: "accent"
                            text: I18n.tr("Close")
                            onClicked: Home.select("", "")
                        }
                    }
                }

                SegmentedButtons {
                    width: parent.width
                    label: I18n.tr("Size")
                    options: Home.sizesOf(selectedCard.shown?.kind).map(v => ({ value: v, label: Home.sizeLabels[v] }))
                    // A freely resized widget (its corner handle) is none of the three.
                    current: selectedCard.shown?.width > 0 ? "" : selectedCard.shown?.size ?? "medium"
                    onSelected: v => Home.setSize(root.screenName, selectedCard.shown.id, v)
                }

                Repeater {
                    model: selectedCard.shown ? Home.optionSpecs[selectedCard.shown.kind] ?? [] : []

                    Column {
                        id: option
                        required property var modelData
                        width: parent.width
                        spacing: Tokens.space1
                        // An option that applies only with some values of another ({ when: { face: [...] } }).
                        visible: {
                            const w = modelData.when;
                            if (!w)
                                return true;
                            return Object.keys(w).every(k => w[k].includes(String(selectedCard.opts[k] ?? "")));
                        }

                        StyledText {
                            visible: option.modelData.type !== "switch" && option.modelData.type !== "slider"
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
                        // { type: "slider", from, to, step, unit }
                        SliderRow {
                            visible: option.modelData.type === "slider"
                            width: parent.width
                            text: option.modelData.label
                            icon: option.modelData.icon ?? ""
                            from: option.modelData.from ?? 0
                            to: option.modelData.to ?? 100
                            stepSize: option.modelData.step ?? 1
                            value: Number(selectedCard.opts[option.modelData.key] ?? option.modelData.default ?? 0)
                            format: v => `${v}${option.modelData.unit ?? ""}`
                            onMoved: v => Home.setOption(root.screenName, selectedCard.shown.id, option.modelData.key, v)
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
                                return p !== "" ? p.slice(p.lastIndexOf("/") + 1) : I18n.tr("Choose a picture");
                            }
                            onClicked: {
                                const key = option.modelData.key, screen = root.screenName;
                                FilePicker.open({ title: I18n.tr("Choose a picture"), images: true }, paths => {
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
    // Every name the Bars island can show, measured (never drawn): its widest is the width
    // the name keeps while the island is open.
    Column {
        id: barNames
        opacity: 0
        enabled: false
        Accessible.ignored: true
        Repeater {
            model: root.section === "bar" ? [I18n.tr("Bars")].concat(BarLayout.presetOrder.map(p => I18n.tr("Add %1", BarLayout.presets[p].name))) : []
            StyledText {
                required property string modelData
                style: "tileLabel"
                text: modelData
            }
        }
    }

    readonly property var otherScreens: Quickshell.screens.map(s => s.name).filter(n => n !== screenName)
    // The settings for every bar (each bar's own are in its card).
    readonly property var barToggles: [
        { icon: "ads_click", label: I18n.tr("Status menus on hover"), on: Config.options.bar.statusMenusOnHover,
            run: () => Config.options.bar.statusMenusOnHover = !Config.options.bar.statusMenusOnHover },
        // Off, with a warning, while a bar has no room to move aside (the setting is kept).
        { icon: "width", label: I18n.tr("Panels push the bar"), on: Config.options.bar.panelsPushBar && !BarCays.pushBlocked,
            warning: BarCays.pushBlocked ? I18n.tr("Not enough room on the bar") : "",
            run: () => Config.options.bar.panelsPushBar = !Config.options.bar.panelsPushBar }
    ].concat(otherScreens.length > 0 ? [
        { icon: "desktop_windows", label: I18n.tr("Bar on other monitors"), on: otherScreens.every(n => Config.monitor(n).showBar),
            run: () => {
                const on = !otherScreens.every(n => Config.monitor(n).showBar);
                for (const n of otherScreens)
                    Config.setMonitor(n, "showBar", on);
            } }
    ] : [])

    // The Bars island: bars to add (drag one to a free place, or click to put it in its own
    // place), then the settings for every bar. A tile pointed at names itself in the island's
    // name. The cays to add sit in their palette on one side, the selected bar's card on the
    // other (below).
    Component {
        id: barBody
        Row {
            spacing: Tokens.space1
            Repeater {
                model: BarLayout.presetOrder
                TrayTile {
                    required property string modelData
                    icon: BarLayout.presets[modelData].icon
                    label: I18n.tr("Add %1", BarLayout.presets[modelData].name)
                    dragData: ({ kind: "preset", id: modelData, icon: BarLayout.presets[modelData].icon, label: BarLayout.presets[modelData].name })
                    onUsed: barEditor.selected = BarLayout.add(modelData, "", "", root.screenName)
                }
            }
            Rectangle {
                anchors.verticalCenter: parent.verticalCenter
                width: Tokens.editOutline
                height: Tokens.iconSm
                radius: Tokens.pill(width)
                color: Colors.outlineVariant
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
        }
    }

    // Beside the islands, between them and the bars across the screen: the cays palette on
    // the left, the selected bar's card on the right (each clear of a bar on that side).
    readonly property real sideTop: atTop ? barIsland.y + barIsland.height + gap : topClear
    readonly property real sideBottom: atTop ? height - bottomClear : barIsland.y - gap
    readonly property real sideRoom: Math.max(Tokens.editIslandHeight * 2, sideBottom - sideTop)

    // The cays palette: every cay the selected bar doesn't have, each with its name; drag one
    // onto any bar, or click it to add it to the selected bar. Cays repeat across bars.
    Item {
        id: cayPalette
        readonly property bool showing: root.section === "bar"
        Spring {
            id: paletteFade
            spec: Motion.effectsDefault
            target: cayPalette.showing ? 1 : 0
        }
        width: Tokens.editHoverWidth
        height: Math.min(paletteColumn.implicitHeight + Tokens.space4 * 2, root.sideRoom)
        x: Tokens.space4 + (BarLayout.coverOn(root.screenName, "left") > 0 ? BarLayout.coverOn(root.screenName, "left") + Tokens.space2 : 0)
            - (1 - paletteFade.value) * Tokens.space6
        y: root.atTop ? root.sideTop : root.sideBottom - height
        opacity: paletteFade.value * fade.value
        visible: opacity > 0.01
        enabled: showing

        Accessible.role: Accessible.Pane
        Accessible.name: I18n.tr("Cays to add to %1", BarLayout.nameOf(BarCays.targetId))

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
        Flickable {
            anchors.fill: parent
            clip: true
            contentHeight: paletteColumn.implicitHeight + Tokens.space4 * 2
            boundsBehavior: Flickable.StopAtBounds
            interactive: contentHeight > height
            Column {
                id: paletteColumn
                x: Tokens.space4
                y: Tokens.space4
                width: cayPalette.width - Tokens.space4 * 2
                spacing: Tokens.space2_5
                StyledText {
                    style: "cardTitle"
                    text: I18n.tr("Cays")
                }
                PaletteGrid { ids: BarCays.absent.filter(id => !BarCays.isMod(id)) }
                StyledText {
                    visible: modGrid.ids.length > 0
                    style: "tileSublabel"
                    color: Colors.on.surfaceVariant
                    text: I18n.tr("Mods")
                }
                PaletteGrid {
                    id: modGrid
                    ids: BarCays.absent.filter(id => BarCays.isMod(id))
                }
                MakeTile {
                    what: "cay"
                    labelled: true
                    width: parent.width
                }
                component PaletteGrid: Grid {
                    id: paletteGrid
                    property var ids
                    width: parent.width
                    visible: ids.length > 0
                    columns: 2
                    columnSpacing: Tokens.space1
                    rowSpacing: Tokens.space1
                    Repeater {
                        model: paletteGrid.ids
                        TrayTile {
                            required property string modelData
                            readonly property bool room: BarCays.fits(modelData)
                            labelled: true
                            width: (paletteGrid.width - paletteGrid.columnSpacing) / 2
                            icon: BarCays.icons[modelData] ?? ""
                            label: (BarCays.labels[modelData] ?? modelData) + (room ? "" : " · No room")
                            blocked: !room
                            dragData: ({ kind: "cay", id: modelData, icon: BarCays.icons[modelData] ?? "", label: BarCays.labels[modelData] ?? "" })
                            onUsed: BarCays.add(modelData)
                        }
                    }
                }
            }
        }
    }
    Item {
        id: paletteMask
        x: cayPalette.x
        y: cayPalette.y
        width: cayPalette.visible ? cayPalette.width : 0
        height: cayPalette.visible ? cayPalette.height : 0
    }

    // A tray tile: a radius-md square that rounds to a circle on primary-container when
    // pointed at. A click uses it; dragging it past a few pixels carries it (BarEditor).
    component TrayTile: Item {
        id: tile
        property string icon
        property string label
        property var dragData
        property bool blocked: false
        // In the palette: the square, then the name, as one row (it's that wide).
        property bool labelled: false
        property bool accent: false
        signal used
        readonly property bool hot: tileMouse.containsMouse || activeFocus
        width: Tokens.editIslandButton
        height: Tokens.editIslandButton
        opacity: blocked ? Tokens.disabledOpacity : 1
        onHotChanged: {
            if (hot)
                root.trayHot = label;
            else if (root.trayHot === label)
                root.trayHot = "";
        }

        activeFocusOnTab: true
        Accessible.role: Accessible.Button
        Accessible.name: label
        Keys.onReturnPressed: if (!blocked) used()
        Keys.onSpacePressed: if (!blocked) used()

        ColorSpring {
            id: trayColor
            spec: Motion.effectsFast
            target: tile.accent || tile.hot && !tile.blocked ? Colors.primaryContainer : Colors.surfaceContainerHighest
        }
        Spring {
            id: trayCorner
            spec: Motion.spatialFast
            target: tileMouse.pressed ? Tokens.radiusSm : tile.hot ? Tokens.pill(tile.height) : Tokens.radiusMd
        }
        Rectangle {
            anchors.fill: parent
            radius: trayCorner.value
            color: trayColor.value
            border.width: tile.activeFocus ? 2 : 0
            border.color: Colors.primary
        }
        Icon {
            x: (Tokens.editIslandButton - width) / 2
            anchors.verticalCenter: parent.verticalCenter
            name: tile.icon
            size: Tokens.iconMd
            color: tile.accent || tile.hot && !tile.blocked ? Colors.on.primaryContainer : Colors.on.surfaceVariant
        }
        StyledText {
            visible: tile.labelled
            x: Tokens.editIslandButton - Tokens.spaceHalf
            width: tile.width - x - Tokens.space2
            anchors.verticalCenter: parent.verticalCenter
            style: "tileLabel"
            elide: Text.ElideRight
            color: tile.accent || tile.hot && !tile.blocked ? Colors.on.primaryContainer : Colors.on.surface
            text: tile.label
        }
        MouseArea {
            id: tileMouse
            anchors.fill: parent
            hoverEnabled: true
            preventStealing: true
            enabled: !tile.blocked
            cursorShape: Qt.PointingHandCursor
            property point pressAt
            property bool carrying: false
            onPressed: mouse => {
                pressAt = Qt.point(mouse.x, mouse.y);
                carrying = false;
            }
            onPositionChanged: mouse => {
                if (!pressed)
                    return;
                const p = mapToItem(null, mouse.x, mouse.y);
                if (!carrying && tile.dragData && Math.hypot(mouse.x - pressAt.x, mouse.y - pressAt.y) > Tokens.space2) {
                    carrying = true;
                    barEditor.startDrag(tile.dragData, p);
                } else if (carrying) {
                    barEditor.moveDrag(p);
                }
            }
            onReleased: mouse => {
                if (carrying) {
                    carrying = false;
                    barEditor.endDrag(mapToItem(null, mouse.x, mouse.y));
                } else {
                    tile.used();
                }
            }
            onCanceled: {
                carrying = false;
                barEditor.cancelDrag();
            }
        }
    }

    // The Island's card instead (a click on the Island in the Bars section): IslandCard.
    property bool islandCard: false
    Connections {
        target: barEditor
        function onSelectedChanged() { root.islandCard = false; }
    }
    Connections {
        target: PanelState
        function onIslandCardRequested(screen) {
            if (screen === root.screenName && root.section === "bar")
                root.islandCard = !root.islandCard;
        }
    }

    // The selected bar's card, on the right beside the islands: its icon and name, Close,
    // then all its options (BarComponentCard); or the Island's (IslandCard).
    Item {
        id: barCard
        readonly property string compId: root.section !== "bar" || barEditor.dragging || root.making ? "" : root.islandCard ? "__island" : barEditor.selected
        readonly property bool isIsland: shown === "__island"
        property string shown: ""
        onCompIdChanged: if (compId !== "") shown = compId
        readonly property bool showing: compId !== ""
        Keys.onDownPressed: barIsland.forceActiveFocus()

        Spring {
            id: barCardOpen
            spec: Motion.spatialDefault
            target: barCard.showing ? 1 : 0
        }
        Spring {
            id: barCardFade
            spec: Motion.effectsDefault
            target: barCard.showing ? 1 : 0
        }
        // Never over a bar: at most the room beside the islands; past that its options scroll.
        Spring {
            id: barCardHeight
            spec: Motion.spatialDefault
            target: Math.min(barCardColumn.implicitHeight + Tokens.space4 * 2, root.sideRoom)
        }
        width: Tokens.editBarCardWidth
        height: barCardHeight.value
        x: root.width - width - Tokens.space4 - (BarLayout.coverOn(root.screenName, "right") > 0 ? BarLayout.coverOn(root.screenName, "right") + Tokens.space2 : 0)
        y: root.atTop ? root.sideTop : root.sideBottom - height
        scale: Motion.reduceMotion ? 1 : 0.9 + 0.1 * barCardOpen.value
        transformOrigin: root.atTop ? Item.TopRight : Item.BottomRight
        opacity: barCardFade.value * fade.value
        visible: opacity > 0.01 && shown !== ""
        enabled: showing

        Accessible.role: Accessible.Pane
        Accessible.name: I18n.tr("%1 settings", isIsland ? I18n.tr("Island") : BarLayout.nameOf(shown))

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
        Flickable {
            anchors.fill: parent
            clip: true
            contentHeight: barCardColumn.implicitHeight + Tokens.space4 * 2
            boundsBehavior: Flickable.StopAtBounds
            interactive: contentHeight > height
            Column {
                id: barCardColumn
                x: Tokens.space4
                y: Tokens.space4
                width: parent.width - Tokens.space4 * 2
                spacing: Tokens.space2_5
                Item {
                    width: parent.width
                    height: Tokens.chipHeight
                    Icon {
                        id: barCardIcon
                        anchors.verticalCenter: parent.verticalCenter
                        name: barCard.isIsland ? "call_to_action" : BarLayout.iconOf(barCard.shown)
                        filled: true
                        size: Tokens.iconMd
                        color: Colors.primary
                    }
                    StyledText {
                        x: barCardIcon.width + Tokens.space2
                        anchors.verticalCenter: parent.verticalCenter
                        style: "cardTitle"
                        text: barCard.isIsland ? I18n.tr("Island") : BarLayout.nameOf(barCard.shown)
                    }
                    Chip {
                        anchors.right: parent.right
                        anchors.verticalCenter: parent.verticalCenter
                        tone: "accent"
                        text: I18n.tr("Close")
                        onClicked: {
                            if (root.islandCard)
                                root.islandCard = false;
                            else
                                barEditor.selected = "";
                        }
                    }
                }
                IslandCard {
                    visible: barCard.isIsland
                    width: parent.width
                }
                BarComponentCard {
                    visible: !barCard.isIsland
                    width: parent.width
                    compId: barCard.isIsland ? "" : barCard.shown
                    screen: root.screenName
                }
            }
        }
    }
    Item {
        id: barCardMask
        x: barCard.x
        y: barCard.y
        width: barCard.visible ? barCard.width : 0
        height: barCard.visible ? barCard.height : 0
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
            target: settingMouse.pressed ? Tokens.radiusMd : setting.toggle && !setting.on && !setting.hot ? Tokens.radiusMd : Tokens.pill(Tokens.editIslandButton)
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
        nameFilters: ["*.png", "*.jpg", "*.jpeg", "*.webp", "*.bmp", "*.PNG", "*.JPG", "*.JPEG", "*.WEBP",
            "*.gif", "*.mp4", "*.webm", "*.mkv", "*.mov", "*.m4v", "*.GIF", "*.MP4", "*.WEBM", "*.MOV"]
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
    // Moving wallpapers in the switcher show a frame: freedesktop thumbnails (shared with
    // Photos), made by scripts/photos.py for the videos in the folder that have none yet.
    function isVideo(p) {
        return /\.(mp4|webm|mkv|mov|m4v)$/i.test(p);
    }
    function videoThumb(p) {
        // The file URI as Python's urllib.parse.quote writes it (photos.py names them so).
        const quoted = p.split("/").map(seg => encodeURIComponent(seg).replace(/[!'()*]/g, c => "%" + c.charCodeAt(0).toString(16).toUpperCase())).join("/");
        return (Quickshell.env("XDG_CACHE_HOME") || Quickshell.env("HOME") + "/.cache") + "/thumbnails/large/" + Qt.md5("file://" + quoted) + ".png";
    }
    property int thumbsVersion: 0
    function makeVideoThumbs() {
        const videos = wallpapers.filter(isVideo);
        if (videos.length === 0)
            return;
        videoThumbs.command = ["sh", "-c", 'printf "%s\\n" "$@" | python3 "$0" thumbs large', Quickshell.shellPath("scripts/photos.py")].concat(videos);
        videoThumbs.running = true;
    }
    Process {
        id: videoThumbs
        onExited: root.thumbsVersion++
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
    onWallpapersChanged: {
        syncWallpaper();
        makeVideoThumbs();
    }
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
                Accessible.name: I18n.tr("Wallpapers, %1", root.wallpaperName)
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
        Accessible.name: browse ? I18n.tr("Choose a picture") : path.slice(path.lastIndexOf("/") + 1) + (inUse ? ", " + I18n.tr("in use") : "")
        function choose() {
            if (!browse) {
                root.chooseWallpaper(popIndex);
                return;
            }
            FilePicker.open({ title: I18n.tr("Choose a wallpaper"), wallpapers: true, folder: root.wallpaperFolder },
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
                source: thumb.browse || thumb.path === "" ? "" : root.isVideo(thumb.path) ? "file://" + root.videoThumb(thumb.path) + "?" + root.thumbsVersion : "file://" + thumb.path
                cache: !root.isVideo(thumb.path)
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
            radius: Tokens.pill(width)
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
