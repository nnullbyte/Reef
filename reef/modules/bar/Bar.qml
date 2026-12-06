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

// The bar (SURFACES.md → Bar): a style, an edge, a behavior and three zones of cays,
// resolved per monitor by BarLayout. One full-screen surface that never resizes, so a cay
// can grow out of it (a Status menu, search, the power actions) under a resting pointer;
// only the cays take input, the gaps between them click through. What it reserves is
// BarZone's job (one per edge it's on).
//
// Zones: start packs from the bar's start (left, or top on a side edge), end from its far
// end, center is centered on the bar. On the top edge the center zone holds the Island
// slot: its cays split around the Island's resting width (and its second-activity circle).
// Each cay is placed by a CayPlacer: along the bar from `plan`, across it on the edge's
// line, growing away from the edge.
//
// Styles (BarStyles): floating pills (Cays, Harbor, Buoys, Strait's Dock) with shadows and,
// frosted, a blur each; a flush backdrop (Atoll, Jetty, Shoreline) along the whole edge with
// concave fillets at its ends, bulging around a cay that reaches further (the power actions'
// taller cay, a Status menu on a side edge); Sandbar's one pill that beaches into that
// backdrop when a window touches it. The backdrop is drawn for the bottom (or left) edge and
// mirrored for the top (or right), and its blur regions mapped the same way.
// A Tide panel pushes the bar's end aside (its own spring); edit mode slides it off its edge.
PanelWindow {
    id: root

    required property ShellScreen modelData
    screen: modelData
    readonly property string name: modelData?.name ?? ""

    // ── what this monitor's bar is ──────────────────────────────
    readonly property string edge: BarLayout.edge(name)
    readonly property bool vertical: edge === "left" || edge === "right"
    readonly property string styleId: BarLayout.style(name)
    readonly property var sinfo: BarStyles.info(styleId)
    readonly property bool strait: !!sinfo.strait
    readonly property string dockEdge: strait ? BarLayout.opposite(edge) : ""
    // Search grows out of the Navigator along the bottom or top; on a side edge (or with no
    // Navigator in the bar) it's the panel on the bottom edge.
    readonly property bool floatSearch: vertical || !plan.navigatorHere

    anchors {
        top: true
        bottom: true
        left: true
        right: true
    }
    implicitHeight: (modelData?.height ?? 0)
    implicitWidth: (modelData?.width ?? 0)
    exclusionMode: ExclusionMode.Ignore
    color: "transparent"
    WlrLayershell.layer: WlrLayer.Top
    WlrLayershell.namespace: "reef-bar"

    // Changing edge flies the cays over (spatial-slow); Reduce motion crossfades.
    property bool flying: false
    property string _lastEdge: edge
    onEdgeChanged: {
        if (_lastEdge === edge)
            return;
        _lastEdge = edge;
        flying = true;
        flyDone.restart();
        if (Motion.reduceMotion) {
            edgeFade.value = 0;
            edgeFade.velocity = 0;
        }
    }
    Timer {
        id: flyDone
        interval: Motion.spatialSlow.duration * 1.5
        onTriggered: root.flying = false
    }
    Spring {
        id: edgeFade
        spec: Motion.effectsDefault
        target: 1
        value: 1
    }

    // ── the backdrop's look ─────────────────────────────────────
    // Sandbar beaches (goes flush) while a window touches it; the flush styles always are.
    // A window touches the bar when its edge comes within gaps_out (space-4) of the bar's
    // strip, on the monitor's active workspace (ActiveWindow reads window rects only while a
    // bar wants them: Sandbar here, Dodge in BarReveal).
    readonly property rect stripRect: {
        const t = thickness, sx = modelData?.x ?? 0, sy = modelData?.y ?? 0;
        switch (edge) {
        case "top":
            return Qt.rect(sx, sy, width, t);
        case "left":
            return Qt.rect(sx, sy, t, height);
        case "right":
            return Qt.rect(sx + width - t, sy, t, height);
        default:
            return Qt.rect(sx, sy + height - t, width, t);
        }
    }
    readonly property bool windowTouches: ActiveWindow.overlaps(Workspaces.activeOn(name), stripRect, Tokens.space4)
    readonly property bool wantsWindows: !!sinfo.beaches || BarLayout.behavior(name) === "dodge" || (strait && BarLayout.dockBehavior(name) === "dodge")
    onWantsWindowsChanged: ActiveWindow.want("bar:" + name, wantsWindows)
    Component.onCompleted: ActiveWindow.want("bar:" + name, wantsWindows)
    Component.onDestruction: ActiveWindow.want("bar:" + name, false)
    readonly property bool beachedNow: !!sinfo.beaches && windowTouches
    Spring {
        id: beach
        spec: Motion.spatialDefault
        target: root.beachedNow ? 1 : 0
    }
    readonly property bool hasBackdrop: !!sinfo.flush || !!sinfo.beaches
    // 0 = floating pill (Sandbar), 1 = flush along the edge.
    readonly property real flushness: sinfo.flush ? 1 : sinfo.beaches ? beach.value : 0
    // The cays' distance from the screen edge.
    readonly property real edgeGap: sinfo.beaches
        ? Tokens.space2 + (Tokens.barUnifiedPadding - Tokens.space2) * beach.value
        : BarStyles.edgeGap(styleId, false)
    // How far the bar reaches from its edge.
    readonly property real thickness: BarStyles.thickness(styleId)

    // ── placing the cays ────────────────────────────────────────
    readonly property real length: vertical ? height : width
    readonly property var zoneKeys: {
        const z = BarLayout.zones(name);
        let n = 0;
        const keys = list => list.filter(id => !(root.strait && id === "dock")).map(id => id === "spacer" ? "spacer#" + (n++) : id);
        return { start: keys(z.start), center: keys(z.center), end: keys(z.end) };
    }
    readonly property var spacerKeys: zoneKeys.start.concat(zoneKeys.center, zoneKeys.end).filter(k => k.startsWith("spacer#"))
    // The Clock cay just before Status in its zone is docked: Status draws it.
    readonly property bool clockDocked: {
        for (const k of ["start", "center", "end"]) {
            const l = zoneKeys[k];
            const i = l.indexOf("clock");
            if (i >= 0 && l[i + 1] === "status")
                return true;
        }
        return false;
    }
    readonly property var items: ({
            dock: dock,
            navigator: navigator,
            workspaces: workspaces,
            spotlight: spotlight,
            status: status,
            clock: clock
        })
    function itemFor(key) {
        if (key.startsWith("spacer#"))
            return spacers.itemAt(spacerKeys.indexOf(key));
        return items[key] ?? null;
    }
    // In power actions only the Navigator and Status stay; the rest step aside.
    function inLayout(key) {
        if (power && key !== "navigator" && key !== "status")
            return false;
        const c = itemFor(key);
        if (!c || c.folded)
            return false;
        if (key === "dock")
            return Apps.dock.length > 0;
        return true;
    }
    // On a side edge, the length a cay keeps in the column. A Status menu stretches the
    // cay's column, so the cays in its group move along to stay in view.
    function restLength(key) {
        const c = itemFor(key);
        if (!c)
            return 0;
        if (key === "navigator")
            return c.restHeight;
        return c.targetHeight;
    }
    function sizeOf(key) {
        const c = itemFor(key);
        if (!c || !inLayout(key))
            return 0;
        return vertical ? restLength(key) : c.targetWidth;
    }

    // The Island slot (bar on top): the Island's resting width, in the middle of the center
    // zone, and its second-activity circle to its right.
    readonly property bool slotted: BarLayout.islandSlot(name)
    readonly property real slotWidth: slotted ? (BarLayout.islandWidths[name] ?? Tokens.islandCollapsedWidth) : 0
    readonly property real slotExtra: slotted ? (BarLayout.islandExtras[name] ?? 0) : 0

    // Where every cay goes along the bar: { key: { zone, along } }, plus whether the
    // Navigator is in the bar (search grows out of it).
    readonly property var plan: {
        const out = {};
        const g = Tokens.space2;
        const z = zoneKeys;
        const L = length;
        const endInset = vertical ? 0 : rightInset.value;
        let start = z.start.slice(), center = z.center.slice(), end = z.end.slice();
        // The power actions need the Navigator: with none in the bar it comes to the center.
        const navHere = start.includes("navigator") || center.includes("navigator") || end.includes("navigator");
        if (power && !navHere)
            center = ["navigator"];
        let a = g;
        for (const k of start) {
            const s = sizeOf(k);
            out[k] = { zone: "start", along: a };
            if (s > 0.5)
                a += s + g;
        }
        a = L - g - endInset;
        for (const k of end.slice().reverse()) {
            const s = sizeOf(k);
            if (s > 0.5) {
                a -= s;
                out[k] = { zone: "end", along: a };
                a -= g;
            } else {
                out[k] = { zone: "end", along: a };
            }
        }
        const mid = L / 2;
        if (slotted) {
            const half = Math.ceil(center.length / 2);
            let l = mid - slotWidth / 2 - g;
            for (const k of center.slice(0, half).reverse()) {
                const s = sizeOf(k);
                if (s > 0.5) {
                    l -= s;
                    out[k] = { zone: "center", along: l };
                    l -= g;
                } else {
                    out[k] = { zone: "center", along: l };
                }
            }
            let r = mid + slotWidth / 2 + g + slotExtra;
            for (const k of center.slice(half)) {
                const s = sizeOf(k);
                out[k] = { zone: "center", along: r };
                if (s > 0.5)
                    r += s + g;
            }
        } else {
            const sizes = center.map(k => sizeOf(k));
            const shown = sizes.filter(s => s > 0.5);
            const total = shown.reduce((t, s) => t + s, 0) + Math.max(0, shown.length - 1) * g;
            let c = mid - total / 2;
            center.forEach((k, i) => {
                out[k] = { zone: "center", along: c };
                if (sizes[i] > 0.5)
                    c += sizes[i] + g;
            });
        }
        if (strait)
            out.dock = { zone: "center", along: ((dockVertical ? height : width) - (Apps.dock.length > 0 ? (dockVertical ? dock.targetHeight : dock.targetWidth) : 0)) / 2 };
        out.navigatorHere = navHere;
        return out;
    }
    readonly property bool dockVertical: dockEdge === "left" || dockEdge === "right"

    // The line a cay rests on across the bar: its edge-side face. `onDock`: Strait's other edge.
    function edgeLine(e, onDock) {
        const gap = onDock ? Tokens.space2 : edgeGap;
        const off = onDock ? dockHide : hideOffset;
        const push = onDock && strait && (e === "left" || e === "right") && e === ccSide ? rightInset.value : 0;
        switch (e) {
        case "top":
            return gap - off;
        case "left":
            return gap - off + push;
        case "right":
            return width - gap + off - push;
        default:
            return height - gap + off;
        }
    }

    // ── hiding: edit mode, Dodge and Auto-hide ─────────────────
    // How far the cays are slid off their edge (BarReveal drives `slideOut`, 0–1).
    property real slideOut: 0
    property real dockSlideOut: 0
    // Strait: search or the power actions sink the Dock's edge into it.
    Spring {
        id: dockSink
        spec: Motion.spatialDefault
        target: root.strait && (root.searching || root.power) ? 1 : 0
    }
    readonly property real hideOffset: editHide.value + slideOut * (thickness + Tokens.space4)
    readonly property real dockHide: editHide.value + Math.max(dockSlideOut, dockSink.value) * (Tokens.cayHeight + Tokens.space2 + Tokens.space4)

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
            pearlFrom = IslandState.bodyRect(root.name, width);
            pearlHandedOff = false;
            IslandState.pearlScreen = root.name;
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
            if (Monitors.showing("bar") !== root.name)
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
    // The control center opens from the right, or from the left when the bar (or Strait's
    // controls edge) is on the right. It pushes the bar's end only where they meet.
    readonly property string ccSide: edge === "right" ? "left" : "right"
    readonly property bool pushable: Config.options.bar.panelsPushBar && PanelState.screenName === name
    Spring {
        id: rightInset
        spec: Motion.spatialDefault
        target: root.pushable && PanelState.panel === "controlCenter" ? Tokens.panelWidth : 0
    }
    // The edit island (EditMode.qml) takes the bar's place: the bar slides off its edge,
    // except while the bar itself or the wallpaper is being edited.
    readonly property bool editHidden: PanelState.panel === "editMode" && PanelState.screenName === name
        && PanelState.editSection !== "bar" && PanelState.editSection !== "wallpaper"
    Spring {
        id: editHide
        spec: Motion.spatialDefault
        target: root.editHidden ? root.backdropReach + Tokens.radiusXl + Tokens.space4 : 0
    }
    // How far the cays reach across the bar from the screen edge.
    readonly property real backdropReach: {
        let r = 0;
        for (const k in items) {
            const c = items[k];
            if (!c.visible || c.opacity < 0.01)
                continue;
            r = Math.max(r, vertical ? c.width : c.height);
        }
        return Math.max(thickness, r + edgeGap * 2);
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

    // ── the backdrop (flush styles, Sandbar) ───────────────────
    // Drawn in canonical coordinates (the bar along the bottom, or down the left) inside a
    // frame mirrored for the top and right edges.
    readonly property bool flipX: edge === "right"
    readonly property bool flipY: edge === "top"
    function mapRect(r) {
        return Qt.rect(flipX ? width - r.x - r.width : r.x, flipY ? height - r.y - r.height : r.y, r.width, r.height);
    }
    function cRect(c) {
        return mapRect(Qt.rect(c.x, c.y, c.width, c.height));
    }
    function flipCorner(c) {
        let s = c;
        if (flipY)
            s = s.startsWith("top") ? "bottom" + s.slice(3) : "top" + s.slice(6);
        if (flipX)
            s = s.endsWith("Left") ? s.slice(0, -4) + "Right" : s.slice(0, -5) + "Left";
        return s;
    }
    function mix(a, b, t) {
        return Qt.rgba(a.r + (b.r - a.r) * t, a.g + (b.g - a.g) * t, a.b + (b.b - a.b) * t, a.a + (b.a - a.a) * t);
    }
    Spring {
        id: backdropFade
        spec: Motion.effectsDefault
        target: root.hasBackdrop ? 1 : 0
    }

    Item {
        id: canon
        anchors.fill: parent
        transform: Scale {
            origin.x: root.width / 2
            origin.y: root.height / 2
            xScale: root.flipX ? -1 : 1
            yScale: root.flipY ? -1 : 1
        }
        opacity: edgeFade.value

        Item {
            id: backdrop
            readonly property real t: root.flushness
            // Floating (Sandbar): a cay-height pill space-2 off the edge and the screen's ends.
            readonly property real thickness: Tokens.cayHeight + (root.thickness - Tokens.cayHeight) * (root.sinfo.flush ? 1 : t)
            readonly property real off: Tokens.space2 * (1 - t)
            readonly property real length: root.vertical ? height : width
            readonly property real radius: thickness / 2 * (1 - t)
            readonly property real filletSize: Tokens.radiusXl * t
            readonly property color fill: root.mix(Colors.chrome(Colors.surfaceContainer), Colors.chromeBackdrop(Colors.surfaceContainerLow), t)
            readonly property real hide: root.hideOffset
            x: root.vertical ? off - hide : off
            y: root.vertical ? off : root.height - off - thickness + hide
            width: root.vertical ? thickness : root.width - off * 2 - rightInset.value
            height: root.vertical ? root.height - off * 2 : thickness
            opacity: backdropFade.value
            visible: opacity > 0.001

            RectangularShadow {
                anchors.fill: parent
                radius: backdrop.radius
                offset.x: Colors.shadowFloat.x
                offset.y: Colors.shadowFloat.y
                blur: Colors.shadowFloat.blur
                color: Colors.shadowFloat.color
                cached: true
                opacity: 1 - backdrop.t
                visible: !Colors.frosted && opacity > 0.01
            }
            Rectangle {
                anchors.fill: parent
                radius: backdrop.radius
                color: backdrop.fill
                border.width: Colors.frosted && backdrop.t < 0.5 ? 1 : 0
                border.color: Colors.frostEdge
            }
            // Where it meets the desktop, at both ends.
            EdgeFillet {
                id: startFillet
                size: backdrop.filletSize
                x: root.vertical ? parent.width : 0
                y: root.vertical ? 0 : -height
                corner: root.vertical ? "topLeft" : "bottomLeft"
                color: backdrop.fill
                visible: size >= 1 && !statusBulge.atStart && !navigatorBulge.atStart
            }
            EdgeFillet {
                id: endFillet
                size: backdrop.filletSize
                x: root.vertical ? parent.width : parent.width - width
                y: root.vertical ? parent.height - height : -height
                corner: root.vertical ? "bottomLeft" : "bottomRight"
                color: backdrop.fill
                visible: size >= 1 && !statusBulge.atEnd && !navigatorBulge.atEnd
            }

            // Only the part of the backdrop around a cay that reaches further out grows with it.
            Bulge {
                id: statusBulge
                cay: status
                active: root.vertical && backdrop.t > 0.99
            }
            Bulge {
                id: navigatorBulge
                cay: navigator
                active: !(navigator.searching && !root.vertical) && backdrop.t > 0.99
            }
        }
    }

    // A bulge of the backdrop around one cay: as long as the cay plus bar-unified-padding on
    // both sides, as deep as the cay reaches past the backdrop, with radius-xl outer corners
    // and concave fillets where it leaves the backdrop. Touching an end of the bar, its corner
    // there runs flush along the screen edge and flares out instead. Drawn beside the
    // backdrop, never over it, so a frosted (translucent) one doesn't double. Canonical
    // coordinates (the backdrop's); "along" runs down the side bar or across the bottom one.
    component Bulge: Item {
        id: bulge
        property Item cay
        property bool active: true
        readonly property color fill: backdrop.fill
        readonly property real thickness: backdrop.thickness
        readonly property rect cr: cay ? root.cRect(cay) : Qt.rect(0, 0, 0, 0)
        readonly property real outer: !cay ? 0 : root.vertical ? cr.x - backdrop.x + cr.width + root.edgeGap
            : backdrop.y + backdrop.height - cr.y + root.edgeGap
        readonly property real depth: active && cay && cay.visible && cay.opacity > 0.01 ? Math.max(0, outer - thickness) : 0
        readonly property real u0: !cay ? 0 : Math.max(0, (root.vertical ? cr.y - backdrop.y : cr.x - backdrop.x) - root.edgeGap)
        readonly property real u1: !cay ? 0 : Math.min(backdrop.length, (root.vertical ? cr.y - backdrop.y + cr.height : cr.x - backdrop.x + cr.width) + root.edgeGap)
        readonly property real len: Math.max(0, u1 - u0)
        readonly property bool shown: depth > 0.5 && len > 0.5
        readonly property bool atStart: shown && u0 < 0.5
        readonly property bool atEnd: shown && u1 > backdrop.length - 0.5
        readonly property real f: Math.min(Tokens.radiusXl, depth)
        readonly property real r: Math.min(Tokens.radiusXl, depth, len / 2)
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
            Rectangle {
                x: root.vertical ? -bulge.r : (bulge.atStart ? -bulge.r : 0)
                y: root.vertical ? (bulge.atStart ? -bulge.r : 0) : 0
                width: parent.width + bulge.r * (root.vertical ? 1 : (bulge.atStart ? 1 : 0) + (bulge.atEnd ? 1 : 0))
                height: parent.height + bulge.r * (root.vertical ? (bulge.atStart ? 1 : 0) + (bulge.atEnd ? 1 : 0) : 1)
                radius: bulge.r
                color: bulge.fill
            }
        }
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
        EdgeFillet {
            id: flare
            visible: bulge.atStart || bulge.atEnd
            x: root.vertical ? bulge.thickness + bulge.depth : (bulge.atStart ? 0 : backdrop.length - size)
            y: root.vertical ? (bulge.atStart ? 0 : backdrop.length - size) : -bulge.depth - size
            corner: root.vertical ? (bulge.atStart ? "topLeft" : "bottomLeft") : (bulge.atStart ? "bottomLeft" : "bottomRight")
            color: bulge.fill
        }
    }
    // Window coordinates of canonical pieces, for the blur regions.
    function realRect(r) {
        return mapRect(Qt.rect(r.x, r.y, r.width, r.height));
    }
    function bulgeArea(b) {
        return realRect(root.vertical ? Qt.rect(backdrop.x + b.thickness - b.r, backdrop.y + b.u0, b.depth + b.r, b.len)
            : Qt.rect(backdrop.x + b.u0, backdrop.y - b.depth, b.len, b.depth + b.r));
    }
    function filletAt(f) {
        const r = realRect(Qt.rect(backdrop.x + f.x, backdrop.y + f.y, f.width, f.height));
        return Qt.point(r.x, r.y);
    }

    // ── behind the overview and edit mode ───────────────────────
    // The overview's background is drawn here, across the whole screen: one light scrim and
    // one compositor blur, under the overview's own surface (which then draws only its
    // cards) and under the cays. Two surfaces each blurring their own part left a seam at
    // the bar's edge, since a blur can't see past its region. The overview drives
    // overviewDim and overviewBlurred (Overview.qml). Edit mode's dim (no blur) covers the
    // bar's strip, matching the desktop's edit scrim beside it frame by frame (Desktop.qml).
    readonly property bool overviewOpen: PanelState.panel === "overview" && PanelState.screenName === root.name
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
        x: root.edge === "right" ? root.width - root.thickness : 0
        y: root.edge === "bottom" ? root.height - root.thickness : 0
        width: root.vertical ? root.thickness : root.width
        height: root.vertical ? root.height : root.thickness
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

    // Blur: behind the power actions and the overview, and, frosted, behind the backdrop
    // with its fillets and bulges, or (floating styles) behind exactly each pill.
    readonly property bool backdropFrost: backdrop.visible && backdrop.opacity > 0.5
    readonly property bool pillFrost: !hasBackdrop || backdropFade.value < 0.5
    BackgroundEffect.blurRegion: Region {
        Region { item: powerBlur }
        Region { item: overviewBlur }
        FrostRegion {
            bounds: Qt.rect(0, 0, root.width, root.height)
            shown: root.backdropFrost
            area: root.realRect(Qt.rect(backdrop.x, backdrop.y, backdrop.width, backdrop.height))
            cornerRadius: backdrop.radius
        }
        FrostRegion {
            bounds: Qt.rect(0, 0, root.width, root.height)
            shown: root.backdropFrost && statusBulge.shown
            area: root.bulgeArea(statusBulge)
            cornerRadius: statusBulge.r
        }
        FrostRegion {
            bounds: Qt.rect(0, 0, root.width, root.height)
            shown: root.backdropFrost && navigatorBulge.shown
            area: root.bulgeArea(navigatorBulge)
            cornerRadius: navigatorBulge.r
        }
        FilletRegion {
            bounds: Qt.rect(0, 0, root.width, root.height)
            shown: root.backdropFrost && statusBulge.shown && statusBulge.fillA.visible
            at: root.filletAt(Qt.rect(statusBulge.fillA.x, statusBulge.fillA.y, statusBulge.fillA.size, statusBulge.fillA.size))
            corner: root.flipCorner(statusBulge.fillA.corner)
            size: statusBulge.fillA.size
        }
        FilletRegion {
            bounds: Qt.rect(0, 0, root.width, root.height)
            shown: root.backdropFrost && statusBulge.shown && statusBulge.fillB.visible
            at: root.filletAt(Qt.rect(statusBulge.fillB.x, statusBulge.fillB.y, statusBulge.fillB.size, statusBulge.fillB.size))
            corner: root.flipCorner(statusBulge.fillB.corner)
            size: statusBulge.fillB.size
        }
        FilletRegion {
            bounds: Qt.rect(0, 0, root.width, root.height)
            shown: root.backdropFrost && statusBulge.shown && statusBulge.flare.visible
            at: root.filletAt(Qt.rect(statusBulge.flare.x, statusBulge.flare.y, statusBulge.flare.size, statusBulge.flare.size))
            corner: root.flipCorner(statusBulge.flare.corner)
            size: statusBulge.flare.size
        }
        FilletRegion {
            bounds: Qt.rect(0, 0, root.width, root.height)
            shown: root.backdropFrost && navigatorBulge.shown && navigatorBulge.fillA.visible
            at: root.filletAt(Qt.rect(navigatorBulge.fillA.x, navigatorBulge.fillA.y, navigatorBulge.fillA.size, navigatorBulge.fillA.size))
            corner: root.flipCorner(navigatorBulge.fillA.corner)
            size: navigatorBulge.fillA.size
        }
        FilletRegion {
            bounds: Qt.rect(0, 0, root.width, root.height)
            shown: root.backdropFrost && navigatorBulge.shown && navigatorBulge.fillB.visible
            at: root.filletAt(Qt.rect(navigatorBulge.fillB.x, navigatorBulge.fillB.y, navigatorBulge.fillB.size, navigatorBulge.fillB.size))
            corner: root.flipCorner(navigatorBulge.fillB.corner)
            size: navigatorBulge.fillB.size
        }
        FilletRegion {
            bounds: Qt.rect(0, 0, root.width, root.height)
            shown: root.backdropFrost && startFillet.visible
            at: root.filletAt(Qt.rect(startFillet.x, startFillet.y, startFillet.size, startFillet.size))
            corner: root.flipCorner(startFillet.corner)
            size: startFillet.size
        }
        FilletRegion {
            bounds: Qt.rect(0, 0, root.width, root.height)
            shown: root.backdropFrost && endFillet.visible
            at: root.filletAt(Qt.rect(endFillet.x, endFillet.y, endFillet.size, endFillet.size))
            corner: root.flipCorner(endFillet.corner)
            size: endFillet.size
        }
        FrostRegion {
            bounds: Qt.rect(0, 0, root.width, root.height)
            shown: (root.pillFrost || root.strait) && dock.visible && dock.opacity > 0.5 && !dock.bare
            area: Qt.rect(dock.x, dock.y, dock.width, dock.height)
            cornerRadius: dock.shapeRadius
        }
        FrostRegion {
            bounds: Qt.rect(0, 0, root.width, root.height)
            shown: root.pillFrost && navigator.visible && navigator.opacity > 0.5 && !navigator.bare
            area: Qt.rect(navigator.x, navigator.y, navigator.width, navigator.height)
            cornerRadius: navigator.shapeRadius
        }
        FrostRegion {
            bounds: Qt.rect(0, 0, root.width, root.height)
            shown: root.pillFrost && workspaces.visible && workspaces.opacity > 0.5 && !workspaces.bare
            area: Qt.rect(workspaces.x, workspaces.y, workspaces.width, workspaces.height)
            cornerRadius: workspaces.shapeRadius
        }
        FrostRegion {
            bounds: Qt.rect(0, 0, root.width, root.height)
            shown: root.pillFrost && spotlight.visible && spotlight.opacity > 0.5 && !spotlight.bare
            area: Qt.rect(spotlight.x, spotlight.y, spotlight.width, spotlight.height)
            cornerRadius: spotlight.shapeRadius
        }
        FrostRegion {
            bounds: Qt.rect(0, 0, root.width, root.height)
            shown: (root.pillFrost || status.grown) && status.visible && status.opacity > 0.5 && (!status.bare || status.grown)
            area: Qt.rect(status.x, status.y, status.width, status.height)
            cornerRadius: status.shapeRadius
        }
        FrostRegion {
            bounds: Qt.rect(0, 0, root.width, root.height)
            shown: root.pillFrost && clock.visible && clock.opacity > 0.5 && !clock.bare && clock.width > 1
            area: Qt.rect(clock.x, clock.y, clock.width, clock.height)
            cornerRadius: clock.shapeRadius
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
            shown: floatingSearch.visible && floatingSearch.opacity > 0.5 && floatingSearch.onEdge
            area: Qt.rect(floatingSearch.x, floatingSearch.y + floatingSearch.height / 2, floatingSearch.width, floatingSearch.height / 2)
        }
        FilletRegion {
            bounds: Qt.rect(0, 0, root.width, root.height)
            shown: floatingSearch.visible && floatingSearch.opacity > 0.5 && floatingSearch.onEdge
            at: Qt.point(floatingSearch.x + searchFilletLeft.x, floatingSearch.y + searchFilletLeft.y)
            corner: searchFilletLeft.corner
            size: searchFilletLeft.size
        }
        FilletRegion {
            bounds: Qt.rect(0, 0, root.width, root.height)
            shown: floatingSearch.visible && floatingSearch.opacity > 0.5 && floatingSearch.onEdge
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
    // Centered in the space beside the bar.
    Row {
        id: powerRow
        readonly property real freeX: root.edge === "left" ? root.thickness : 0
        readonly property real freeY: root.edge === "top" ? root.thickness : 0
        readonly property real freeH: root.height - (root.vertical ? 0 : root.thickness)
        x: freeX + Tokens.powerClockInset
        y: freeY + (freeH - height) / 2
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
        if (!pearlOut && IslandState.pearlScreen === root.name)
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
            Lock.handoff = { screen: root.name, x: powerPearl.x, y: powerPearl.y, w: powerPearl.width, h: powerPearl.height };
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
        Region { item: clock }
    }

    Spring {
        id: asideFade
        spec: Motion.effectsFast
        target: root.power ? 0 : 1
    }

    // ── the cays ────────────────────────────────────────────────
    // A style draws them as pills (floating: with shadows; on a backdrop: solid, no shadow)
    // or bare items on the shared surface.
    readonly property bool cayShadow: !hasBackdrop && !!sinfo.pills
    readonly property bool caySolid: hasBackdrop
    readonly property bool cayBare: !sinfo.pills

    CayPlacer { bar: root; cay: dock; key: "dock"; onDock: root.strait }
    CayPlacer { bar: root; cay: navigator; key: "navigator" }
    CayPlacer { bar: root; cay: workspaces; key: "workspaces" }
    CayPlacer { bar: root; cay: spotlight; key: "spotlight" }
    CayPlacer { bar: root; cay: status; key: "status" }
    CayPlacer { bar: root; cay: clock; key: "clock" }

    Item {
        id: cays
        anchors.fill: parent
        opacity: edgeFade.value
        z: 1

        Dock {
            id: dock
            shadow: root.cayShadow || root.strait
            solid: root.caySolid && !root.strait
            bare: root.cayBare && !root.strait
            opacity: asideFade.value
            enabled: !root.power
        }
        Navigator {
            id: navigator
            shadow: root.cayShadow
            solid: root.caySolid
            bare: root.cayBare && !searching && !power
            searchHere: !root.floatSearch
            opacity: root.hideForLock ? 0 : 1
            // Grown into search or the power actions, it's drawn over its neighbours.
            z: searching || power ? 1 : 0
            screenName: root.name
        }
        WorkspacesCay {
            id: workspaces
            shadow: root.cayShadow
            solid: root.caySolid
            bare: root.cayBare
            screenName: root.name
            opacity: asideFade.value
            enabled: !root.power
        }
        Spotlight {
            id: spotlight
            shadow: root.cayShadow
            solid: root.caySolid
            bare: root.cayBare
            opacity: asideFade.value
            enabled: !root.power
            noSystem: BarLayout.has(root.name, "sonar")
            skip: root.slotted ? IslandState.activity : ""
        }
        ClockCay {
            id: clock
            shadow: root.cayShadow
            solid: root.caySolid
            bare: root.cayBare
            screenName: root.name
            docked: root.clockDocked || !BarLayout.has(root.name, "clock")
            opacity: asideFade.value
            enabled: !root.power
        }
        Repeater {
            id: spacers
            model: root.spacerKeys
            SpacerCay {
                id: spacer
                required property string modelData
                editing: PanelState.panel === "editMode" && PanelState.editSection === "bar" && PanelState.screenName === root.name
                CayPlacer { bar: root; cay: spacer; key: spacer.modelData }
            }
        }
        Status {
            id: status
            shadow: root.cayShadow
            solid: root.caySolid
            bare: root.cayBare && !menuOpen
            showClock: root.clockDocked
            z: menuOpen ? 1 : 0
            screenName: root.name
            keyboardActive: root.keyboardActive
        }
    }

    // ── search, on the bottom edge (bar on a side, or no Navigator) ─
    // A search panel at the bottom center of the screen, hugging the bottom edge: its top
    // corners round (radius-xl) and concave fillets join it to the edge, the results above
    // and the field along its bottom. It grows up out of the edge (spatial-bouncy: it
    // reaches a little past its height, its content riding up with its top, then settles)
    // and sinks back on spatial-fast; while it shows its height follows the results on
    // spatial-default. With the bar itself on the bottom it floats just above the bar.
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
        // On the bottom edge, or just above a bottom bar.
        readonly property bool onEdge: root.edge !== "bottom"
        readonly property real lift: onEdge ? 0 : root.thickness + Tokens.space2
        x: (root.width - width) / 2
        y: root.height - lift - height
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
            bottomLeftRadius: floatingSearch.onEdge ? 0 : floatingSearch.corner
            bottomRightRadius: floatingSearch.onEdge ? 0 : floatingSearch.corner
            color: floatingSearch.fill
        }
        EdgeFillet {
            id: searchFilletLeft
            visible: floatingSearch.onEdge
            corner: "bottomRight"
            size: floatingSearch.corner
            x: -size
            y: parent.height - size
            color: floatingSearch.fill
        }
        EdgeFillet {
            id: searchFilletRight
            visible: floatingSearch.onEdge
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
        edge: root.dockEdge !== "" && appMenu.fromDock ? root.dockEdge : root.edge
        // The keyboard goes back where it was.
        property Item returnTo: null
        property bool fromDock: false
        onDismissed: {
            if (root.searching)
                root.floatSearch ? floatingSearchView.refocus() : navigator.refocusSearch();
            else if (returnTo && root.keyboardActive)
                returnTo.forceActiveFocus();
            returnTo = null;
        }
    }
    Connections {
        target: dock
        function onMenuRequested(app, tile) {
            appMenu.returnTo = tile;
            appMenu.fromDock = true;
            appMenu.show(app, "dock", tile, null);
        }
    }
    Connections {
        target: navigator
        function onAppMenuRequested(app, row, at) {
            appMenu.fromDock = false;
            appMenu.show(app, "search", row, at);
        }
    }
    // A menu never outlives its surface's other states.
    Connections {
        target: PanelState
        function onPanelChanged() { if (PanelState.panel !== "search") appMenu.hide(); }
    }

}
