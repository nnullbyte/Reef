import QtQuick
import Quickshell
import Quickshell.Wayland
import qs.theme
import qs.services
import qs.components

// Dive, the game overlay (SURFACES.md → Dive (game overlay); apps/Dive). An overlay layer
// over everything, fullscreen games included. Open: it takes the keyboard and the pointer,
// dims the screen (dive-scrim) and shows the Dive bar, the card drawer and the cards.
// Closed: only the pinned cards stay, and the pointer goes through (an empty input mask).
// ScreenScope loads it on Dive's monitor only while it's open, closing, or has pinned cards.
//
// Keys: Tab moves through the bar and the cards, Escape closes the drawer, then Dive.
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
    WlrLayershell.namespace: "reef-dive"
    WlrLayershell.keyboardFocus: open ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None

    readonly property bool open: Dive.open
    // Still drawing the scrim or the bar (closing): the loader keeps it until it's done.
    readonly property bool shown: open || scrimFade.value > 0.01 || barDrop.value > -bar.height
    onShownChanged: Dive.drawing = shown
    Component.onDestruction: Dive.drawing = false
    onOpenChanged: if (open) body.forceActiveFocus()

    mask: Region { item: inputArea }
    Item {
        id: inputArea
        width: root.open ? root.width : 0
        height: root.open ? root.height : 0
    }

    // The cards, in drawer order: their icon, name, tint, width and content.
    readonly property var cards: [
        { id: "capture", icon: "screenshot_region", title: I18n.tr("Capture"), tint: "primary", wide: false, content: captureC },
        { id: "audio", icon: "volume_up", title: I18n.tr("Audio"), tint: "secondary", wide: true, content: audioC },
        { id: "performance", icon: "speed", title: I18n.tr("Performance"), tint: "tertiary", wide: false, content: performanceC },
        { id: "music", icon: "music_note", title: I18n.tr("Music"), tint: "primary", wide: false, content: musicC },
        { id: "note", icon: "sticky_note_2", title: I18n.tr("Note"), tint: "secondary", wide: false, content: noteC },
        { id: "timer", icon: "hourglass_top", title: I18n.tr("Timer"), tint: "tertiary", wide: false, content: timerC },
        { id: "coral", icon: "graphic_eq", title: "Coral", tint: "tertiary", wide: false, content: coralC },
        { id: "status", icon: "battery_5_bar", title: I18n.tr("Status"), tint: "secondary", wide: true, content: statusC },
        { id: "clips", icon: "movie", title: I18n.tr("Clips"), tint: "primary", wide: true, content: clipsC },
        { id: "crosshair", icon: "filter_center_focus", title: I18n.tr("Crosshair"), tint: "secondary", wide: false, content: crosshairC },
        { id: "window", icon: "picture_in_picture", title: I18n.tr("Pin a window"), tint: "tertiary", wide: false, content: windowC },
        { id: "tasks", icon: "memory", title: I18n.tr("Tasks"), tint: "tertiary", wide: false, content: tasksC }
    ]
    Component { id: captureC; CaptureContent {} }
    Component { id: audioC; AudioContent {} }
    Component { id: performanceC; PerformanceContent {} }
    Component { id: musicC; MusicContent {} }
    Component { id: noteC; NoteContent {} }
    Component { id: timerC; TimerContent {} }
    Component { id: coralC; CoralContent {} }
    Component { id: statusC; StatusContent {} }
    Component { id: clipsC; ClipsContent {} }
    Component { id: crosshairC; CrosshairContent {} }
    Component { id: windowC; WindowContent {} }
    Component { id: tasksC; TasksContent {} }

    // ── the controller (Dive.pad) ──
    // The d-pad moves the focus to the nearest control that way, A uses it (a slider moves
    // with left and right instead), B goes back, Y opens or closes the Library, LB / RB jump
    // between cards.
    function _focusables(item, out) {
        for (const c of item.children) {
            if (!c.visible || !c.enabled || c.opacity < 0.05)
                continue;
            if (c.activeFocusOnTab)
                out.push(c);
            _focusables(c, out);
        }
        return out;
    }
    function _inside(item, ancestor) {
        for (let p = item; p; p = p.parent)
            if (p === ancestor)
                return true;
        return false;
    }
    function _center(item) {
        const p = item.mapToItem(body, item.width / 2, item.height / 2);
        return { x: p.x, y: p.y };
    }
    function _move(dir) {
        const from = body.Window.activeFocusItem;
        const all = _focusables(body, []).filter(i => i !== from);
        if (all.length === 0)
            return;
        if (!from || from === body) {
            all[0].forceActiveFocus();
            return;
        }
        const o = _center(from);
        const v = { up: [0, -1], down: [0, 1], left: [-1, 0], right: [1, 0] }[dir];
        let best = null, bestScore = Infinity;
        for (const i of all) {
            const c = _center(i), dx = c.x - o.x, dy = c.y - o.y;
            const along = dx * v[0] + dy * v[1];
            if (along <= 1)
                continue;
            const across = Math.abs(dx * v[1] - dy * v[0]);
            const score = along + across * 2;          // prefer what's straight ahead
            if (score < bestScore) {
                best = i;
                bestScore = score;
            }
        }
        best?.forceActiveFocus();
    }
    function _activate() {
        const i = body.Window.activeFocusItem;
        if (!i)
            return;
        if (typeof i.clicked === "function")
            i.clicked();
        else if (typeof i.toggled === "function")
            i.toggled();
        else if (i === library.item?.grid)
            GameLibrary.play(library.item.game);
    }
    function _back() {
        if (Dive.profileMenuOpen)
            Dive.profileMenuOpen = false;
        else if (Dive.libraryOpen)
            Dive.closeLibrary();
        else if (Dive.drawerOpen)
            Dive.drawerOpen = false;
        else
            Dive.hide();
    }
    function _cardJump(step) {
        const cards = cardLayer.children.filter(c => c.cardId !== undefined && c.wanted && c.open)
            .sort((a, b) => (a.homeY - b.homeY) || (a.homeX - b.homeX));
        if (cards.length === 0)
            return;
        const at = cards.findIndex(c => { let p = body.Window.activeFocusItem; while (p) { if (p === c) return true; p = p.parent; } return false; });
        const next = cards[(at + step + cards.length) % cards.length];
        (_focusables(next, [])[0] ?? next).forceActiveFocus();
    }
    Connections {
        target: Dive
        function onLibraryOpenChanged() {
            if (Dive.libraryOpen)
                Qt.callLater(() => library.item?.grid.forceActiveFocus());
            else
                body.forceActiveFocus();
        }
        function onPadPressed(button) {
            const f = body.Window.activeFocusItem;
            const grid = library.item?.grid ?? null;
            if (["up", "down", "left", "right"].includes(button)) {
                // In the Library the covers take the d-pad, unless the bar or a button has it.
                const onCovers = !f || f === grid || (!root._inside(f, bar) && typeof f.clicked !== "function");
                if (Dive.libraryOpen && grid && onCovers) {
                    grid.forceActiveFocus();
                    const before = grid.currentIndex;
                    ({ up: () => grid.moveCurrentIndexUp(), down: () => grid.moveCurrentIndexDown(), left: () => grid.moveCurrentIndexLeft(), right: () => grid.moveCurrentIndexRight() })[button]();
                    if (grid.currentIndex === before)
                        root._move(button);      // off the edge: to the bar or the Play button
                } else if (f && f.step !== undefined && typeof f.moved === "function" && (button === "left" || button === "right")) {
                    f.moved(Math.max(0, Math.min(1, f.value + (button === "left" ? -f.step : f.step))));
                } else {
                    root._move(button);
                }
            } else if (button === "a") {
                root._activate();
            } else if (button === "b") {
                root._back();
            } else if (button === "y") {
                Dive.libraryOpen ? Dive.closeLibrary() : Dive.openLibrary();
            } else if (button === "lb" || button === "rb") {
                if (!Dive.libraryOpen)
                    root._cardJump(button === "rb" ? 1 : -1);
            }
        }
    }

    Item {
        id: body
        anchors.fill: parent
        focus: true
        Keys.onEscapePressed: root._back()

        // A click on the dim background closes Dive.
        MouseArea {
            anchors.fill: parent
            enabled: root.open
            onClicked: {
                if (Dive.profileMenuOpen || Dive.drawerOpen) {
                    Dive.profileMenuOpen = false;
                    Dive.drawerOpen = false;
                } else {
                    Dive.hide();
                }
            }
        }

        Spring {
            id: scrimFade
            spec: root.open ? Motion.effectsSlow : Motion.effectsFast
            target: root.open ? 1 : 0
        }
        Rectangle {
            anchors.fill: parent
            // The scrim's color at dive-scrim (the token's own alpha is the lighter scrim's).
            color: Qt.alpha(Colors.scrim, 1)
            opacity: scrimFade.value * scrimLevel.value
            Spring {
                id: scrimLevel
                spec: Motion.effectsDefault
                target: Dive.libraryOpen ? Tokens.diveLibraryScrimOpacity : Tokens.diveScrimOpacity
            }
            visible: opacity > 0.001
        }

        // ── the cards ──
        Spring {
            id: cardsFade
            spec: Motion.effectsDefault
            target: Dive.libraryOpen ? 0 : 1
        }
        Item {
            id: cardLayer
            anchors.fill: parent
            opacity: cardsFade.value
            visible: opacity > 0.01
            enabled: !Dive.libraryOpen
            Repeater {
                model: root.cards
                DiveCard {
                    id: card
                    required property var modelData
                    cardId: modelData.id
                    icon: modelData.icon
                    title: modelData.title
                    tint: modelData.tint
                    cardWidth: modelData.wide ? Tokens.diveCardWide : Tokens.diveCardWidth
                    open: root.open
                    keepsPinned: modelData.id !== "crosshair"
                    order: Math.max(0, Dive.shownCards.indexOf(modelData.id))
                    Loader {
                        width: parent.width
                        active: card.wanted || card.visible
                        sourceComponent: card.modelData.content
                        onLoaded: if ("live" in item) item.live = Qt.binding(() => card.shown)
                    }
                }
            }
        }

        // The crosshair, at the very center, over the cards (it takes no input).
        Crosshair {
            z: 2
            anchors.centerIn: parent
            opacity: crossFade.value
            visible: opacity > 0.01
            Spring {
                id: crossFade
                spec: Motion.effectsFast
                target: Dive.crosshairShown ? 1 : 0
            }
        }

        // ── the Library ──
        Spring {
            id: libraryFade
            spec: Motion.effectsDefault
            target: Dive.libraryOpen && root.open ? 1 : 0
        }
        Spring {
            id: librarySlide
            spec: Motion.spatialDefault
            target: Dive.libraryOpen && root.open ? 0 : Tokens.space8
        }
        Loader {
            id: library
            active: Dive.libraryOpen || libraryFade.value > 0.01
            anchors.fill: parent
            anchors.topMargin: Tokens.space4 + Tokens.diveBarHeight + Tokens.space8 + librarySlide.value
            opacity: libraryFade.value
            sourceComponent: LibraryView {
                onTyped: t => {
                    bar.searchField.forceActiveFocus();
                    GameLibrary.query += t;
                }
            }
            onLoaded: Qt.callLater(() => item?.grid.forceActiveFocus())
        }

        // ── the bar and the drawer ──
        Spring {
            id: barDrop
            spec: root.open ? Motion.spatialDefault : Motion.spatialFast
            target: root.open ? Tokens.space4 : -bar.height - Tokens.space4
        }
        DiveBar {
            id: bar
            anchors.horizontalCenter: parent.horizontalCenter
            y: barDrop.value
            visible: y > -height
            drawerOpen: Dive.drawerOpen
            onToggleDrawer: Dive.drawerOpen = !Dive.drawerOpen
            onSearchDone: if (library.item) library.item.grid.forceActiveFocus()
        }

        // The profile menu, under the game's name.
        Spring {
            id: menuFade
            spec: Motion.effectsFast
            target: Dive.profileMenuOpen && root.open ? 1 : 0
        }
        Rectangle {
            id: profileMenu
            x: bar.x + Tokens.space2
            y: bar.y + bar.height + Tokens.space3
            width: menuColumn.implicitWidth + Tokens.space2 * 2
            height: menuColumn.implicitHeight + Tokens.space2 * 2
            radius: Tokens.radiusCard
            color: Colors.surfaceContainer
            opacity: menuFade.value
            visible: opacity > 0.01
            enabled: Dive.profileMenuOpen
            z: 3
            Accessible.role: Accessible.PopupMenu
            Accessible.name: I18n.tr("Game profile")
            MouseArea { anchors.fill: parent }
            Column {
                id: menuColumn
                x: Tokens.space2
                y: Tokens.space2
                spacing: Tokens.space1
                ToneButton {
                    width: Math.max(implicitWidth, parent.width)
                    icon: "save"
                    text: Dive.profile ? I18n.tr("Save to this game again") : I18n.tr("Save to this game")
                    neutralColor: Colors.surfaceContainer
                    onClicked: {
                        Dive.saveProfile();
                        Dive.profileMenuOpen = false;
                    }
                }
                ToneButton {
                    width: Math.max(implicitWidth, parent.width)
                    visible: !!Dive.profile
                    icon: "restart_alt"
                    text: I18n.tr("Use the default")
                    neutralColor: Colors.surfaceContainer
                    onClicked: {
                        Dive.useDefault();
                        Dive.profileMenuOpen = false;
                    }
                }
            }
        }

        Spring {
            id: drawerFade
            spec: Motion.effectsFast
            target: Dive.drawerOpen && root.open ? 1 : 0
        }
        Spring {
            id: drawerPop
            spec: Motion.spatialFast
            target: Dive.drawerOpen && root.open ? 1 : 0.92
        }
        Rectangle {
            id: drawer
            anchors.horizontalCenter: parent.horizontalCenter
            y: bar.y + bar.height + Tokens.space3
            width: chips.implicitWidth + Tokens.space2 * 2
            height: chips.implicitHeight + Tokens.space2 * 2
            radius: Tokens.radiusCard
            color: Colors.surfaceContainer
            opacity: drawerFade.value
            scale: drawerPop.value
            transformOrigin: Item.Top
            visible: opacity > 0.01
            enabled: Dive.drawerOpen
            Accessible.role: Accessible.List
            Accessible.name: I18n.tr("Cards")
            // Clicks on it don't fall through to the background.
            MouseArea { anchors.fill: parent }

            Grid {
                id: chips
                anchors.centerIn: parent
                columns: 6
                spacing: Tokens.space1
                Repeater {
                    model: root.cards
                    ToneButton {
                        required property var modelData
                        readonly property bool on: { Dive.cards; return Dive.card(modelData.id).on; }
                        height: Tokens.chipHeight
                        icon: modelData.icon
                        iconSize: Tokens.iconXs
                        textStyle: "labelSm"
                        text: modelData.title
                        label: (on ? I18n.tr("Hide ") : I18n.tr("Show ")) + modelData.title
                        tone: on ? "secondary" : "neutral"
                        neutralColor: Colors.surfaceContainer
                        Accessible.checkable: true
                        Accessible.checked: on
                        onClicked: Dive.toggleCard(modelData.id)
                    }
                }
            }
        }
    }
}
