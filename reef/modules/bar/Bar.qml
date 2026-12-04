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

// The bar (SURFACES.md → Bar): four separate cays along the bottom edge,
// space-2 apart and space-2 above the edge. Only the cays take input; the gaps
// between them click through to the desktop. Reserves cay-height + space-2.
// A Tide panel pushes the bar aside instead of covering it: the cays slide in from the
// panel's edge by the panel's width, with the panel's own spring (spatial-default).
// Bar on the left (per monitor, screens/BarLeft): the cays stack down the left edge
// space-2 from it, the Status cay at the bottom, and it reserves cay-height + space-2
// on the left instead. There a Status menu grows the cay away from the screen edge and up
// from its own bottom, kept on the screen, moving the cays in its group along; search floats
// at the bottom center of the screen, wider, instead of growing out of the Navigator.
// Unified (bar.unified): one surface-container-low backdrop runs along the whole edge
// behind the cays, flush with the screen, with concave fillets where it meets the desktop;
// the cays sit on it bar-unified-padding from its edges, without shadows, and it reserves
// its own thickness. Tide panels push it like the cays. Frosted, only the backdrop is glass
// (at the lighter `frosted-backdrop`); the cays on it stay solid.
PanelWindow {
    id: root

    required property ShellScreen modelData
    screen: modelData

    readonly property bool barLeft: Config.monitor((modelData?.name ?? "")).barPosition === "left"

    anchors {
        top: barLeft
        bottom: true
        left: true
        right: !barLeft
    }
    // The surface is as tall as the screen so a cay can grow up out of it (a Status menu,
    // search) without resizing it: on a resize Hyprland sends the pointer a leave and no
    // enter until it moves, so a menu under a still pointer would close and reopen in a
    // loop. Only the cays take input, and the exclusive zone stays cay-height + space-2.
    implicitHeight: (modelData?.height ?? 0)
    implicitWidth: (modelData?.width ?? 0)
    readonly property bool unified: Config.options.bar.unified
    // The cays' distance from the screen edge, and the strip they reserve.
    readonly property real edgeGap: unified ? Tokens.barUnifiedPadding : Tokens.space2
    // How far the cays reach across the bar from the screen edge (their springs as drawn): the
    // power actions' taller cay, and on the left a Status menu growing the cay out. The unified
    // backdrop bulges out around such a cay (Bulge below); edit mode slides it all away.
    readonly property real backdropReach: {
        let r = 0;
        for (const c of [dock, navigator, workspaces, spotlight, status]) {
            if (!c.visible || c.opacity < 0.01)
                continue;
            if (!barLeft && c === status)
                continue;
            if (c === navigator && searching && !barLeft)
                continue;
            r = Math.max(r, barLeft ? c.width : c.height);
        }
        return Math.max(exclusiveZone, r + edgeGap * 2);
    }
    exclusiveZone: PanelState.barZone
    color: "transparent"
    WlrLayershell.layer: WlrLayer.Top
    WlrLayershell.namespace: "reef-bar"

    // Keyboard access (Super+B): Tab between controls, Enter/Space to activate,
    // Escape, Super+B again or a click elsewhere to leave.
    property bool keyboardActive: false
    // Search (the Navigator cay grown into the search panel) takes the keyboard.
    readonly property bool searching: navigator.searching
    // Power actions (Ctrl+Alt+Delete): the Navigator re-forms into them over a heavy
    // scrim with the Pearl; the Dock and Spotlight step aside. They take the keyboard.
    readonly property bool power: navigator.power
    // A quick menu opened by hovering takes the keyboard only when clicked (OnDemand),
    // so it never steals typing from the focused app.
    // The app menu (right-click a Dock tile or an app in search) takes it while open.
    WlrLayershell.keyboardFocus: keyboardActive || searching || power || appMenu.open ? WlrKeyboardFocus.Exclusive
        : status.menuOpen ? WlrKeyboardFocus.OnDemand : WlrKeyboardFocus.None

    onSearchingChanged: {
        if (searching)
            focusSearch.restart();
    }
    onPowerChanged: {
        if (power) {
            // The Pearl grows out of this monitor's Island (MOTION.md → Island → Pearl).
            pearlFrom = IslandState.bodyRect((modelData?.name ?? ""), width);
            pearlHandedOff = false;
            IslandState.pearlScreen = (modelData?.name ?? "");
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
        onTriggered: root.barLeft ? floatingSearchView.open() : navigator.focusSearch()
    }

    Connections {
        target: Actions
        function onFocusBarRequested() {
            if (Monitors.showing("bar") !== (root.modelData?.name ?? ""))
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
    readonly property bool wantsGrab: keyboardActive || searching || power || status.holdOpen || appMenu.open
    onWantsGrabChanged: wantsGrab ? armGrab.restart() : (grab.armed = false)

    Item {
        id: keys
        anchors.fill: parent
        focus: true
    }

    // Escape closes search or the Status cay's menu first, then leaves the bar.
    Shortcut {
        sequence: "Escape"
        enabled: root.keyboardActive || root.searching || root.power || status.menuOpen || appMenu.open
        onActivated: appMenu.open ? appMenu.hide()
            : root.searching || root.power || status.menuOpen ? PanelState.closeAll() : (root.keyboardActive = false)
    }

    // Clicking anywhere outside the bar gives the keyboard back and closes a menu.
    HyprlandFocusGrab {
        id: grab
        windows: [root]
        active: root.wantsGrab && armed
        property bool armed: false
        onCleared: {
            root.keyboardActive = false;
            appMenu.hide();
            if (status.menuOpen || root.searching || root.power)
                PanelState.closeAll();
        }
    }

    // ── Tide panels push the bar ───────────────────────────────
    readonly property bool pushable: Config.options.bar.panelsPushBar && PanelState.screenName === (modelData?.name ?? "")
    Spring {
        id: rightInset
        spec: Motion.spatialDefault
        target: root.pushable && PanelState.panel === "controlCenter" ? Tokens.panelWidth : 0
    }
    // The edit island (EditMode.qml) takes the bar's place: the bar slides off its edge,
    // except while the bar itself or the wallpaper is being edited.
    readonly property bool editHidden: PanelState.panel === "editMode" && PanelState.screenName === (modelData?.name ?? "")
        && PanelState.editSection !== "bar" && PanelState.editSection !== "wallpaper"
    Spring {
        id: editHide
        spec: Motion.spatialDefault
        target: root.editHidden ? root.backdropReach + Tokens.radiusXl + Tokens.space4 : 0
    }

    // Keep awake also holds on monitors without an Island.
    IdleInhibitor {
        window: root
        enabled: KeepAwake.active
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

    // ── unified: one backdrop along the edge ────────────────────
    Spring {
        id: unifiedFade
        spec: Motion.effectsDefault
        target: root.unified ? 1 : 0
    }
    Item {
        id: backdrop
        readonly property real thickness: root.exclusiveZone
        readonly property real length: root.barLeft ? height : width
        x: root.barLeft ? -editHide.value : 0
        y: root.barLeft ? 0 : root.height - thickness + editHide.value
        width: root.barLeft ? thickness : root.width - rightInset.value
        height: root.barLeft ? root.height : thickness
        opacity: unifiedFade.value
        visible: opacity > 0.001

        Rectangle {
            anchors.fill: parent
            color: Colors.chromeBackdrop(Colors.surfaceContainerLow)
        }
        // Where it meets the desktop, at both ends.
        // (A bulge that reaches an end takes that end's fillet out to its own edge.)
        EdgeFillet {
            id: startFillet
            x: root.barLeft ? parent.width : 0
            y: root.barLeft ? 0 : -height
            corner: root.barLeft ? "topLeft" : "bottomLeft"
            color: Colors.chromeBackdrop(Colors.surfaceContainerLow)
            visible: !statusBulge.atStart && !navigatorBulge.atStart
        }
        EdgeFillet {
            id: endFillet
            x: root.barLeft ? parent.width : parent.width - width
            y: root.barLeft ? parent.height - height : -height
            corner: root.barLeft ? "bottomLeft" : "bottomRight"
            color: Colors.chromeBackdrop(Colors.surfaceContainerLow)
            visible: !statusBulge.atEnd && !navigatorBulge.atEnd
        }

        // Only the part of the backdrop around a cay that reaches further out grows with it.
        Bulge {
            id: statusBulge
            cay: status
            active: root.barLeft
        }
        Bulge {
            id: navigatorBulge
            cay: navigator
            active: !(navigator.searching && !root.barLeft)
        }
    }

    // A bulge of the unified backdrop around one cay: as long as the cay plus
    // bar-unified-padding on both sides, as deep as the cay reaches past the backdrop, with
    // radius-xl outer corners and concave fillets where it leaves the backdrop. Touching an end
    // of the bar, its corner there runs flush along the screen edge and flares out instead.
    // Drawn beside the backdrop, never over it, so a frosted (translucent) one doesn't double.
    // Coordinates are the backdrop's; "along" runs down the left bar or across the bottom one.
    component Bulge: Item {
        id: bulge
        property Item cay
        property bool active: true
        readonly property color fill: Colors.chromeBackdrop(Colors.surfaceContainerLow)
        readonly property real thickness: backdrop.thickness
        readonly property real outer: !cay ? 0 : root.barLeft ? cay.x - backdrop.x + cay.width + root.edgeGap
            : backdrop.y + backdrop.height - cay.y + root.edgeGap
        readonly property real depth: active && cay && cay.visible && cay.opacity > 0.01 ? Math.max(0, outer - thickness) : 0
        readonly property real u0: !cay ? 0 : Math.max(0, (root.barLeft ? cay.y - backdrop.y : cay.x - backdrop.x) - root.edgeGap)
        readonly property real u1: !cay ? 0 : Math.min(backdrop.length, (root.barLeft ? cay.y - backdrop.y + cay.height : cay.x - backdrop.x + cay.width) + root.edgeGap)
        readonly property real len: Math.max(0, u1 - u0)
        readonly property bool shown: depth > 0.5 && len > 0.5
        readonly property bool atStart: shown && u0 < 0.5
        readonly property bool atEnd: shown && u1 > backdrop.length - 0.5
        readonly property real f: Math.min(Tokens.radiusXl, depth)
        readonly property real r: Math.min(Tokens.radiusXl, depth, len / 2)
        // The bulge itself, in the backdrop's coordinates.
        readonly property rect area: root.barLeft ? Qt.rect(thickness, u0, depth, len) : Qt.rect(u0, -depth, len, depth)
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
                x: root.barLeft ? -bulge.r : (bulge.atStart ? -bulge.r : 0)
                y: root.barLeft ? (bulge.atStart ? -bulge.r : 0) : 0
                width: parent.width + bulge.r * (root.barLeft ? 1 : (bulge.atStart ? 1 : 0) + (bulge.atEnd ? 1 : 0))
                height: parent.height + bulge.r * (root.barLeft ? (bulge.atStart ? 1 : 0) + (bulge.atEnd ? 1 : 0) : 1)
                radius: bulge.r
                color: bulge.fill
            }
        }
        // Where it leaves the backdrop, at each side.
        EdgeFillet {
            id: fillA
            visible: !bulge.atStart
            size: bulge.f
            x: root.barLeft ? bulge.thickness : bulge.u0 - size
            y: root.barLeft ? bulge.u0 - size : -size
            corner: root.barLeft ? "bottomLeft" : "bottomRight"
            color: bulge.fill
        }
        EdgeFillet {
            id: fillB
            visible: !bulge.atEnd
            size: bulge.f
            x: root.barLeft ? bulge.thickness : bulge.u1
            y: root.barLeft ? bulge.u1 : -size
            corner: root.barLeft ? "topLeft" : "bottomLeft"
            color: bulge.fill
        }
        // At an end of the bar: the backdrop's own fillet, out at the bulge's edge.
        EdgeFillet {
            id: flare
            visible: bulge.atStart || bulge.atEnd
            x: root.barLeft ? bulge.thickness + bulge.depth : (bulge.atStart ? 0 : backdrop.length - size)
            y: root.barLeft ? (bulge.atStart ? 0 : backdrop.length - size) : -bulge.depth - size
            corner: root.barLeft ? (bulge.atStart ? "topLeft" : "bottomLeft") : (bulge.atStart ? "bottomLeft" : "bottomRight")
            color: bulge.fill
        }
    }
    function bulgeArea(b) {
        return root.barLeft ? Qt.rect(backdrop.x + b.thickness - b.r, backdrop.y + b.u0, b.depth + b.r, b.len)
            : Qt.rect(backdrop.x + b.u0, backdrop.y - b.depth, b.len, b.depth + b.r);
    }

    // ── behind the overview and edit mode ───────────────────────
    // The overview's background is drawn here, across the whole screen: one light scrim and
    // one compositor blur, under the overview's own surface (which then draws only its
    // cards) and under the cays. Two surfaces each blurring their own part left a seam at
    // the bar's edge, since a blur can't see past its region. The overview drives
    // overviewDim and overviewBlurred (Overview.qml). Edit mode's dim (no blur) covers the
    // bar's strip, matching the desktop's edit scrim beside it frame by frame (Desktop.qml).
    readonly property bool overviewOpen: PanelState.panel === "overview" && PanelState.screenName === (modelData?.name ?? "")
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
    Rectangle {
        id: editStrip
        y: root.barLeft ? 0 : root.height - root.exclusiveZone
        width: root.barLeft ? root.exclusiveZone : root.width
        height: root.barLeft ? root.height : root.exclusiveZone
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
    // Blur: behind the power actions and the overview strip, and, frosted, behind exactly
    // the cays (not on the unified bar, where they're solid), the app menu and the unified
    // backdrop with its fillets.
    BackgroundEffect.blurRegion: Region {
        Region { item: powerBlur }
        Region { item: overviewBlur }
        FrostRegion {
            bounds: Qt.rect(0, 0, root.width, root.height)
            shown: backdrop.visible && backdrop.opacity > 0.5
            area: Qt.rect(backdrop.x, backdrop.y, backdrop.width, backdrop.height)
        }
        FrostRegion {
            bounds: Qt.rect(0, 0, root.width, root.height)
            shown: backdrop.visible && backdrop.opacity > 0.5 && statusBulge.shown
            area: root.bulgeArea(statusBulge)
            cornerRadius: statusBulge.r
        }
        FrostRegion {
            bounds: Qt.rect(0, 0, root.width, root.height)
            shown: backdrop.visible && backdrop.opacity > 0.5 && navigatorBulge.shown
            area: root.bulgeArea(navigatorBulge)
            cornerRadius: navigatorBulge.r
        }
        FilletRegion {
            bounds: Qt.rect(0, 0, root.width, root.height)
            shown: backdrop.visible && backdrop.opacity > 0.5 && statusBulge.shown && statusBulge.fillA.visible
            at: Qt.point(backdrop.x + statusBulge.fillA.x, backdrop.y + statusBulge.fillA.y)
            corner: statusBulge.fillA.corner
            size: statusBulge.fillA.size
        }
        FilletRegion {
            bounds: Qt.rect(0, 0, root.width, root.height)
            shown: backdrop.visible && backdrop.opacity > 0.5 && statusBulge.shown && statusBulge.fillB.visible
            at: Qt.point(backdrop.x + statusBulge.fillB.x, backdrop.y + statusBulge.fillB.y)
            corner: statusBulge.fillB.corner
            size: statusBulge.fillB.size
        }
        FilletRegion {
            bounds: Qt.rect(0, 0, root.width, root.height)
            shown: backdrop.visible && backdrop.opacity > 0.5 && statusBulge.shown && statusBulge.flare.visible
            at: Qt.point(backdrop.x + statusBulge.flare.x, backdrop.y + statusBulge.flare.y)
            corner: statusBulge.flare.corner
            size: statusBulge.flare.size
        }
        FilletRegion {
            bounds: Qt.rect(0, 0, root.width, root.height)
            shown: backdrop.visible && backdrop.opacity > 0.5 && navigatorBulge.shown && navigatorBulge.fillA.visible
            at: Qt.point(backdrop.x + navigatorBulge.fillA.x, backdrop.y + navigatorBulge.fillA.y)
            corner: navigatorBulge.fillA.corner
            size: navigatorBulge.fillA.size
        }
        FilletRegion {
            bounds: Qt.rect(0, 0, root.width, root.height)
            shown: backdrop.visible && backdrop.opacity > 0.5 && navigatorBulge.shown && navigatorBulge.fillB.visible
            at: Qt.point(backdrop.x + navigatorBulge.fillB.x, backdrop.y + navigatorBulge.fillB.y)
            corner: navigatorBulge.fillB.corner
            size: navigatorBulge.fillB.size
        }
        FilletRegion {
            bounds: Qt.rect(0, 0, root.width, root.height)
            shown: backdrop.visible && backdrop.opacity > 0.5 && startFillet.visible
            at: Qt.point(backdrop.x + startFillet.x, backdrop.y + startFillet.y)
            corner: startFillet.corner
            size: startFillet.size
        }
        FilletRegion {
            bounds: Qt.rect(0, 0, root.width, root.height)
            shown: backdrop.visible && backdrop.opacity > 0.5 && endFillet.visible
            at: Qt.point(backdrop.x + endFillet.x, backdrop.y + endFillet.y)
            corner: endFillet.corner
            size: endFillet.size
        }
        FrostRegion {
            bounds: Qt.rect(0, 0, root.width, root.height)
            shown: !root.unified && dock.visible && dock.opacity > 0.5
            area: Qt.rect(dock.x, dock.y, dock.width, dock.height)
            cornerRadius: dock.shapeRadius
        }
        FrostRegion {
            bounds: Qt.rect(0, 0, root.width, root.height)
            shown: !root.unified && navigator.visible && navigator.opacity > 0.5
            area: Qt.rect(navigator.x, navigator.y, navigator.width, navigator.height)
            cornerRadius: navigator.shapeRadius
        }
        FrostRegion {
            bounds: Qt.rect(0, 0, root.width, root.height)
            shown: !root.unified && workspaces.visible && workspaces.opacity > 0.5
            area: Qt.rect(workspaces.x, workspaces.y, workspaces.width, workspaces.height)
            cornerRadius: workspaces.shapeRadius
        }
        FrostRegion {
            bounds: Qt.rect(0, 0, root.width, root.height)
            shown: !root.unified && spotlight.visible && spotlight.opacity > 0.5
            area: Qt.rect(spotlight.x, spotlight.y, spotlight.width, spotlight.height)
            cornerRadius: spotlight.shapeRadius
        }
        FrostRegion {
            bounds: Qt.rect(0, 0, root.width, root.height)
            shown: !root.unified && status.visible && status.opacity > 0.5
            area: Qt.rect(status.x, status.y, status.width, status.height)
            cornerRadius: status.shapeRadius
        }
        // The edge search: its rounded top, its square bottom half and the two fillets.
        FrostRegion {
            bounds: Qt.rect(0, 0, root.width, root.height)
            shown: floatingSearch.visible && floatingSearch.opacity > 0.5
            area: Qt.rect(floatingSearch.x, floatingSearch.y, floatingSearch.width, floatingSearch.height)
            cornerRadius: floatingSearch.corner
        }
        FrostRegion {
            bounds: Qt.rect(0, 0, root.width, root.height)
            shown: floatingSearch.visible && floatingSearch.opacity > 0.5
            area: Qt.rect(floatingSearch.x, floatingSearch.y + floatingSearch.height / 2, floatingSearch.width, floatingSearch.height / 2)
        }
        FilletRegion {
            bounds: Qt.rect(0, 0, root.width, root.height)
            shown: floatingSearch.visible && floatingSearch.opacity > 0.5
            at: Qt.point(floatingSearch.x + searchFilletLeft.x, floatingSearch.y + searchFilletLeft.y)
            corner: searchFilletLeft.corner
            size: searchFilletLeft.size
        }
        FilletRegion {
            bounds: Qt.rect(0, 0, root.width, root.height)
            shown: floatingSearch.visible && floatingSearch.opacity > 0.5
            at: Qt.point(floatingSearch.x + searchFilletRight.x, floatingSearch.y + searchFilletRight.y)
            corner: searchFilletRight.corner
            size: searchFilletRight.size
        }
        FrostRegion {
            bounds: Qt.rect(0, 0, root.width, root.height)
            shown: appMenu.open
            area: Qt.rect(appMenu.x, appMenu.y, appMenu.width, appMenu.height)
            cornerRadius: Tokens.radiusXl
        }
    }
    // A click on the scrim closes the power actions.
    MouseArea {
        id: powerInput
        width: root.power ? root.width : 0
        height: root.power ? root.height : 0
        onClicked: PanelState.closeAll()
    }
    // Centered in the space above (or beside) the bar.
    Row {
        id: powerRow
        x: Tokens.powerClockInset
        y: (root.height - (root.barLeft ? 0 : root.exclusiveZone) - height) / 2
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
                text: Qt.formatDate(Time.now, "dddd, d MMMM") + (Battery.present ? " · battery " + Battery.percent : "")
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
        if (!pearlOut && IslandState.pearlScreen === (modelData?.name ?? ""))
            IslandState.pearlScreen = "";
    }
    Connections {
        target: Lock
        function onAboutToLock() {
            // The lock's islands grow out of these cays (screen coordinates: the surface
            // covers the monitor).
            const r = c => c.visible && c.width > 0.5 ? { x: c.x, y: c.y, w: c.width, h: c.height } : null;
            const from = Object.assign({}, Lock.barFrom);
            from[root.modelData?.name ?? ""] = { dock: r(dock), navigator: r(navigator), status: r(status) };
            Lock.barFrom = from;
            if (!powerPearl.visible)
                return;
            Lock.handoff = { screen: (root.modelData?.name ?? ""), x: powerPearl.x, y: powerPearl.y, w: powerPearl.width, h: powerPearl.height };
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
        Region { item: menuCatcher }
        Region { item: appMenu }
        Region { item: dock }
        Region { item: navigator }
        Region { item: floatingSearch }
        Region { item: workspaces }
        Region { item: spotlight }
        Region { item: status }
    }

    // ── placing the cays ────────────────────────────────────────
    // Config bar.cays orders them: those before "|" pack from the start (left, or top on
    // the left), the rest from the far end. Positions come from each cay's target size and
    // spring there (spatial-default), so a cay that grows pushes its neighbours with the
    // same motion and a reorder slides into place. Along the bottom cays are bottom-aligned
    // (the Navigator grows up into search); on the left they're left-aligned (it grows
    // out to the right). For the power actions everything but the Navigator and Status
    // steps aside and the Navigator slides to the start.
    readonly property var order: BarCays.order
    readonly property var cays: ({ dock: dock, navigator: navigator, workspaces: workspaces, spotlight: spotlight, status: status })

    function sizeOf(id) {
        const c = cays[id];
        if (!c || !inLayout(id))
            return 0;
        return barLeft ? restLength(id) : c.targetWidth;
    }
    // On the left, the length a cay keeps in the column. A Status menu stretches the cay's
    // column, so the cays in its group move along to stay in view.
    function restLength(id) {
        const c = cays[id];
        if (id === "navigator")
            return c.restHeight;
        return c.targetHeight;
    }
    function inLayout(id) {
        if (power && id !== "navigator" && id !== "status")
            return false;
        if (id === "dock")
            return dock.visible;
        if (id === "workspaces")
            return Config.options.bar.workspacesCay;
        return true;
    }
    // Offset of a cay from its group's edge.
    function offsetOf(id) {
        const split = order.indexOf("|");
        const start = order.slice(0, split), end = order.slice(split + 1).reverse();
        const group = start.includes(id) ? start : end;
        let off = 0;
        for (const other of group) {
            if (other === id)
                break;
            const size = sizeOf(other);
            if (size > 0.5)
                off += size + Tokens.space2;
        }
        return off;
    }
    function fromEnd(id) {
        return order.indexOf(id) > order.indexOf("|");
    }
    // Along the bar: x along the bottom, y on the left.
    function alongTarget(id) {
        const c = cays[id];
        const startInset = 0;
        const endInset = barLeft ? 0 : rightInset.value;
        const length = barLeft ? height : width;
        return fromEnd(id) ? length - Tokens.space2 - endInset - offsetOf(id) - sizeOf(id)
            : Tokens.space2 + startInset + offsetOf(id);
    }

    Spring {
        id: asideFade
        spec: Motion.effectsFast
        target: root.power ? 0 : 1
    }

    // Where a cay goes, given its spring along the bar: the end group keeps its far edge
    // fixed while the cay grows or shrinks; across the bar cays sit on the screen edge.
    function xFor(id, along) {
        const c = cays[id];
        if (barLeft)
            return edgeGap - editHide.value;
        return fromEnd(id) ? alongTarget(id) + (c.targetWidth - c.width) : along;
    }
    // On the left: the end group keeps its bottom edge; the start group keeps its top edge
    // unless the cay grows past its rest length, which grows it upward from its bottom.
    // Either way it stays on the screen.
    function yFor(id, along) {
        const c = cays[id];
        if (!barLeft)
            return height - edgeGap - c.height + editHide.value;
        const rest = restLength(id);
        const y = fromEnd(id) ? along + rest - c.height : along - Math.max(0, c.height - rest);
        return Math.max(Tokens.space2, Math.min(height - Tokens.space2 - c.height, y));
    }
    Spring { id: dockAlong; spec: Motion.spatialDefault; target: root.alongTarget("dock") }
    Spring { id: navigatorAlong; spec: Motion.spatialDefault; target: root.alongTarget("navigator") }
    Spring { id: workspacesAlong; spec: Motion.spatialDefault; target: root.alongTarget("workspaces") }
    Spring { id: spotlightAlong; spec: Motion.spatialDefault; target: root.alongTarget("spotlight") }
    Spring { id: statusAlong; spec: Motion.spatialDefault; target: root.alongTarget("status") }

    Dock {
        id: dock
        shadow: !root.unified
        solid: root.unified
        x: root.xFor("dock", dockAlong.value)
        y: root.yFor("dock", dockAlong.value)
        vertical: root.barLeft
        opacity: asideFade.value
        enabled: !root.power
    }
    Navigator {
        id: navigator
        shadow: !root.unified
        solid: root.unified
        opacity: root.hideForLock ? 0 : 1
        // Grown into search or the power actions, it's drawn over its neighbours.
        z: searching || power ? 1 : 0
        x: root.xFor("navigator", navigatorAlong.value)
        y: root.yFor("navigator", navigatorAlong.value)
        vertical: root.barLeft
        screenName: (root.modelData?.name ?? "")
    }
    WorkspacesCay {
        id: workspaces
        shadow: !root.unified
        solid: root.unified
        x: root.xFor("workspaces", workspacesAlong.value)
        y: root.yFor("workspaces", workspacesAlong.value)
        vertical: root.barLeft
        screenName: (root.modelData?.name ?? "")
        visible: Config.options.bar.workspacesCay && opacity > 0.01
        opacity: asideFade.value
        enabled: !root.power
    }
    Spotlight {
        id: spotlight
        shadow: !root.unified
        solid: root.unified
        x: root.xFor("spotlight", spotlightAlong.value)
        y: root.yFor("spotlight", spotlightAlong.value)
        vertical: root.barLeft
        opacity: asideFade.value
        enabled: !root.power
    }
    // ── search, on the bottom edge (bar on the left) ───────────
    // A search panel at the bottom center of the screen, hugging the bottom edge: its top
    // corners round (radius-xl) and concave fillets join it to the edge, the results above
    // and the field along its bottom. It grows up out of the edge (spatial-bouncy: it
    // reaches a little past its height, its content riding up with its top, then settles)
    // and sinks back on spatial-fast; while it shows its height follows the results on
    // spatial-default.
    readonly property bool floatOpen: barLeft && searching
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
    // Opening, it rises to its full height (only the grow moves), results and all.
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
        width: Tokens.searchWidthFloating
        height: Math.max(0, floatHeight.value * floatPop.value)
        x: (root.width - width) / 2
        y: root.height - height
        // Reduce motion: it doesn't grow, it fades.
        opacity: Motion.reduceMotion ? floatFade.value : 1
        visible: height >= 1 && opacity > 0.01
        enabled: root.floatOpen
        Accessible.role: Accessible.Dialog
        Accessible.name: "Search"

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
            color: floatingSearch.fill
        }
        EdgeFillet {
            id: searchFilletLeft
            corner: "bottomRight"
            size: floatingSearch.corner
            x: -size
            y: parent.height - size
            color: floatingSearch.fill
        }
        EdgeFillet {
            id: searchFilletRight
            corner: "bottomLeft"
            size: floatingSearch.corner
            x: parent.width
            y: parent.height - size
            color: floatingSearch.fill
        }

        // The content, at its full height from the top edge: it rides up as the panel grows.
        Item {
            anchors.fill: parent
            clip: true
            SearchView {
                id: floatingSearchView
                maxHeight: Tokens.searchHeightFloating - Tokens.space2 * 2
                x: Tokens.space2
                y: floatHeight.value - Tokens.space2 - height
                width: parent.width - Tokens.space2 * 2
                height: implicitHeight
                onMenuRequested: (app, row, at) => appMenu.show(app, "search", row, at)
            }
        }
    }

    // ── the app menu ────────────────────────────────────────────
    // While it's open a click anywhere else on this screen closes it (and goes no further).
    MouseArea {
        id: menuCatcher
        width: appMenu.open ? root.width : 0
        height: appMenu.open ? root.height : 0
        z: 1
        acceptedButtons: Qt.AllButtons
        onPressed: appMenu.hide()
    }
    AppMenu {
        id: appMenu
        z: 2
        barLeft: root.barLeft
        // The keyboard goes back where it was.
        property Item returnTo: null
        onDismissed: {
            if (root.searching)
                root.barLeft ? floatingSearchView.refocus() : navigator.refocusSearch();
            else if (returnTo && root.keyboardActive)
                returnTo.forceActiveFocus();
            returnTo = null;
        }
    }
    Connections {
        target: dock
        function onMenuRequested(app, tile) {
            appMenu.returnTo = tile;
            appMenu.show(app, "dock", tile, null);
        }
    }
    Connections {
        target: navigator
        function onAppMenuRequested(app, row, at) {
            appMenu.show(app, "search", row, at);
        }
    }
    // A menu never outlives its surface's other states.
    Connections {
        target: PanelState
        function onPanelChanged() { if (PanelState.panel !== "search") appMenu.hide(); }
    }

    Status {
        id: status
        shadow: !root.unified
        solid: root.unified
        z: menuOpen ? 1 : 0
        x: root.xFor("status", statusAlong.value)
        y: root.yFor("status", statusAlong.value)
        vertical: root.barLeft
        screenName: (root.modelData?.name ?? "")
        keyboardActive: root.keyboardActive
    }
}
