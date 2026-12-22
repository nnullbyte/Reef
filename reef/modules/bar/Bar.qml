import QtQuick
import QtQuick.Effects
import Quickshell
import Quickshell.Wayland
import Quickshell.Hyprland
import qs.theme
import qs.services
import qs.components
import qs.modules.lock
import qs.modules.island
import qs.modules
import qs.modules.search

// One bar component (SURFACES.md → Bar, Components; BarLayout): separate cays along one screen
// edge (the main bar's is per monitor: bottom, top, left or right), space-2 apart and space-2
// from the edge. Only the cays take input; the gaps between them click through to the desktop.
// Its strip is reserved by EdgeReserve, not here. One window per component; the screen-wide
// parts (power actions, search, the overview's backdrop) run only in the `primary` one.
// The cays sit in three zones (BarCays): start packs from the bar's start (left, or top on a
// side edge), end from its far end, center is centered on the bar. Positions come from each
// cay's target size and spring there (spatial-default), so a cay that grows pushes its
// neighbours with the same motion, and adding, removing or reordering one slides the others
// into place. A cay with nothing to show (an empty Flotsam, a Helm with no window) folds away.
// A Tide panel pushes the bar aside instead of covering it: along the top or bottom the cays
// slide in from the panel's edge by the panel's width, with the panel's own spring.
// On a side edge the cays stack, `space-2` from the edge; a Status menu grows the cay away
// from the screen edge, kept on the screen, moving the cays in its group along. Off the bottom
// edge search opens as a floating panel instead of growing out of the Navigator: at the
// bottom center of the screen, or dropping from under a top bar at the top center.
// On top, with the Island as a notch on this monitor, the center zone splits around it (the
// notch sits in the bar's line, like a menu bar's).
// Unified (bar.unified): one surface-container-low backdrop runs along the whole edge
// behind the cays, flush with the screen, with concave fillets where it meets the desktop;
// the cays sit on it centered across it, without shadows, and it reserves its own thickness.
// Tide panels push it like the cays. Frosted, only the backdrop is glass (at the lighter
// `frosted-backdrop`); the cays on it stay solid. It's drawn for the bottom (or left) edge in
// `canon` and mirrored onto the top (or right) one.
PanelWindow {
    id: root

    required property ShellScreen modelData
    // The component this window draws (BarLayout): its edge, look and cays.
    required property string compId
    screen: modelData
    readonly property string screenName: modelData?.name ?? ""
    // (The hidden host, with every bar removed: no cays, reserving nothing.)
    readonly property var comp: BarLayout.component(screenName, compId) ?? BarLayout.normalize({ id: compId, cays: ["|", "|"], reserve: false }, 0)
    // The component with the screen-wide parts (the power actions and the Pearl, search, the
    // overview's backdrop, keep-awake, Super+B): the one holding Home, else the main bar.
    readonly property bool primary: BarLayout.primary(screenName) === compId

    // bottom | top | left | right
    readonly property string edge: comp.edge
    readonly property bool vertical: edge === "left" || edge === "right"
    // full: the whole edge, three zones; fit: as long as its cays, one group at `align`.
    readonly property bool fitWidth: comp.width === "fit"
    // floating: space-2 off the edge, rounded all round; attached: flush, joined by fillets.
    readonly property bool floating: comp.attach === "floating"
    // Its cays: three zones split by "|" (BarCays.clean).
    readonly property var cayList: {
        const l = BarCays.clean(comp.cays);
        // The cay being made (services/Maker) shows on the bar it's for.
        if (Mods.previewId in Mods.cays && BarCays.targetId === compId)
            l.splice(l.indexOf("|"), 0, Mods.previewId);
        return l;
    }
    readonly property var zones: BarCays.zonesOf(cayList)
    readonly property var present: cayList.filter(id => id !== "|")
    function has(id) {
        return present.includes(id);
    }
    function zoneOf(id) {
        if (fitWidth)
            return present.includes(id) ? ({ start: "start", center: "center", end: "end" })[comp.align] : "";
        return zones.start.includes(id) ? "start" : zones.center.includes(id) ? "center" : zones.end.includes(id) ? "end" : "";
    }
    readonly property bool clockDocked: BarCays.dockedIn(cayList)
    // Its surface: theme (Look → Transparency), solid, frosted or clear. Read by the cays
    // (Cay.qml, through the window) and the backdrop.
    readonly property string cayStyle: dockStyle ? "bare" : comp.surface
    readonly property bool frostOn: comp.surface === "frosted" ? Performance.blur : comp.surface === "theme" ? Colors.frosted : false
    function backdropFill(c) {
        const q = Qt.color(c);
        if (comp.surface === "clear")
            return Qt.rgba(q.r, q.g, q.b, 0);
        if (comp.surface === "solid" || !frostOn)
            return comp.surface === "theme" ? Colors.chromeBackdrop(c) : c;
        return Qt.rgba(q.r, q.g, q.b, q.a * Tokens.frostedBackdropOpacity);
    }

    anchors {
        top: root.edge !== "bottom"
        bottom: root.edge !== "top"
        left: root.edge !== "right"
        right: root.edge !== "left"
    }
    // The surface is as big as the screen so a cay can grow out of it (a Status menu, search)
    // without resizing it: on a resize Hyprland sends the pointer a leave and no enter until
    // it moves, so a menu under a still pointer would close and reopen in a loop. Only the
    // cays take input, and the exclusive zone stays the bar's thickness.
    implicitHeight: (modelData?.height ?? 0)
    implicitWidth: (modelData?.width ?? 0)
    // Unified and Dock both put one backdrop behind the cays; Dock's is taller, a squircle,
    // and its cays sit bare on it (Cay.qml reads `cayStyle`) with the Apps tiles large.
    readonly property bool unified: comp.style !== "separate"
    readonly property bool dockStyle: comp.style === "dock"
    // The line the cays sit in, on a Dock-style bar (0 otherwise; Dock.qml reads it).
    readonly property real dockLine: dockStyle ? Tokens.barDockLine : 0
    // Its Height: everything along the edge (the backdrop and the cays, what grows out of them)
    // is laid out at Regular size in `backLayer` and `layer`, which scale it by this. Sizes and
    // places below are in those layers' units unless they say px.
    readonly property real cayScale: BarLayout.scaleOf(comp)
    // Read by text, icon glyphs and app icons in this window (StyledText, Icon, AppIcon): drawn
    // scaled, text renders as distance fields and icons are asked for at the scaled size, so
    // a Compact or Large bar stays as sharp as a Regular one.
    readonly property bool scaledContent: cayScale !== 1
    readonly property real contentScale: cayScale
    readonly property real lw: width / cayScale
    readonly property real lh: height / cayScale
    function win(r) {
        return Qt.rect(r.x * cayScale, r.y * cayScale, r.width * cayScale, r.height * cayScale);
    }
    // The strip the component takes and the cays' distance from the screen edge.
    readonly property real thickness: BarLayout.rawThickness(comp)
    readonly property real thicknessPx: BarLayout.thickness(comp)
    readonly property real edgeGap: BarLayout.edgeGap(comp)
    readonly property real length: vertical ? lh : lw
    // How far the cays reach across the bar from the screen edge (their springs as drawn): the
    // power actions' taller cay, and on a side edge a Status menu growing the cay out. The
    // unified backdrop bulges out around such a cay (Bulge below); edit mode slides it away.
    readonly property real backdropReach: {
        let r = 0;
        for (const id of root.present) {
            const c = itemOf(id);
            if (!c || !c.visible || c.opacity < 0.01)
                continue;
            if (!vertical && c === status)
                continue;
            if (c === navigator && searching && !floatSearch)
                continue;
            r = Math.max(r, vertical ? c.width : c.height);
        }
        return Math.max(thickness, r + edgeGap * 2);
    }
    // It reserves nothing itself: EdgeReserve does, once per edge (two surfaces reserving the
    // same edge would stack), and this full-screen surface ignores every reservation.
    exclusionMode: ExclusionMode.Ignore
    color: "transparent"
    WlrLayershell.layer: WlrLayer.Top
    WlrLayershell.namespace: "reef-bar"

    // Keyboard access (Super+B): Tab between controls, Enter/Space to activate,
    // Escape, Super+B again or a click elsewhere to leave.
    property bool keyboardActive: false
    // Search (the Navigator cay grown into the search panel) takes the keyboard.
    readonly property bool searching: primary && navigator.searching
    // Power actions (Ctrl+Alt+Delete): the Navigator re-forms into them over a heavy
    // scrim with the Pearl; the other cays step aside. They take the keyboard.
    readonly property bool power: primary && navigator.power
    // The power actions are open on this monitor: another component steps away under them.
    readonly property bool screenPower: PanelState.panel === "power" && PanelState.screenName === screenName
    Spring {
        id: awayFade
        spec: Motion.effectsDefault
        target: !root.primary && root.screenPower ? 0 : 1
    }
    Binding {
        target: root.contentItem
        property: "opacity"
        value: awayFade.value
        when: !root.primary
    }
    // A quick menu opened by hovering takes the keyboard only when clicked (OnDemand),
    // so it never steals typing from the focused app.
    // The app menu (right-click a Dock tile or an app in search) takes it while open.
    readonly property bool cayMenuOpen: status.menuOpen || (flotsamSlot.item?.menuOpen ?? false) || menuSlots.some(c => c.item?.menuOpen ?? false)
    // The cays that grow into a quick menu (MenuCay).
    readonly property var menuSlots: [clockSlot, menuSlot, wifiSlot, bluetoothSlot, soundSlot, batterySlot, notificationsSlot, keyboardSlot, powerSlot]
    WlrLayershell.keyboardFocus: keyboardActive || searching || power ? WlrKeyboardFocus.Exclusive
        : cayMenuOpen ? WlrKeyboardFocus.OnDemand : WlrKeyboardFocus.None

    onSearchingChanged: {
        if (searching)
            focusSearch.restart();
    }
    onPowerChanged: {
        if (power) {
            // The Pearl grows out of this monitor's Island (MOTION.md → Island → Pearl).
            pearlFrom = IslandState.bodyRect(screenName, width);
            pearlHandedOff = false;
            IslandState.pearlScreen = screenName;
            pearlForm.target = 1;
            focusPower.restart();
        } else {
            pearlForm.target = 0;
        }
    }
    Timer {
        id: focusPower
        interval: 1
        onTriggered: navigator.focusPower()
    }
    // Give the surface a moment to receive keyboard focus before typing goes into it.
    Timer {
        id: focusSearch
        interval: 1
        onTriggered: root.floatSearch ? floatingSearchView.open() : navigator.focusSearch()
    }

    Connections {
        target: Actions
        function onFocusBarRequested() {
            if (!root.primary || Monitors.showing("bar") !== root.screenName)
                return;
            root.keyboardActive = !root.keyboardActive;
            if (root.keyboardActive)
                focusFirst.restart();
        }
    }

    // Give the surface a moment to receive keyboard focus before moving into it.
    // The focus grab is armed only after that, or Hyprland clears it at once.
    Timer {
        id: focusFirst
        interval: 1
        onTriggered: {
            keys.nextItemInFocusChain(true)?.forceActiveFocus();
            armGrab.restart();
        }
    }

    Timer {
        id: armGrab
        interval: 150
        onTriggered: grab.armed = root.wantsGrab
    }

    // Typing in a menu (a Wi-Fi password) holds it open until a click elsewhere.
    readonly property bool wantsGrab: keyboardActive || searching || power || status.holdOpen || menuOut !== "" || (flotsamSlot.item?.menuOpen ?? false)
    onWantsGrabChanged: wantsGrab ? armGrab.restart() : (grab.armed = false)

    Item {
        id: keys
        anchors.fill: parent
        focus: true
    }

    // Escape closes search or a cay's menu first, then leaves the bar.
    Shortcut {
        sequence: "Escape"
        enabled: root.keyboardActive || root.searching || root.power || root.cayMenuOpen
        onActivated: {
            if (flotsamSlot.item?.menuOpen)
                flotsamSlot.item.closeMenu();
            else if (root.searching || root.power || root.cayMenuOpen)
                PanelState.closeAll();
            else
                root.keyboardActive = false;
        }
    }

    // Clicking anywhere outside the bar gives the keyboard back and closes a menu.
    HyprlandFocusGrab {
        id: grab
        // A click in a context menu it opened (the menu host) is inside.
        windows: [root].concat(ContextMenus.hosts[root.screenName] ? [ContextMenus.hosts[root.screenName]] : [])
        active: root.wantsGrab && armed
        property bool armed: false
        onCleared: {
            root.keyboardActive = false;
            if (root.menuOut !== "")
                ContextMenus.hide();
            flotsamSlot.item?.closeMenu();
            if (root.cayMenuOpen || root.searching || root.power)
                PanelState.closeAll();
        }
    }

    // ── Tide panels push the bar ───────────────────────────────
    // The control center opens from the right, or from the left beside a right-edge bar; it
    // only meets (and pushes) a bar along the top or bottom.
    // It pushes only when every cay still fits beside it (pushRoom); otherwise the panel covers
    // the bar as with the setting off, and the editor says why (BarCays.noPushRoom).
    readonly property bool pushable: Config.options.bar.panelsPushBar && PanelState.screenName === screenName && !vertical && pushRoom
    Spring {
        id: endInset
        spec: Motion.spatialDefault
        target: root.pushable && PanelState.panel === "controlCenter" ? Tokens.panelWidth / root.cayScale : 0
    }
    // The edit island (EditMode.qml) takes the bar's place: the bar slides off its edge,
    // except while the bar itself or the wallpaper is being edited.
    readonly property bool editHidden: PanelState.barEditHidden(screenName)
    Spring {
        id: editHide
        spec: Motion.spatialDefault
        target: root.editHidden || root.hidesNow ? root.backdropReach + Tokens.radiusXl + Tokens.space4 : 0
    }

    // ── visibility ──────────────────────────────────────────────
    // windows: slides off its edge while this monitor's workspace has windows; auto: always
    // off until pointed at. Pointing at its edge (the reveal strip) for island-reveal-delay
    // brings it back; it leaves island-hide-delay after the pointer does. It stays while it's
    // being used (a menu, search, the keyboard) and while the bar is being edited.
    readonly property bool canHide: comp.visibility === "auto" || comp.visibility === "windows"
    readonly property bool windowsHere: Workspaces.windowCount(Workspaces.activeOn(screenName)) > 0
    property bool revealed: false
    readonly property bool inUse: keyboardActive || searching || power || cayMenuOpen || menuOut !== ""
        || (PanelState.panel === "editMode" && PanelState.screenName === screenName)
    readonly property bool hidesNow: canHide && (comp.visibility === "auto" || windowsHere) && !revealed && !inUse
    readonly property bool pointerIn: barHover.hovered
    onPointerInChanged: {
        if (pointerIn) {
            hideTimer.stop();
            if (!revealed)
                revealTimer.restart();
        } else {
            revealTimer.stop();
            if (revealed)
                hideTimer.restart();
        }
    }
    Timer {
        id: revealTimer
        interval: Tokens.islandRevealDelay
        onTriggered: root.revealed = root.pointerIn
    }
    Timer {
        id: hideTimer
        interval: Tokens.islandHideDelay
        onTriggered: if (!root.pointerIn) root.revealed = false
    }
    // Along the edge where it lives, while it can hide.
    Item {
        id: revealStrip
        parent: cayLayer
        readonly property rect r: !root.canHide ? Qt.rect(0, 0, 0, 0)
            : root.canonRect(root.vertical ? 0 : root.segStart, root.vertical ? root.segStart : root.lh - Tokens.islandRevealStrip,
                root.vertical ? Tokens.islandRevealStrip : root.segEnd - root.segStart, root.vertical ? root.segEnd - root.segStart : Tokens.islandRevealStrip)
        x: r.x
        y: r.y
        width: r.width
        height: r.height
    }

    // Keep awake also holds on monitors without an Island.
    IdleInhibitor {
        window: root
        enabled: root.primary && KeepAwake.active
    }

    // A light scrim dims the desktop behind search (it takes no input: a click on it
    // reaches the window below and the focus grab closes search).
    Rectangle {
        anchors.fill: parent
        color: Colors.scrim
        opacity: scrimFade.value * Tokens.scrimLightOpacity
        visible: opacity > 0.001
        Spring {
            id: scrimFade
            spec: Motion.effectsSlow
            target: root.searching ? 1 : 0
        }
    }

    // ── canonical frame ─────────────────────────────────────────
    // The backdrop is drawn as if the bar were on the bottom (or left) edge; on the top (or
    // right) edge the frame is mirrored. canonRect maps a rect between the two (both ways).
    function canonRect(x, y, w, h) {
        if (edge === "top")
            return Qt.rect(x, lh - y - h, w, h);
        if (edge === "right")
            return Qt.rect(lw - x - w, y, w, h);
        return Qt.rect(x, y, w, h);
    }
    // A fillet's solid corner, mirrored the same way.
    function canonCorner(c) {
        if (edge === "top")
            return c.replace("top", "@").replace("bottom", "top").replace("@", "bottom");
        if (edge === "right")
            return c.replace("Left", "@").replace("Right", "Left").replace("@", "Right");
        return c;
    }
    function itemCanon(c) {
        return canonRect(c.x, c.y, c.width, c.height);
    }

    // ── unified: one backdrop along the edge ────────────────────
    readonly property bool attachedFull: !floating && !fitWidth
    // A fit backdrop wraps its group (the cays' rest places, plus the backdrop's padding).
    readonly property var groupSpan: {
        if (!fitWidth)
            return [0, 0];
        let a = Infinity, b = -Infinity;
        for (const id in layout) {
            a = Math.min(a, layout[id]);
            b = Math.max(b, layout[id] + sizeOf(id));
        }
        return a === Infinity ? [length / 2, length / 2] : [a - Tokens.barUnifiedPadding, b + Tokens.barUnifiedPadding];
    }
    Spring {
        id: segA
        spec: Motion.spatialDefault
        target: root.groupSpan[0]
    }
    Spring {
        id: segB
        spec: Motion.spatialDefault
        target: root.groupSpan[1]
    }
    readonly property real segStart: fitWidth ? segA.value : (floating ? Tokens.space2 : 0) + sideA
    readonly property real segEnd: fitWidth ? segB.value : length - endInset.value - sideB - (floating ? Tokens.space2 : 0)
    // Bars along the left and right take their strip first (always-shown ones): a bar along the
    // top or bottom runs between them, its zones, backdrop and fit inside what they leave.
    readonly property real sideA: vertical ? 0 : BarLayout.shownCoverOn(screenName, "left") / cayScale
    readonly property real sideB: vertical ? 0 : BarLayout.shownCoverOn(screenName, "right") / cayScale
    readonly property real backdropRadius: dockStyle ? Tokens.barDockRadius
        : floating ? (thickness - Tokens.space2) / 2 : Math.min(Tokens.radiusXl, (thickness) / 2)
    Spring {
        id: unifiedFade
        spec: Motion.effectsDefault
        target: root.unified ? 1 : 0
    }
    Item {
        id: canon
        parent: backLayer
        anchors.fill: parent
        opacity: unifiedFade.value
        visible: opacity > 0.001
        transform: Scale {
            origin.x: canon.width / 2
            origin.y: canon.height / 2
            xScale: root.edge === "right" ? -1 : 1
            yScale: root.edge === "top" ? -1 : 1
        }

        Item {
            id: backdrop
            // Across the edge: the thickness, less the floating gap. Along it: the whole edge
            // (less the gaps at its ends, floating), or the fit group plus its padding.
            readonly property real inset: root.floating ? Tokens.space2 : 0
            readonly property real thickness: root.thickness - inset
            readonly property real length: root.vertical ? height : width
            x: root.vertical ? inset - editHide.value : root.segStart
            y: root.vertical ? root.segStart : root.lh - root.thickness + editHide.value
            width: root.vertical ? thickness : root.segEnd - root.segStart
            height: root.vertical ? root.segEnd - root.segStart : thickness

            RectangularShadow {
                anchors.fill: parent
                radius: root.backdropRadius
                offset.x: Colors.shadowFloat.x
                offset.y: Colors.shadowFloat.y
                blur: Colors.shadowFloat.blur
                color: Colors.shadowFloat.color
                cached: true
                visible: root.floating && !root.frostOn && root.comp.surface !== "clear"
            }
            // Floating: a pill. Attached and fit: square on the screen edge, rounded on its
            // inner side. Attached along the whole edge: square (the screen's corners round it).
            Rectangle {
                anchors.fill: parent
                readonly property real inner: root.fitWidth && !root.floating ? root.backdropRadius : 0
                radius: root.floating ? root.backdropRadius : 0
                topLeftRadius: root.floating ? root.backdropRadius : root.vertical ? 0 : inner
                topRightRadius: root.floating ? root.backdropRadius : inner
                bottomRightRadius: root.floating ? root.backdropRadius : root.vertical ? inner : 0
                bottomLeftRadius: root.floating ? root.backdropRadius : 0
                color: root.backdropFill(Colors.surfaceContainerLow)
            }
            // Where it meets the desktop, at both ends.
            // (A bulge that reaches an end takes that end's fillet out to its own edge.)
            // A fit one is joined to the screen edge beside its ends instead (like the Notch).
            EdgeFillet {
                id: startFillet
                x: root.fitWidth ? (root.vertical ? 0 : -width) : root.vertical ? parent.width : 0
                y: root.fitWidth ? (root.vertical ? -height : parent.height - height) : root.vertical ? 0 : -height
                corner: root.fitWidth ? (root.vertical ? "bottomLeft" : "bottomRight") : root.vertical ? "topLeft" : "bottomLeft"
                color: root.backdropFill(Colors.surfaceContainerLow)
                visible: !root.floating && !statusBulge.atStart && !navigatorBulge.atStart
            }
            EdgeFillet {
                id: endFillet
                x: root.fitWidth ? (root.vertical ? 0 : parent.width) : root.vertical ? parent.width : parent.width - width
                y: root.fitWidth ? (root.vertical ? parent.height : parent.height - height) : root.vertical ? parent.height - height : -height
                corner: root.fitWidth ? (root.vertical ? "topLeft" : "bottomLeft") : root.vertical ? "bottomLeft" : "bottomRight"
                color: root.backdropFill(Colors.surfaceContainerLow)
                visible: !root.floating && !statusBulge.atEnd && !navigatorBulge.atEnd
            }

            // Only the part of the backdrop around a cay that reaches further out grows with it.
            // (Only on a backdrop attached along the whole edge.)
            Bulge {
                id: statusBulge
                cay: status
                active: root.vertical && root.attachedFull
            }
            Bulge {
                id: navigatorBulge
                cay: navigator
                active: !(navigator.searching && !root.floatSearch) && root.attachedFull
            }
        }
    }

    // A bulge of the unified backdrop around one cay: as long as the cay plus the edge gap on
    // both sides, as deep as the cay reaches past the backdrop, with radius-xl outer corners
    // and concave fillets where it leaves the backdrop. Touching an end of the bar, its corner
    // there runs flush along the screen edge and flares out instead. Drawn beside the backdrop,
    // never over it, so a frosted (translucent) one doesn't double. Coordinates are the
    // backdrop's in the canonical frame; "along" runs down a side bar or across the bottom one.
    // Depths under a pixel are rounding, not a bulge.
    component Bulge: Item {
        id: bulge
        property Item cay
        property bool active: true
        readonly property color fill: root.backdropFill(Colors.surfaceContainerLow)
        readonly property real thickness: backdrop.thickness
        readonly property rect cr: cay ? root.itemCanon(cay) : Qt.rect(0, 0, 0, 0)
        readonly property real outer: !cay ? 0 : root.vertical ? cr.x - backdrop.x + cr.width + root.edgeGap
            : backdrop.y + backdrop.height - cr.y + root.edgeGap
        readonly property real depth: active && cay && cay.visible && cay.opacity > 0.01 && outer - thickness >= 1 ? outer - thickness : 0
        readonly property real u0: !cay ? 0 : Math.max(0, (root.vertical ? cr.y - backdrop.y : cr.x - backdrop.x) - root.edgeGap)
        readonly property real u1: !cay ? 0 : Math.min(backdrop.length, (root.vertical ? cr.y - backdrop.y + cr.height : cr.x - backdrop.x + cr.width) + root.edgeGap)
        readonly property real len: Math.max(0, u1 - u0)
        readonly property bool shown: depth > 0.5 && len > 0.5
        readonly property bool atStart: shown && u0 < 0.5
        readonly property bool atEnd: shown && u1 > backdrop.length - 0.5
        readonly property real f: Math.min(Tokens.radiusXl, depth)
        readonly property real r: Math.min(Tokens.radiusXl, depth, len / 2)
        // The bulge itself, in the backdrop's coordinates.
        readonly property rect area: root.vertical ? Qt.rect(thickness, u0, depth, len) : Qt.rect(u0, -depth, len, depth)
        readonly property alias fillA: fillA
        readonly property alias fillB: fillB
        readonly property alias flare: flare
        visible: shown

        Item {
            x: bulge.area.x
            y: bulge.area.y
            width: bulge.area.width
            height: bulge.area.height
            clip: true
            // Rounded all round, with the corners that mustn't be clipped away.
            Rectangle {
                x: root.vertical ? -bulge.r : (bulge.atStart ? -bulge.r : 0)
                y: root.vertical ? (bulge.atStart ? -bulge.r : 0) : 0
                width: parent.width + bulge.r * (root.vertical ? 1 : (bulge.atStart ? 1 : 0) + (bulge.atEnd ? 1 : 0))
                height: parent.height + bulge.r * (root.vertical ? (bulge.atStart ? 1 : 0) + (bulge.atEnd ? 1 : 0) : 1)
                radius: bulge.r
                color: bulge.fill
            }
        }
        // Where it leaves the backdrop, at each side.
        EdgeFillet {
            id: fillA
            visible: !bulge.atStart
            size: bulge.f
            x: root.vertical ? bulge.thickness : bulge.u0 - size
            y: root.vertical ? bulge.u0 - size : -size
            corner: root.vertical ? "bottomLeft" : "bottomRight"
            color: bulge.fill
        }
        EdgeFillet {
            id: fillB
            visible: !bulge.atEnd
            size: bulge.f
            x: root.vertical ? bulge.thickness : bulge.u1
            y: root.vertical ? bulge.u1 : -size
            corner: root.vertical ? "topLeft" : "bottomLeft"
            color: bulge.fill
        }
        // At an end of the bar: the backdrop's own fillet, out at the bulge's edge.
        EdgeFillet {
            id: flare
            visible: bulge.atStart || bulge.atEnd
            x: root.vertical ? bulge.thickness + bulge.depth : (bulge.atStart ? 0 : backdrop.length - size)
            y: root.vertical ? (bulge.atStart ? 0 : backdrop.length - size) : -bulge.depth - size
            corner: root.vertical ? (bulge.atStart ? "topLeft" : "bottomLeft") : (bulge.atStart ? "bottomLeft" : "bottomRight")
            color: bulge.fill
        }
    }
    // Window rects of the backdrop's parts, for the blur.
    function backdropRect(x, y, w, h) {
        return canonRect(backdrop.x + x, backdrop.y + y, w, h);
    }
    function bulgeArea(b) {
        return root.vertical ? backdropRect(b.thickness - b.r, b.u0, b.depth + b.r, b.len)
            : backdropRect(b.u0, -b.depth, b.len, b.depth + b.r);
    }
    function filletAt(f) {
        const r = backdropRect(f.x, f.y, f.size, f.size);
        return Qt.point(r.x, r.y);
    }

    // ── behind the overview and edit mode ───────────────────────
    // The overview's background is drawn here, across the whole screen: one light scrim and
    // one compositor blur, under the overview's own surface (which then draws only its
    // cards) and under the cays. Two surfaces each blurring their own part left a seam at
    // the bar's edge, since a blur can't see past its region. The overview drives
    // overviewDim and overviewBlurred (Overview.qml). Edit mode's dim (no blur) covers the
    // bar's strip, matching the desktop's edit scrim beside it frame by frame (Desktop.qml).
    property real overviewDim: 0
    property bool overviewBlurred: false
    Spring {
        id: editDim
        spec: Motion.effectsSlow
        target: root.editHidden ? 1 : 0
    }
    Rectangle {
        id: overviewBackdrop
        anchors.fill: parent
        color: Colors.scrim
        opacity: root.overviewDim * Tokens.scrimLightOpacity
        visible: opacity > 0.001
    }
    // (Drawn by the component that reserves this edge, across what's reserved.)
    Rectangle {
        id: editStrip
        readonly property real depth: BarLayout.reserve(root.screenName, root.edge)
        readonly property rect r: BarLayout.reserver(root.screenName, root.edge) !== root.compId ? Qt.rect(0, 0, 0, 0)
            : root.edge === "bottom" ? Qt.rect(0, root.height - depth, root.width, depth)
            : root.edge === "top" ? Qt.rect(0, 0, root.width, depth)
            : root.edge === "left" ? Qt.rect(0, 0, depth, root.height)
            : Qt.rect(root.width - depth, 0, depth, root.height)
        x: r.x
        y: r.y
        width: r.width
        height: r.height
        color: Colors.scrim
        opacity: editDim.value * Tokens.editScrimOpacity
        visible: opacity > 0.001
    }
    Item {
        id: overviewBlur
        width: root.overviewBlurred ? root.width : 0
        height: root.overviewBlurred ? root.height : 0
    }

    // ── power actions: heavy scrim, the Pearl, time and date ────────
    // While the lock takes its picture of the desktop, none of it (nor the Navigator's
    // power form) is drawn, so the lock screen's blur shows the desktop, not the menu.
    readonly property bool hideForLock: Lock.capturing && (power || pearlOut || powerFade.value > 0.001)
    Spring {
        id: powerFade
        spec: Motion.effectsSlow
        target: root.power ? 1 : 0
    }
    Spring {
        id: powerContent
        spec: Motion.effectsDefault
        target: root.power ? 1 : 0
    }
    // The scheme-tinted heavy scrim over a blur of the desktop (the compositor blurs what's
    // behind the bar's surface while the power actions are open).
    Rectangle {
        anchors.fill: parent
        color: Colors.scrimHeavy
        opacity: root.hideForLock ? 0 : powerFade.value
        visible: opacity > 0.001
    }
    Item {
        id: powerBlur
        width: root.power && Performance.blur && !root.hideForLock ? root.width : 0
        height: root.power && Performance.blur && !root.hideForLock ? root.height : 0
    }
    readonly property rect bounds: Qt.rect(0, 0, width, height)
    // Blur: behind the power actions and the overview strip, and, frosted, behind exactly
    // the cays (not on the unified bar, where they're solid), the app menu and the unified
    // backdrop with its fillets.
    BackgroundEffect.blurRegion: Region {
        Region { item: powerBlur }
        Region { item: overviewBlur }
        FrostRegion {
            bounds: root.bounds
            frost: root.frostOn
            shown: canon.visible && canon.opacity > 0.5
            area: root.win(root.backdropRect(0, 0, backdrop.width, backdrop.height))
            cornerRadius: (root.floating || root.fitWidth ? root.backdropRadius : 0) * root.cayScale
        }
        FrostRegion {
            bounds: root.bounds
            shown: canon.visible && canon.opacity > 0.5 && statusBulge.shown
            area: root.win(root.bulgeArea(statusBulge))
            cornerRadius: statusBulge.r * root.cayScale
        }
        FrostRegion {
            bounds: root.bounds
            shown: canon.visible && canon.opacity > 0.5 && navigatorBulge.shown
            area: root.win(root.bulgeArea(navigatorBulge))
            cornerRadius: navigatorBulge.r * root.cayScale
        }
        BackdropFillet { fillet: statusBulge.fillA; on: statusBulge.shown }
        BackdropFillet { fillet: statusBulge.fillB; on: statusBulge.shown }
        BackdropFillet { fillet: statusBulge.flare; on: statusBulge.shown }
        BackdropFillet { fillet: navigatorBulge.fillA; on: navigatorBulge.shown }
        BackdropFillet { fillet: navigatorBulge.fillB; on: navigatorBulge.shown }
        BackdropFillet { fillet: navigatorBulge.flare; on: navigatorBulge.shown }
        BackdropFillet { fillet: startFillet; on: true }
        BackdropFillet { fillet: endFillet; on: true }
        CayFrost { cay: dock }
        CayFrost { cay: navigator }
        CayFrost { cay: workspaces }
        CayFrost { cay: spotlight }
        CayFrost { cay: status }
        CayFrost { cay: clockSlot }
        CayFrost { cay: flotsamSlot }
        CayFrost { cay: helmSlot }
        CayFrost { cay: sonarSlot }
        CayFrost { cay: lagoonSlot }
        CayFrost { cay: shantySlot }
        CayFrost { cay: menuSlot }
        CayFrost { cay: wifiSlot }
        CayFrost { cay: bluetoothSlot }
        CayFrost { cay: soundSlot }
        CayFrost { cay: batterySlot }
        CayFrost { cay: notificationsSlot }
        CayFrost { cay: keyboardSlot }
        CayFrost { cay: powerSlot }
        Region { regions: modFrost.instances }
        // The floating search: its rounded end, its square half on the edge and the two fillets.
        FrostRegion {
            bounds: root.bounds
            shown: floatingSearch.visible && floatingSearch.opacity > 0.5
            area: Qt.rect(floatingSearch.x, floatingSearch.y, floatingSearch.width, floatingSearch.height)
            cornerRadius: floatingSearch.corner
        }
        FrostRegion {
            bounds: root.bounds
            shown: floatingSearch.visible && floatingSearch.opacity > 0.5 && floatingSearch.attached
            area: Qt.rect(floatingSearch.x, floatingSearch.y + floatingSearch.height / 2, floatingSearch.width, floatingSearch.height / 2)
        }
        FilletRegion {
            bounds: root.bounds
            shown: floatingSearch.visible && floatingSearch.opacity > 0.5 && floatingSearch.attached
            at: Qt.point(floatingSearch.x + searchFilletLeft.x, floatingSearch.y + searchFilletLeft.y)
            corner: searchFilletLeft.corner
            size: searchFilletLeft.size
        }
        FilletRegion {
            bounds: root.bounds
            shown: floatingSearch.visible && floatingSearch.opacity > 0.5 && floatingSearch.attached
            at: Qt.point(floatingSearch.x + searchFilletRight.x, floatingSearch.y + searchFilletRight.y)
            corner: searchFilletRight.corner
            size: searchFilletRight.size
        }
    }
    // A fillet of the unified backdrop, mapped out of the canonical frame.
    component BackdropFillet: FilletRegion {
        property Item fillet
        property bool on: true
        bounds: root.bounds
        frost: root.frostOn
        shown: on && canon.visible && canon.opacity > 0.5 && fillet.visible
        at: Qt.point(root.filletAt(fillet).x * root.cayScale, root.filletAt(fillet).y * root.cayScale)
        corner: root.canonCorner(fillet.corner)
        size: fillet.size * root.cayScale
    }
    // A separate cay's glass (not on the unified bar, where the cays are solid).
    component CayFrost: FrostRegion {
        property Item cay
        bounds: root.bounds
        frost: root.frostOn
        shown: !root.unified && cay.visible && cay.opacity > 0.5 && cay.width > 0.5
        area: root.win(Qt.rect(cay.x, cay.y, cay.width, cay.height))
        cornerRadius: cay.shapeRadius * root.cayScale
    }

    // A click on the scrim closes the power actions.
    MouseArea {
        id: powerInput
        width: root.power ? root.width : 0
        height: root.power ? root.height : 0
        onClicked: PanelState.closeAll()
    }
    // Centered in the space the bar leaves.
    Row {
        id: powerRow
        x: Tokens.powerClockInset + (root.edge === "left" ? root.thicknessPx : 0)
        y: (root.edge === "top" ? root.thicknessPx : 0) + (root.height - (root.vertical ? 0 : root.thicknessPx) - height) / 2
        spacing: Tokens.powerClockGap
        opacity: root.hideForLock ? 0 : powerContent.value
        visible: opacity > 0.01

        // Where the Pearl lands (it's drawn below, so it can fly in from the Island).
        Item {
            id: pearlSlot
            anchors.verticalCenter: parent.verticalCenter
            width: Tokens.powerClockSize
            height: Tokens.powerClockSize
        }
        Column {
            anchors.verticalCenter: parent.verticalCenter
            spacing: Tokens.cayPaddingTight
            StyledText {
                style: "numeralLg"
                text: Time.time
            }
            StyledText {
                style: "bodyLg"
                text: I18n.date(Time.now, "dddd, d MMMM") + (Battery.present ? " · " + I18n.tr("battery %1", Battery.percent) : "")
            }
        }
    }

    // ── the Pearl, out of the Island ────────────────────────────
    // Where the clock was: its face, or the Island's main activity. 0 = the Island's body,
    // 1 = in its slot. Opening drops it there on spatial-bouncy as the pill rounds into the
    // Pearl; closing folds it back into the Island (spatial-default), which then returns.
    // Locking from here hands it to the lock screen, which carries on from where it is.
    property var pearlFrom: ({ x: 0, y: 0, w: 0, h: 0 })
    property bool pearlHandedOff: false
    Spring {
        id: pearlForm
        spec: root.power ? Motion.spatialBouncy : Motion.spatialDefault
        target: 0
    }
    Spring {
        id: pearlContent
        spec: Motion.effectsDefault
        target: pearlForm.target === 1 && pearlForm.value > 0.75 ? 1 : 0
    }
    // Out until it has folded back; then the Island shows again.
    readonly property bool pearlOut: power || pearlForm.running || pearlForm.value > 0.001
    onPearlOutChanged: {
        if (!pearlOut && IslandState.pearlScreen === screenName)
            IslandState.pearlScreen = "";
    }
    Connections {
        target: Lock
        function onAboutToLock() {
            // The lock's islands grow out of these cays (screen coordinates: the surface
            // covers the monitor).
            const r = c => c.visible && c.width > 0.5 ? { x: c.x * root.cayScale, y: c.y * root.cayScale, w: c.width * root.cayScale, h: c.height * root.cayScale } : null;
            const from = Object.assign({}, Lock.barFrom);
            const mine = {};
            for (const [id, c] of [["dock", dock], ["navigator", navigator], ["status", status]])
                if (root.has(id))
                    mine[id] = r(c);
            from[root.screenName] = Object.assign({}, from[root.screenName] ?? {}, mine);
            Lock.barFrom = from;
            if (!root.primary || !powerPearl.visible)
                return;
            Lock.handoff = { screen: root.screenName, x: powerPearl.x, y: powerPearl.y, w: powerPearl.width, h: powerPearl.height };
            root.pearlHandedOff = true;
        }
    }

    Pearl {
        id: powerPearl

        readonly property real t: pearlForm.value
        readonly property real placeX: powerRow.x + pearlSlot.x
        readonly property real placeY: powerRow.y + pearlSlot.y

        x: root.pearlFrom.x + (placeX - root.pearlFrom.x) * t
        y: root.pearlFrom.y + (placeY - root.pearlFrom.y) * t
        width: root.pearlFrom.w + (Tokens.powerClockSize - root.pearlFrom.w) * t
        height: root.pearlFrom.h + (Tokens.powerClockSize - root.pearlFrom.h) * t
        visible: root.pearlOut && !root.pearlHandedOff
        opacity: root.hideForLock ? 0 : 1

        activity: Config.options.lock.activity
        resting: pearlForm.target !== 1
        spec: pearlForm.spec
        islandTint: 1 - pearlForm.value
        contentOpacity: pearlContent.value
        travel: pearlForm.velocity * (placeY - root.pearlFrom.y)
    }

    mask: Region {
        Region { item: powerInput }
        Region { item: revealStrip }
        Region { item: root.unified && !root.hidesNow ? backdropInput : null }
        Region { item: dock.visible && root.fits("dock") ? dockMask : null }
        Region { item: navigator.visible ? navigator : null }
        Region { item: floatingSearch }
        Region { item: workspaces.visible && root.fits("workspaces") ? workspaces : null }
        Region { item: spotlight.visible && root.fits("spotlight") ? spotlight : null }
        Region { item: status.visible ? status : null }
        Region { item: root.fits("clock") ? clockSlot : null }
        Region { item: root.fits("flotsam") ? flotsamSlot : null }
        Region { item: root.fits("helm") ? helmSlot : null }
        Region { item: root.fits("sonar") ? sonarSlot : null }
        Region { item: root.fits("lagoon") ? lagoonSlot : null }
        Region { item: root.fits("shanty") ? shantySlot : null }
        Region { item: root.fits("menu") ? menuSlot : null }
        Region { item: root.fits("wifi") ? wifiSlot : null }
        Region { item: root.fits("bluetooth") ? bluetoothSlot : null }
        Region { item: root.fits("sound") ? soundSlot : null }
        Region { item: root.fits("battery") ? batterySlot : null }
        Region { item: root.fits("notifications") ? notificationsSlot : null }
        Region { item: root.fits("keyboard") ? keyboardSlot : null }
        Region { item: root.fits("power") ? powerSlot : null }
        Region { item: root.fits("spacer") ? spacerSlot1 : null }
        Region { item: root.fits("spacer2") ? spacerSlot2 : null }
        Region { item: root.fits("spacer3") ? spacerSlot3 : null }
        Region { regions: modMasks.instances }
    }

    // ── placing the cays ────────────────────────────────────────
    // Every cay by id: the built-in ones, and the loaded ones (built only while on the bar).
    readonly property var slots: ({
            dock: dock, navigator: navigator, workspaces: workspaces, spotlight: spotlight, status: status,
            clock: clockSlot, flotsam: flotsamSlot, helm: helmSlot, sonar: sonarSlot, lagoon: lagoonSlot,
            shanty: shantySlot, spacer: spacerSlot1, spacer2: spacerSlot2, spacer3: spacerSlot3,
            menu: menuSlot, wifi: wifiSlot, bluetooth: bluetoothSlot, sound: soundSlot, battery: batterySlot, notifications: notificationsSlot, keyboard: keyboardSlot, power: powerSlot
        })
    // Mods' cays on this bar (Mods.cays), each in a slot of its own (modSlots).
    readonly property var modIds: present.filter(id => id in Mods.cays)
    property var modItems: ({})
    function itemOf(id) {
        return slots[id] ?? modItems[id] ?? null;
    }
    // In the bar's line right now: listed, with something to show. For the power actions
    // everything but the Navigator and Status steps aside.
    function inLayout(id) {
        const c = itemOf(id);
        if (id === "navigator" && power)
            return true;
        if (!c || !root.has(id))
            return false;
        if (power && id !== "navigator" && id !== "status")
            return false;
        if (id === "clock" && root.clockDocked)
            return false;
        if (id === "dock")
            return Apps.dock.length > 0;
        return !c.empty;
    }
    // The length a cay keeps in the bar's line. On a side edge a Status menu stretches the
    // cay's column, so the cays in its group move along to stay in view; search grows out of
    // the Navigator only along the bottom.
    function sizeOf(id) {
        const c = itemOf(id);
        if (!vertical)
            return c.targetWidth;
        return id === "navigator" ? c.restHeight : c.targetHeight;
    }
    // On top, a notch in this monitor's bar line: the center zone splits around it.
    readonly property real centerGap: {
        if (edge !== "top")
            return 0;
        const w = IslandState.notchSlots[screenName] ?? 0;
        return w > 0 ? (w + Tokens.space2 * 2) / cayScale : 0;
    }
    // On top, a notch at Left or Right: that end of the line is its, up to its far fillet and
    // space-2 (layer units; the whole length when there's none).
    readonly property var notchSide: edge === "top" ? (IslandState.notchSides[screenName] ?? null) : null
    readonly property real notchStart: notchSide?.place === "left" ? notchSide.x1 / cayScale + Tokens.space2 : 0
    readonly property real notchEnd: notchSide?.place === "right" ? notchSide.x0 / cayScale - Tokens.space2 : length
    readonly property real notchSideRoom: Math.max(0, notchStart - sideA - endPad) + Math.max(0, length - endPad - sideB - notchEnd)
    // Which cays fit: the bar's length less its ends, the control center's push and the notch,
    // shared by the cays and the space-2 between them. When they don't all fit, cays fold away
    // until the rest do, most optional first: mods' cays, Spacers, Shanty, Sonar, Helm, Lagoon, Flotsam,
    // the single-purpose cays (Keyboard, Power, Date, Notifications, Sound, Bluetooth, Battery,
    // Wi-Fi), the System Menu, Spotlight, the Clock, Workspaces, the Dock. The Navigator and
    // Status always stay (Status unless everything in it has its own cay). Nothing overlaps.
    readonly property var foldOrder: ["spacer3", "spacer2", "spacer", "shanty", "sonar", "helm", "lagoon", "flotsam",
        "keyboard", "power", "notifications", "sound", "bluetooth", "battery", "wifi", "menu", "spotlight", "clock", "workspaces", "dock"]
    // Measured at rest only: while a menu, search or the power actions grow a cay, the last
    // fit holds (a menu opening never folds its neighbours away).
    property var fit: ({ shown: [], folded: [], free: 0, sizes: {} })
    Binding {
        target: root
        property: "fit"
        value: root.fitNow
        when: !root.cayMenuOpen && !root.power && !root.searching && !dock.magnifying && dock.reachOut === 0
        restoreMode: Binding.RestoreNone
    }
    // How far the first and last cay keep from the ends of the edge: space-2, and inside a
    // floating (or fit) unified backdrop its padding too.
    readonly property real endPad: unified && (floating || fitWidth) ? Tokens.space2 + Tokens.barUnifiedPadding : Tokens.space2
    readonly property var fitNow: {
        const pad = Tokens.space2;
        const ids = root.present.filter(inLayout);
        const sizes = {};
        for (const id of ids)
            sizes[id] = sizeOf(id);
        // Measured without the control center's push: opening it never folds cays away.
        const avail = length - endPad * 2 - sideA - sideB - (fitWidth ? 0 : centerGap) - notchSideRoom;
        const used = l => l.reduce((t, id) => t + sizes[id] + pad, 0);
        const out = [];
        let shown = ids.slice();
        for (const id of modIds.concat(foldOrder)) {
            if (used(shown) <= avail + pad)
                break;
            if (shown.includes(id)) {
                shown = shown.filter(x => x !== id);
                out.push(id);
            }
        }
        return { shown: shown, folded: out, free: Math.max(0, avail + pad - used(shown)), sizes: sizes };
    }
    function fits(id) {
        return !fit.folded.includes(id);
    }
    // Whether the cays (as they fit at rest) still fit with the control center beside them:
    // the start zone stays, the center zone may slide toward it, the end zone packs from the
    // panel's edge. A notch keeps the center zone where it is.
    readonly property bool pushRoom: {
        if (vertical)
            return true;
        if (fitWidth)
            return fit.free >= Tokens.panelWidth / cayScale;
        const pad = Tokens.space2;
        const zones = root.zones;
        const shown = id => fit.shown.includes(id) && fit.sizes[id] !== undefined;
        const span = l => l.reduce((t, id, i) => t + fit.sizes[id] + (i > 0 ? pad : 0), 0);
        const start = zones.start.filter(shown), center = zones.center.filter(shown), end = zones.end.filter(shown);
        const startEnd = Math.max(sideA, notchStart - pad) + (start.length > 0 ? pad + span(start) + pad : pad);
        const endStart = length - sideB - pad - Tokens.panelWidth / cayScale - (end.length > 0 ? span(end) + pad : 0);
        if (centerGap > 0) {
            const right = center.slice(Math.ceil(center.length / 2));
            return length / 2 + centerGap / 2 + (right.length > 0 ? span(right) + pad : 0) <= endStart + 0.5;
        }
        return startEnd + span(center) <= endStart + 0.5;
    }
    onPushRoomChanged: reportRoom.restart()
    onFitChanged: reportRoom.restart()
    // Reported a moment later, so a burst of springs settles into one report.
    Timer {
        id: reportRoom
        interval: 200
        onTriggered: {
            const sizes = {};
            for (const id in root.fit.sizes)
                sizes[id] = Math.round(root.fit.sizes[id]);
            BarCays.report(root.roomKey, root.fit.free, root.vertical, sizes, root.fit.folded, root.pushRoom);
        }
    }
    readonly property string roomKey: screenName + "/" + compId

    // The tour's last coach mark points at a cay in this monitor's first bar: the clock or
    // Status, else the last one shown (screen coordinates: the surface covers the monitor).
    readonly property var _tourCay: () => {
        for (const id of ["clock", "status", "battery", "sound", "wifi"].concat(present.slice().reverse())) {
            const c = itemOf(id);
            if (c && c.visible && c.width >= 1 && inLayout(id) && fits(id))
                return { x: c.x, y: c.y, w: c.width, h: c.height };
        }
        return null;
    }
    property string _tourScreen: ""
    function _tourRegister() {
        if (_tourScreen !== "")
            FirstRun.clearTarget(_tourScreen, "cays", _tourCay);
        _tourScreen = primary ? screenName : "";
        if (_tourScreen !== "")
            FirstRun.setTarget(_tourScreen, "cays", _tourCay);
    }
    onPrimaryChanged: _tourRegister()
    Component.onCompleted: _tourRegister()
    Component.onDestruction: {
        if (_tourScreen !== "")
            FirstRun.clearTarget(_tourScreen, "cays", _tourCay);
        BarCays.forget(roomKey);
        IslandState.setTopSpans(roomKey, screenName, []);
    }

    // ── geometry for edit mode ──────────────────────────────────
    // While the bar is being edited on this monitor, where this component and each of its cays
    // sit (screen coordinates: the surface covers the monitor), so edit mode can outline it,
    // take its cays by the handle and drop new ones in (BarEditor.qml).
    readonly property bool editingBars: PanelState.panel === "editMode" && PanelState.screenName === screenName && PanelState.editSection === "bar"
    Timer {
        interval: 60
        repeat: true
        running: root.editingBars
        triggeredOnStart: true
        onTriggered: root.reportGeometry()
    }
    function reportGeometry() {
        const cays = [];
        let x0 = Infinity, y0 = Infinity, x1 = -Infinity, y1 = -Infinity;
        for (const id of present) {
            const c = itemOf(id);
            if (!c || !inLayout(id) || !fits(id) || !c.visible || c.width < 1 || c.height < 1)
                continue;
            cays.push({ id: id, x: Math.round(c.x), y: Math.round(c.y), w: Math.round(c.width), h: Math.round(c.height) });
            x0 = Math.min(x0, c.x);
            y0 = Math.min(y0, c.y);
            x1 = Math.max(x1, c.x + c.width);
            y1 = Math.max(y1, c.y + c.height);
        }
        let r;
        if (unified) {
            r = backdropRect(0, 0, backdrop.width, backdrop.height);
        } else if (cays.length > 0) {
            r = Qt.rect(x0, y0, x1 - x0, y1 - y0);
        } else {
            // Empty: a place-holder two cays long where it would be.
            const w = Tokens.cayHeight * 2;
            const along = comp.align === "start" ? endPad : comp.align === "end" ? length - endPad - w : (length - w) / 2;
            r = canonRect(vertical ? edgeGap : along, vertical ? along : lh - edgeGap - Tokens.cayHeight,
                vertical ? Tokens.cayHeight : w, vertical ? w : Tokens.cayHeight);
        }
        BarCays.reportGeometry(roomKey, {
            screen: screenName, compId: compId, edge: edge, vertical: vertical, fit: fitWidth,
            rect: { x: Math.round(r.x * cayScale), y: Math.round(r.y * cayScale), w: Math.round(r.width * cayScale), h: Math.round(r.height * cayScale) },
            cays: cays.map(c => ({ id: c.id, x: Math.round(c.x * cayScale), y: Math.round(c.y * cayScale), w: Math.round(c.w * cayScale), h: Math.round(c.h * cayScale) })),
            zones: zones, length: length * cayScale
        });
    }
    onEditingBarsChanged: if (!editingBars) BarCays.forgetGeometry(roomKey)

    // Along the top: where the cays sit at rest, so the Island can share the bar's line where
    // nothing is in its way (IslandState.topSpans). Hidden components don't count.
    readonly property var restSpans: {
        if (edge !== "top" || hidesNow || editHidden)
            return [];
        const out = [];
        for (const id in layout)
            out.push([Math.round(layout[id] * cayScale), Math.round((layout[id] + sizeOf(id)) * cayScale)]);
        return out;
    }
    onRestSpansChanged: IslandState.setTopSpans(roomKey, screenName, restSpans)
    // Where each cay starts along the bar (x along the top or bottom, y down a side).
    readonly property var layout: {
        const out = {};
        const pad = Tokens.space2;
        const zones = root.zones;
        const keep = id => inLayout(id) && fits(id);
        const start = zones.start.filter(keep), center = zones.center.filter(keep), end = zones.end.filter(keep);
        // The power actions come out of the Navigator; off the bar, it holds them at the center.
        if (power && !root.has("navigator"))
            center.push("navigator");
        // Fit: one group at its alignment, kept between the ends (pushed, it slides along).
        if (fitWidth) {
            const ids = start.concat(center, end);
            const total = ids.reduce((t, id, i) => t + sizeOf(id) + (i > 0 ? pad : 0), 0);
            const lo = Math.max(sideA + endPad, notchStart), hi = Math.min(length - endPad - endInset.value - sideB, notchEnd) - total;
            const want = comp.align === "start" ? lo : comp.align === "end" ? hi : sideA + (length - sideA - sideB - total) / 2;
            let x = Math.max(lo, Math.min(want, hi));
            for (const id of ids) {
                out[id] = x;
                x += sizeOf(id) + pad;
            }
            return out;
        }
        let a = Math.max(sideA + endPad, notchStart);
        for (const id of start) {
            out[id] = a;
            a += sizeOf(id) + pad;
        }
        let b = Math.min(length - endPad - endInset.value - sideB, notchEnd);
        for (const id of end.slice().reverse()) {
            b -= sizeOf(id);
            out[id] = b;
            b -= pad;
        }
        if (centerGap > 0) {
            // Half on each side of the notch (the extra one on its left).
            const left = center.slice(0, Math.ceil(center.length / 2)), right = center.slice(left.length);
            let x = length / 2 - centerGap / 2;
            for (const id of left.slice().reverse()) {
                x -= sizeOf(id);
                out[id] = x;
                x -= pad;
            }
            x = length / 2 + centerGap / 2;
            for (const id of right) {
                out[id] = x;
                x += sizeOf(id) + pad;
            }
        } else {
            // Centered, but never over the start or end zone: pushed by the control center,
            // the center zone slides aside just far enough to clear the end zone.
            const total = center.reduce((s, id, i) => s + sizeOf(id) + (i > 0 ? pad : 0), 0);
            let x = Math.max(a, Math.min(sideA + (length - sideA - sideB - total) / 2, b - total));
            for (const id of center) {
                out[id] = x;
                x += sizeOf(id) + pad;
            }
        }
        return out;
    }

    Spring {
        id: asideFade
        spec: Motion.effectsFast
        target: root.power ? 0 : 1
    }

    // Where a cay goes, given its spring along the bar. Along the top or bottom, an end cay
    // keeps its far edge fixed while it grows or shrinks, a center one its middle. Down a side,
    // the end group keeps its bottom edge; the start group keeps its top edge unless the cay
    // grows past its rest length, which grows it upward from its bottom; either way it stays
    // on the screen. Across the bar cays sit the edge gap from the screen edge and grow away
    // from it.
    // A Loader slot's size is its cay's: read from the cay, so the Loader's own size sync
    // isn't part of the binding.
    // How far a cay keeps from the screen edge: the edge gap, or on a Dock-style bar so that
    // it rests centered in the line (it still grows away from the edge).
    function edgeOff(id) {
        if (!dockStyle)
            return edgeGap;
        const rest = id === "dock" ? Tokens.barDockLine : Tokens.cayHeight;
        return (thickness - (floating ? Tokens.space2 : 0) - Tokens.barDockLine) / 2 + (floating ? Tokens.space2 : 0) + (Tokens.barDockLine - rest) / 2;
    }
    function xFor(id, c, along) {
        c = c.item ?? c;
        if (edge === "left")
            return edgeOff(id) - editHide.value;
        if (edge === "right")
            return lw - edgeOff(id) - c.width + editHide.value;
        const zone = root.zoneOf(id);
        const slack = c.targetWidth - c.width;
        return along + (zone === "end" ? slack : zone === "center" ? slack / 2 : 0);
    }
    function yFor(id, c, along) {
        c = c.item ?? c;
        if (edge === "bottom")
            return lh - edgeOff(id) - c.height + editHide.value;
        if (edge === "top")
            return edgeOff(id) - editHide.value;
        const rest = sizeOf(id);
        const zone = root.zoneOf(id);
        const y = zone === "end" ? along + rest - c.height
            : zone === "center" ? along - (c.height - rest) / 2
            : along - Math.max(0, c.height - rest);
        return Math.max(Tokens.space2, Math.min(lh - Tokens.space2 - c.height, y));
    }

    // A built-in cay's spring along the bar (it stays where it was while it's out of the line).
    component Along: Spring {
        id: along
        property string cayId
        spec: Motion.spatialDefault
        target: root.layout[cayId] ?? 0
        // Put back on the bar, it appears in place.
        readonly property bool listed: root.has(cayId)
        onListedChanged: if (listed && root.layout[cayId] !== undefined) jump(root.layout[cayId])
    }
    Along { id: dockAlong; cayId: "dock" }
    Along { id: navigatorAlong; cayId: "navigator" }
    Along { id: workspacesAlong; cayId: "workspaces" }
    Along { id: spotlightAlong; cayId: "spotlight" }
    Along { id: statusAlong; cayId: "status" }
    // A built-in cay folded away for lack of room fades out where it is (its size is kept, so
    // the fit doesn't change under it).
    component FitFade: Spring {
        property string cayId
        spec: Motion.effectsDefault
        target: root.fits(cayId) ? 1 : 0
    }
    FitFade { id: dockFit; cayId: "dock" }
    FitFade { id: workspacesFit; cayId: "workspaces" }
    FitFade { id: spotlightFit; cayId: "spotlight" }

    // The backdrop's layer, with the cays' above it: both over the scrims (search, the power
    // actions, the overview), so the bar stays whole and lit while they dim the desktop.
    Item {
        id: backLayer
        width: root.lw
        height: root.lh
        scale: root.cayScale
        transformOrigin: Item.TopLeft
    }
    // A unified bar's backdrop takes right-clicks on its empty part (the bar's menu): its rect
    // in the layers' units, both corners mapped (the backdrop is drawn mirrored per edge).
    Item {
        id: backdropInput
        parent: backLayer
        readonly property rect r: {
            backdrop.x;
            backdrop.y;
            backdrop.width;
            backdrop.height;
            root.lw;
            root.lh;
            const p = backdrop.mapToItem(backLayer, 0, 0), q = backdrop.mapToItem(backLayer, backdrop.width, backdrop.height);
            return Qt.rect(Math.min(p.x, q.x), Math.min(p.y, q.y), Math.abs(q.x - p.x), Math.abs(q.y - p.y));
        }
        x: r.x
        y: r.y
        width: root.unified ? r.width : 0
        height: root.unified ? r.height : 0
        MouseArea {
            anchors.fill: parent
            acceptedButtons: Qt.RightButton
            enabled: PanelState.panel !== "editMode"
            onClicked: mouse => root.barMenu(backdropInput, Qt.point(mouse.x, mouse.y))
        }
    }
    Item {
        id: cayLayer
        width: root.lw
        height: root.lh
        scale: root.cayScale
        transformOrigin: Item.TopLeft
        // Over any part that takes input: on the cays' common parent, since a cay's own
        // hover-enabled MouseAreas (the Apps tiles) keep hover from items beside or behind it.
        HoverHandler {
            id: barHover
        }
    }
    Dock {
        id: dock
        parent: cayLayer
        edge: root.edge
        shadow: !root.unified
        solid: root.unified
        x: root.xFor("dock", dock, dockAlong.value)
        y: root.yFor("dock", dock, dockAlong.value)
        visible: root.has("dock") && Apps.dock.length > 0
        opacity: asideFade.value * dockFit.value
        enabled: !root.power && root.fits("dock")
    }
    // The Apps cay's input area, taking in its magnified tiles (away from the screen edge).
    Item {
        id: dockMask
        parent: cayLayer
        readonly property real r: dock.reachOut
        x: dock.x - (root.edge === "right" ? r : 0)
        y: dock.y - (root.edge === "bottom" ? r : 0)
        width: dock.width + (root.vertical ? r : 0)
        height: dock.height + (root.vertical ? 0 : r)
    }
    Navigator {
        id: navigator
        parent: cayLayer
        TapHandler {
            acceptedButtons: Qt.RightButton
            enabled: PanelState.panel !== "editMode" && !root.searching
            onTapped: eventPoint => root.cayMenu("navigator", navigator, eventPoint.position)
        }
        edge: root.edge
        shadow: !root.unified
        solid: root.unified
        // Off the bar it still holds the power actions (search then floats).
        visible: root.has("navigator") || root.power
        opacity: root.hideForLock ? 0 : 1
        // Grown into search or the power actions, it's drawn over its neighbours.
        z: searching || power ? 1 : 0
        x: root.xFor("navigator", navigator, navigatorAlong.value)
        y: root.yFor("navigator", navigator, navigatorAlong.value)
        screenName: root.screenName
    }
    WorkspacesCay {
        id: workspaces
        parent: cayLayer
        edge: root.edge
        shadow: !root.unified
        solid: root.unified
        x: root.xFor("workspaces", workspaces, workspacesAlong.value)
        y: root.yFor("workspaces", workspaces, workspacesAlong.value)
        screenName: root.screenName
        visible: root.has("workspaces") && opacity > 0.01
        opacity: asideFade.value * workspacesFit.value
        enabled: !root.power && root.fits("workspaces")
    }
    Spotlight {
        id: spotlight
        parent: cayLayer
        edge: root.edge
        shadow: !root.unified
        solid: root.unified
        x: root.xFor("spotlight", spotlight, spotlightAlong.value)
        y: root.yFor("spotlight", spotlight, spotlightAlong.value)
        visible: root.has("spotlight") && width > 0.5
        opacity: asideFade.value * spotlightFit.value
        enabled: !root.power && root.fits("spotlight")
    }

    // ── the loaded cays ─────────────────────────────────────────
    // Built only while listed on the bar (BarCays), so an unused cay costs nothing: no tray
    // watcher, no stats history, no window tracking. A cay that has nothing to show folds
    // away (its width to 0 on spatial-default, its gap with it) and fades.
    component CaySlot: Loader {
        id: slot
        parent: cayLayer
        required property string cayId
        readonly property bool listed: root.has(cayId) && !(cayId === "clock" && root.clockDocked)
        active: listed
        readonly property real targetWidth: item ? (empty ? 0 : item.targetWidth) : 0
        readonly property real targetHeight: item ? (empty ? 0 : item.targetHeight) : 0
        readonly property real shapeRadius: item ? item.shapeRadius : 0
        readonly property bool empty: !item || item.empty
        Spring {
            id: slotAlong
            spec: Motion.spatialDefault
            target: root.layout[slot.cayId] ?? 0
        }
        Spring {
            id: slotFade
            spec: Motion.effectsDefault
            from: 0
            target: slot.listed && !slot.empty && !root.power && root.fits(slot.cayId) ? 1 : 0
        }
        x: item ? root.xFor(cayId, slot, slotAlong.value) : 0
        y: item ? root.yFor(cayId, slot, slotAlong.value) : 0
        opacity: slotFade.value * (root.hideForLock ? 0 : 1)
        visible: item !== null && opacity > 0.01
        enabled: !root.power && !empty
        // Right-click (outside edit mode): the cay's context menu.
        TapHandler {
            acceptedButtons: Qt.RightButton
            enabled: PanelState.panel !== "editMode"
            onTapped: eventPoint => root.cayMenu(slot.cayId, slot, eventPoint.position)
        }
        // A new cay appears in place, not flying in from the bar's start.
        onLoaded: {
            const t = root.layout[cayId];
            if (t !== undefined)
                slotAlong.jump(t);
        }
    }
    CaySlot {
        id: clockSlot
        cayId: "clock"
        z: item?.menuOpen ? 1 : 0
        sourceComponent: ClockCay {
            owner: "clock@" + root.compId
            edge: root.edge
            shadow: !root.unified
            solid: root.unified
            screenName: root.screenName
            keyboardActive: root.keyboardActive
        }
    }
    // The single-purpose cays (each also part of the Status cay) and the System Menu.
    CaySlot {
        id: menuSlot
        cayId: "menu"
        z: item?.menuOpen ? 1 : 0
        sourceComponent: SystemMenuCay {
            id: systemCay
            owner: "menu@" + root.compId
            listOpen: root.menuOut === "system"
            onActivated: root.openMenu("system", systemCay, null, Menus.system(), { name: label, returnTo: systemCay })
            edge: root.edge
            shadow: !root.unified
            solid: root.unified
            screenName: root.screenName
            keyboardActive: root.keyboardActive
        }
    }
    CaySlot {
        id: wifiSlot
        cayId: "wifi"
        z: item?.menuOpen ? 1 : 0
        sourceComponent: WifiCay {
            owner: "wifi@" + root.compId
            edge: root.edge
            shadow: !root.unified
            solid: root.unified
            screenName: root.screenName
            keyboardActive: root.keyboardActive
        }
    }
    CaySlot {
        id: bluetoothSlot
        cayId: "bluetooth"
        z: item?.menuOpen ? 1 : 0
        sourceComponent: BluetoothCay {
            owner: "bluetooth@" + root.compId
            edge: root.edge
            shadow: !root.unified
            solid: root.unified
            screenName: root.screenName
            keyboardActive: root.keyboardActive
        }
    }
    CaySlot {
        id: soundSlot
        cayId: "sound"
        z: item?.menuOpen ? 1 : 0
        sourceComponent: SoundCay {
            owner: "sound@" + root.compId
            edge: root.edge
            shadow: !root.unified
            solid: root.unified
            screenName: root.screenName
            keyboardActive: root.keyboardActive
        }
    }
    CaySlot {
        id: batterySlot
        cayId: "battery"
        z: item?.menuOpen ? 1 : 0
        sourceComponent: BatteryCay {
            owner: "battery@" + root.compId
            edge: root.edge
            shadow: !root.unified
            solid: root.unified
            screenName: root.screenName
            keyboardActive: root.keyboardActive
        }
    }
    CaySlot {
        id: notificationsSlot
        cayId: "notifications"
        z: item?.menuOpen ? 1 : 0
        sourceComponent: NotificationsCay {
            owner: "notifications@" + root.compId
            edge: root.edge
            shadow: !root.unified
            solid: root.unified
            screenName: root.screenName
            keyboardActive: root.keyboardActive
        }
    }
    CaySlot {
        id: keyboardSlot
        cayId: "keyboard"
        z: item?.menuOpen ? 1 : 0
        sourceComponent: KeyboardCay {
            owner: "keyboard@" + root.compId
            edge: root.edge
            shadow: !root.unified
            solid: root.unified
            screenName: root.screenName
            keyboardActive: root.keyboardActive
        }
    }
    CaySlot {
        id: powerSlot
        cayId: "power"
        z: item?.menuOpen ? 1 : 0
        sourceComponent: PowerCay {
            owner: "power@" + root.compId
            edge: root.edge
            shadow: !root.unified
            solid: root.unified
            screenName: root.screenName
            keyboardActive: root.keyboardActive
        }
    }
    CaySlot {
        id: flotsamSlot
        cayId: "flotsam"
        z: item?.menuOpen ? 1 : 0
        sourceComponent: FlotsamCay {
            edge: root.edge
            shadow: !root.unified
            solid: root.unified
        }
    }
    CaySlot {
        id: helmSlot
        cayId: "helm"
        sourceComponent: HelmCay {
            edge: root.edge
            shadow: !root.unified
            solid: root.unified
            screenName: root.screenName
        }
    }
    CaySlot {
        id: sonarSlot
        cayId: "sonar"
        sourceComponent: SonarCay {
            edge: root.edge
            shadow: !root.unified
            solid: root.unified
        }
    }
    CaySlot {
        id: lagoonSlot
        cayId: "lagoon"
        sourceComponent: LagoonCay {
            edge: root.edge
            shadow: !root.unified
            solid: root.unified
            screenName: root.screenName
        }
    }
    CaySlot {
        id: shantySlot
        cayId: "shanty"
        sourceComponent: ShantyCay {
            edge: root.edge
            shadow: !root.unified
            solid: root.unified
            screenName: root.screenName
        }
    }
    Repeater {
        id: modSlots
        parent: cayLayer
        model: ScriptModel {
            values: root.modIds
        }
        CaySlot {
            id: modSlot
            required property string modelData
            cayId: modelData
            sourceComponent: ModCay {
                cayId: modSlot.cayId
                edge: root.edge
                shadow: !root.unified
                solid: root.unified
                screenName: root.screenName
                keyboardActive: root.keyboardActive
            }
        }
        onItemAdded: (i, item) => root.modItems = Object.assign({}, root.modItems, { [item.cayId]: item })
        onItemRemoved: (i, item) => {
            const left = Object.assign({}, root.modItems);
            delete left[item.cayId];
            root.modItems = left;
        }
    }
    Variants {
        id: modMasks
        model: Object.values(root.modItems)
        Region {
            required property var modelData
            item: root.fits(modelData.cayId) ? modelData : null
        }
    }
    Variants {
        id: modFrost
        model: Object.values(root.modItems)
        CayFrost {
            required property var modelData
            cay: modelData
        }
    }
    CaySlot {
        id: spacerSlot1
        cayId: "spacer"
        sourceComponent: SpacerCay {
            edge: root.edge
            compId: root.compId
            cayId: "spacer"
            screenName: root.screenName
        }
    }
    CaySlot {
        id: spacerSlot2
        cayId: "spacer2"
        sourceComponent: SpacerCay {
            edge: root.edge
            compId: root.compId
            cayId: "spacer2"
            screenName: root.screenName
        }
    }
    CaySlot {
        id: spacerSlot3
        cayId: "spacer3"
        sourceComponent: SpacerCay {
            edge: root.edge
            compId: root.compId
            cayId: "spacer3"
            screenName: root.screenName
        }
    }

    // ── floating search, off the bottom edge ───────────────────
    // A search panel at the bottom center of the screen, its field at the bottom and the
    // results above: off the bottom edge (bar on a side or along the top), or off the bar
    // itself when the bar is along the bottom without its Navigator. Its top corners round
    // (radius-xl) and concave fillets join it to what it stands on: the screen edge or the
    // unified backdrop. On a bar of separate cays it stands on nothing solid, so it's
    // rounded all round and floats over them.
    // It grows out of its edge (spatial-bouncy: it reaches a little past its height, its
    // content riding along with its free side, then settles) and sinks back on spatial-fast;
    // while it shows its length follows the results on spatial-default.
    // Settings → Search & tools → Position: Center puts it in the middle of the screen, its
    // field on top and the results below, rounded all round; it grows down from its field.
    readonly property bool centerSearch: Config.options.search.position === "center"
    readonly property bool floatSearch: centerSearch || edge !== "bottom" || !root.has("navigator")
    readonly property bool floatOpen: floatSearch && searching
    Spring {
        id: floatPop
        spec: root.floatOpen ? Motion.spatialBouncy : Motion.spatialFast
        target: root.floatOpen ? 1 : 0
    }
    Spring {
        id: floatFade
        spec: Motion.effectsDefault
        target: root.floatOpen ? 1 : 0
    }
    Spring {
        id: floatHeight
        spec: Motion.spatialDefault
        target: floatingSearchView.implicitHeight + Tokens.space2 * 2
    }
    // Opening, it grows to its full height (only the grow moves), results and all.
    function settleFloatHeight() {
        if (floatOpen && floatFade.value < 0.5) {
            floatHeight.value = floatHeight.target;
            floatHeight.velocity = 0;
        }
    }
    onFloatOpenChanged: settleFloatHeight()
    Connections {
        target: floatHeight
        function onTargetChanged() { root.settleFloatHeight(); }
    }
    Item {
        id: floatingSearch
        z: 1
        readonly property bool onBar: root.edge === "bottom"
        // Off a bottom bar of its own it stands on the bars along the bottom (any that are
        // always shown), above them, not behind them.
        readonly property real othersBelow: onBar ? 0 : BarLayout.shownCoverOn(root.screenName, "bottom")
        // Joined to what's under it by fillets: the screen edge, or the unified backdrop.
        readonly property bool attached: !root.centerSearch && ((!onBar && othersBelow === 0) || (onBar && root.unified))
        readonly property real base: onBar ? (root.thickness - editHide.value) * root.cayScale : othersBelow > 0 ? othersBelow + Tokens.space2 : 0
        width: Tokens.searchWidthFloating
        height: Math.max(0, floatHeight.value * floatPop.value)
        x: (root.width - width) / 2
        // Centered: its top (the field) stays put, a full panel's height above the middle.
        y: root.centerSearch ? (root.height - Tokens.searchHeightFloating) / 2 : root.height - base - height
        // Reduce motion: it doesn't grow, it fades.
        opacity: Motion.reduceMotion ? floatFade.value : 1
        visible: height >= 1 && opacity > 0.01
        enabled: root.floatOpen
        Accessible.role: Accessible.Dialog
        Accessible.name: I18n.tr("Search")

        readonly property real corner: Math.min(Tokens.radiusXl, height)
        readonly property color fill: Colors.chrome(Colors.surfaceContainer)

        RectangularShadow {
            anchors.fill: parent
            radius: floatingSearch.corner
            offset.x: Colors.shadowMenu.x
            offset.y: Colors.shadowMenu.y
            blur: Colors.shadowMenu.blur
            color: Colors.shadowMenu.color
            cached: true
            visible: !Colors.frosted
        }
        Rectangle {
            anchors.fill: parent
            topLeftRadius: floatingSearch.corner
            topRightRadius: floatingSearch.corner
            bottomLeftRadius: floatingSearch.attached ? 0 : floatingSearch.corner
            bottomRightRadius: floatingSearch.attached ? 0 : floatingSearch.corner
            color: floatingSearch.fill
        }
        EdgeFillet {
            id: searchFilletLeft
            corner: "bottomRight"
            visible: floatingSearch.attached
            size: floatingSearch.corner
            x: -size
            y: parent.height - size
            color: floatingSearch.fill
        }
        EdgeFillet {
            id: searchFilletRight
            corner: "bottomLeft"
            visible: floatingSearch.attached
            size: floatingSearch.corner
            x: parent.width
            y: parent.height - size
            color: floatingSearch.fill
        }

        // The content at its full height, riding along with the panel's free side.
        Item {
            anchors.fill: parent
            clip: true
            SearchView {
                id: floatingSearchView
                maxHeight: Tokens.searchHeightFloating - Tokens.space2 * 2
                x: Tokens.space2
                fieldOnTop: root.centerSearch
                y: root.centerSearch ? Tokens.space2 : floatHeight.value - Tokens.space2 - height
                width: parent.width - Tokens.space2 * 2
                height: implicitHeight
                live: root.floatOpen || floatFade.value > 0.001
                onMenuRequested: (app, row, at) => root.showAppMenu(app, "search", row, at)
            }
        }
    }

    // ── context menus (ContextMenus) ────────────────────────────
    // The menu this bar opened, while it's open ("" none, "app", "system", "cay", "bar"): the
    // bar stays shown and its focus grab holds meanwhile. Closed, the keyboard goes back where
    // it was (search's field, or the tile under the keyboard).
    property string menuOut: ""
    function openMenu(kind, item, at, model, opts) {
        opts = Object.assign({}, opts ?? {});
        const returnTo = opts.returnTo ?? null;
        opts.side = opts.side ?? Menus.inward(root.edge);
        opts.onClosed = () => {
            if (root.menuOut === kind)
                root.menuOut = "";
            if (root.searching)
                root.floatSearch ? floatingSearchView.refocus() : navigator.refocusSearch();
            else if (returnTo && root.keyboardActive)
                returnTo.forceActiveFocus();
        };
        if (at)
            ContextMenus.showAt(item, at.x, at.y, model, opts);
        else
            ContextMenus.showBeside(item, model, opts);
        menuOut = kind;
    }
    function cayMenu(cayId, item, at) {
        const sonar = cayId === "sonar" ? [[{ icon: "monitoring", text: I18n.tr("Open system monitor"), run: () => item.item?.open?.() }]] : [];
        openMenu("cay", item, at, sonar.concat(Menus.cay(cayId, compId, screenName)), { header: Menus.cayHeader(cayId) });
    }
    function barMenu(item, at) {
        openMenu("bar", item, at, Menus.bar(compId, screenName), { header: { icon: BarLayout.iconOf(compId), title: BarLayout.nameOf(compId) } });
    }
    function showAppMenu(app, source, item, at) {
        openMenu("app", item, at, Menus.app(app, source), { header: Menus.appHeader(app), returnTo: source === "dock" ? item : null });
    }
    Connections {
        target: dock
        function onMenuRequested(app, tile) { root.showAppMenu(app, "dock", tile, null); }
    }
    Connections {
        target: navigator
        function onAppMenuRequested(app, row, at) { root.showAppMenu(app, "search", row, at); }
    }
    // The System menu shortcut: this bar's System Menu cay toggles its list.
    Connections {
        target: PanelState
        function onSystemMenuRequested(screen) {
            const cay = menuSlot.item;
            if (screen !== root.screenName || BarLayout.holder(screen, "menu") !== root.compId || !cay)
                return;
            if (root.menuOut === "system")
                ContextMenus.hide();
            else
                cay.activated();
        }
    }
    // A menu never outlives its surface's other states.
    Connections {
        target: PanelState
        function onPanelChanged() {
            if (PanelState.panel !== "")
                flotsamSlot.item?.closeMenu();
        }
    }

    Status {
        id: status
        TapHandler {
            acceptedButtons: Qt.RightButton
            enabled: PanelState.panel !== "editMode"
            onTapped: eventPoint => root.cayMenu("status", status, eventPoint.position)
        }
        parent: cayLayer
        edge: root.edge
        shadow: !root.unified
        solid: root.unified
        visible: root.has("status")
        showClock: root.clockDocked
        siblings: root.present
        owner: "status@" + root.compId
        z: menuOpen ? 1 : 0
        x: root.xFor("status", status, statusAlong.value)
        y: root.yFor("status", status, statusAlong.value)
        screenName: root.screenName
        keyboardActive: root.keyboardActive
    }
}
