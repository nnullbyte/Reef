import QtQuick
import QtQuick.Effects
import Quickshell
import Quickshell.Wayland
import Quickshell.Hyprland
import qs.theme
import qs.services
import qs.components
import qs.modules

// The Island (SURFACES.md → The Island; MOTION.md → Shape follows content).
//
// One pure-black body that morphs between forms with spatial-default:
//   rest      120×32 pill                    (parts/Island-Rest)
//   timer / media / recording  collapsed live activity, wider pill
//   peek      380×64, radius-xl, on hover    (parts/Island-Rest, screens/Working)
//   expanded  520 wide; its tabs are circles to its left, and the other live
//             activities sit in a pill under it, as wide as it (parts/Island-Now)
//   hidden    up behind the top edge while an app is open; pointing at the top
//             center for island-reveal-delay drops it back in over the app.
// With the bar along the top it sits under the bar.
//
// Island style → Notch (island.style, or per monitor): the same body hangs from the top
// edge instead (square top corners, concave notch-fillet fillets joining it to the edge)
// and every form grows down out of it. In a top bar it sits in the bar's line, as deep as
// the cays, never hides, and the bar's center zone splits around it (IslandState.notchSlots).
// The secondary activity's glyph joins the notch's right end instead of a circle beside it;
// opened, the tabs are pills along its top (NotchTabs, with a gear to Settings), Now is a wide
// row (NotchNowTab) and the other live activities sit inside it under a rule.
// The old content fades out (effects-fast) and the new one fades in after
// content-fade-delay. It never reserves space.
PanelWindow {
    id: root

    required property ShellScreen modelData
    screen: modelData

    // Anchored to the top only (centered), or to its corner at Left or Right, and just as wide
    // as it needs to be: the Island's animations then only redraw that part of the screen.
    // It spans the screen only while it moves between places (spatial-slow).
    anchors.top: true
    readonly property bool wide: moveSpring.value < 0.999
    anchors.left: wide || (placed.place === "left")
    anchors.right: wide || (placed.place === "right")
    // Where the window starts on the screen, and the body in it.
    readonly property real windowX: anchors.left ? 0 : anchors.right ? screenW - width : (screenW - width) / 2
    readonly property real bodyX: bodyScreenX - windowX
    implicitWidth: (placed.place === "center" ? 0 : Tokens.islandCornerGap + Tokens.space2 + Tokens.islandTab) + Math.max(Tokens.islandNotificationWidth, Tokens.islandPeekWidth + (Tokens.space2 + Tokens.islandCollapsedHeight) * 2,
        Tokens.islandExpandedWidth + (Tokens.space2 + Tokens.islandTab) * 2, Tokens.notchExpandedWidth + Tokens.notchFillet * 2) + shadowRoom * 2
    exclusionMode: ExclusionMode.Ignore
    color: "transparent"
    WlrLayershell.layer: WlrLayer.Top
    WlrLayershell.namespace: "reef-island"

    // While the Island is out being the Pearl (power actions), it isn't here; nor while the
    // lock takes its picture of the desktop (the lock's Pearl comes out of it, so a blurred
    // copy mustn't stay behind).
    readonly property bool away: IslandState.pearlScreen === (modelData?.name ?? "") || Lock.capturing

    // Above the bars: Hyprland stacks surfaces of one layer by when they were mapped, so a bar
    // made after the Island (a component added, the shell starting) would cover it where it
    // shares the bar's line. Remapping it (a frame unmapped) puts it back on top.
    property bool _remapping: false
    visible: !_remapping
    function remap() {
        _remapping = true;
        remapTimer.restart();
    }
    Timer {
        id: remapLater
        interval: 500
        onTriggered: root.remap()
    }
    Timer {
        id: remapTimer
        interval: 60
        onTriggered: root._remapping = false
    }
    Connections {
        target: BarLayout
        function onIdsChanged() { root.remap(); }
    }
    Binding {
        target: root.contentItem
        property: "opacity"
        value: root.away ? 0 : 1
    }
    readonly property var _bodyRect: () => ({
            x: root.windowX + body.x,
            y: body.y,
            w: body.width,
            h: body.height
        })
    // The screen is gone (null) by the time an unplugged monitor's Island is destroyed:
    // unregister under the name it registered with.
    property string _registeredAs: ""
    Component.onCompleted: {
        // The bars are made around the same time: come out on top of them.
        remapLater.start();
        takePlace(true);
        _registeredAs = modelData?.name ?? "";
        IslandState.registerBody(_registeredAs, _bodyRect);
        IslandState.setNotchSlot(_registeredAs, notchSlot, placed.place, notchSpan);
        FirstRun.setTarget(_registeredAs, "island", _bodyRect);
    }
    Component.onDestruction: {
        FirstRun.clearTarget(_registeredAs, "island", _bodyRect);
        IslandState.unregisterBody(_registeredAs, _bodyRect);
        IslandState.setNotchSlot(_registeredAs, 0);
    }

    // Tall enough for the expanded Island plus its shadow; only the body takes input.
    readonly property real shadowRoom: Colors.shadowIsland.blur + Colors.shadowIsland.y * 2
    readonly property real activitiesHeight: activityRows.implicitHeight + Tokens.space3 * 2
    // Room for the tallest of: the expanded Island and its activities pill, the tab
    // circles beside it (taller than a short Island: "Nothing playing"), a notification.
    // (Under a top bar it starts that much lower, so the window is that much taller.)
    implicitHeight: Math.max(Tokens.space2, restY) + Math.max(expandedContent.implicitHeight + Tokens.space4 * 2 + Tokens.space2 + activitiesHeight,
        tabs.implicitHeight, notificationHeight) + shadowRoom

    mask: Region {
        Region { item: body }
        Region { item: revealStrip }
        // Hidden parts keep their size (a Region follows geometry, not visibility).
        Region { item: secondaryCircle.visible ? secondaryCircle : null }
        Region { item: tabs.visible ? tabs : null }
        Region { item: activitiesPill.visible ? activitiesPill : null }
    }

    // ── style ───────────────────────────────────────────────────
    readonly property string screenName: modelData?.name ?? ""
    readonly property bool cfgNotch: Config.monitor(screenName).islandStyle === "notch"
    // A notch with no room anywhere is the Island (below) until there is.
    readonly property bool notch: cfgNotch && !placed.fallback
    readonly property bool notchInBar: notch && PanelState.barCovers(screenName, "top") > 0
    // 0 = Island, 1 = Notch: the corners, the fillets and the resting place morph between them.
    Spring {
        id: notchness
        spec: Motion.spatialDefault
        target: root.notch ? 1 : 0
    }
    // The resting notch: as deep as the cays in a top bar (to the backdrop's edge when it's
    // unified), else the collapsed Island's height.
    readonly property real notchRestHeight: !notchInBar ? Tokens.islandCollapsedHeight
        : BarLayout.notchDepth(screenName)
    readonly property real restHeight: notch ? notchRestHeight : Tokens.islandCollapsedHeight
    // Where the body rests: the top edge (Notch), else space-2 under the edge or a top bar.
    // While edit mode has slid the bar away, it takes the bar's old place.
    // A bar along the top, shown: the Island sits in its line (centered across its cays) when
    // none of its cays is where the Island rests, else under it.
    // (Any bar along the top that's always shown, reserving or not; none while edit mode has
    // slid the bars away.)
    readonly property real topBar: PanelState.barEditHidden(screenName) ? 0 : BarLayout.shownCoverOn(screenName, "top")
    readonly property var topComp: BarLayout.component(screenName, BarLayout.shownCover(screenName, "top").id)
    readonly property bool inBarLine: !notch && topBar > 0 && placed.line
    onInBarLineChanged: if (inBarLine) remap()
    readonly property real restY: notch ? 0
        : inBarLine ? BarLayout.edgeGap(topComp) * BarLayout.scaleOf(topComp) + (Tokens.cayHeight * BarLayout.scaleOf(topComp) - Tokens.islandCollapsedHeight) / 2
        : Math.max(Tokens.space2 + topBar, placed.below)

    // ── placement: Left, Center or Right ("Move out of the way") ─
    // It rests at its position (island.position, per monitor). With Move out of the way on,
    // when something is where it would rest (or peek) there (a top bar's cays, home widgets,
    // the open control center, edit mode's islands: ScreenOccupancy) it takes another of the
    // three, nearest first, and as a last resort goes below its position, under whatever is
    // there. A notch in a top bar stays at its position: the bar makes room for it. A notch
    // with all three taken is the Island (below) until there's room.
    readonly property real screenW: modelData?.width ?? 0
    readonly property string defaultPlace: Config.monitor(screenName).islandPosition
    readonly property bool avoid: Config.options.island.avoid
    readonly property real sideL: BarLayout.shownCoverOn(screenName, "left")
    readonly property real sideR: BarLayout.shownCoverOn(screenName, "right")
    // From the screen side (or a side bar) to the Island's outermost part.
    readonly property real gapL: sideL > 0 ? sideL + Tokens.space2 : Tokens.islandCornerGap
    readonly property real gapR: sideR > 0 ? sideR + Tokens.space2 : Tokens.islandCornerGap
    // Beside the body: the tab circles on its left (opened), the secondary circle on its right;
    // a notch's fillets.
    readonly property real roomLeft: cfgNotch ? Tokens.notchFillet : Tokens.space2 + Tokens.islandTab
    readonly property real roomRight: cfgNotch ? Tokens.notchFillet : Tokens.space2 + Tokens.islandCollapsedHeight
    // The body's left edge on the screen at place `p`, for a body `w` wide.
    function leftFor(p, w) {
        return p === "left" ? gapL + roomLeft : p === "right" ? screenW - gapR - roomRight - w : (screenW - w) / 2;
    }
    // What it needs at rest, peeking or editing, and the secondary circle beside it.
    readonly property real footWidth: Math.max(Tokens.islandPeekWidth, activityWidth(activity === "" ? "rest" : activity), editing ? Tokens.islandEditingWidth : 0)
    function footAt(p) {
        const x = leftFor(p, footWidth);
        return [x - Tokens.space2, x + footWidth + (secondary !== "" || cfgNotch ? roomRight : 0) + Tokens.space2];
    }
    readonly property var plan: {
        const def = defaultPlace;
        const lineMode = !cfgNotch && topBar > 0;
        if (cfgNotch && PanelState.barCovers(screenName, "top") > 0)
            return { place: def, line: false, below: 0, fallback: false };
        const y0 = lineMode ? 0 : cfgNotch ? 0 : Tokens.space2;
        const y1 = lineMode ? topBar : y0 + Math.max(Tokens.islandPeekHeight, editing ? Tokens.islandBannerHeight : 0);
        // Obstacles across the band: [x0, x1, bottom].
        const obs = ScreenOccupancy.on(screenName).filter(r => r.y < y1 && r.y + r.h > y0).map(r => [r.x, r.x + r.w, r.y + r.h]);
        if (lineMode)
            for (const sp of IslandState.topSpansOn(screenName))
                obs.push([sp[0], sp[1], 0]);
        const hits = p => {
            const f = footAt(p);
            return obs.filter(o => o[1] > f[0] && o[0] < f[1]);
        };
        // How far the nearest obstacle is (for choosing a side from Center).
        const room = p => {
            const f = footAt(p);
            return obs.reduce((m, o) => Math.min(m, o[1] <= f[0] ? f[0] - o[1] : o[0] - f[1]), Infinity);
        };
        let order = def === "left" ? ["left", "center", "right"] : def === "right" ? ["right", "center", "left"] : ["center", "left", "right"];
        if (def === "center" && room("right") > room("left"))
            order = ["center", "right", "left"];
        if (!avoid)
            order = [def];
        const free = order.find(p => hits(p).length === 0);
        if (free !== undefined)
            return { place: free, line: lineMode, below: 0, fallback: false };
        if (lineMode || !avoid)
            return { place: def, line: false, below: 0, fallback: false };
        // All three taken: under what's in the way at its position.
        const bottom = hits(def).reduce((m, o) => Math.max(m, o[2]), 0);
        return { place: def, line: false, below: bottom + Tokens.space2, fallback: cfgNotch };
    }
    // The place it's in: the plan, taken up only at rest (nothing open from it or a bar, not
    // pointed at) and after island-place-delay of things staying put, so it never jumps
    // from under the pointer.
    property var placed: ({ place: "center", line: false, below: 0, fallback: false })
    property string fromPlace: "center"
    onPlacedChanged: IslandState.setPlace(screenName, placed)
    readonly property bool placeHeld: expanded || showsPopup || hovered || PanelState.menu !== "" || PanelState.panel === "search" || PanelState.panel === "power"
    onPlanChanged: placeTimer.restart()
    onPlaceHeldChanged: if (!placeHeld) placeTimer.restart()
    Timer {
        id: placeTimer
        interval: Tokens.islandPlaceDelay
        onTriggered: root.takePlace(false)
    }
    function takePlace(now) {
        if (placeHeld && !now)
            return;
        const p = plan;
        if (JSON.stringify(p) === JSON.stringify(placed))
            return;
        if (p.place !== placed.place && !now) {
            fromPlace = placed.place;
            moveSpring.restartFrom(0);
        }
        placed = p;
    }
    Spring {
        id: moveSpring
        spec: Motion.spatialSlow
        target: 1
    }
    readonly property real bodyScreenX: {
        const w = body.width;
        const to = leftFor(placed.place, w);
        return moveSpring.value >= 0.999 ? to : leftFor(fromPlace, w) + (to - leftFor(fromPlace, w)) * moveSpring.value;
    }

    // In a top bar, the notch tells the bar how much of its line it takes at rest.
    readonly property real notchSlot: !notchInBar || away ? 0
        : activityWidth(activity === "" ? "rest" : activity) + (secondary !== "" ? Tokens.space2 + Tokens.islandCollapsedHeight : 0) + Tokens.notchFillet * 2
    // Where it is in the bar's line: Center splits the center zone; Left/Right take the start or
    // end of the line ([x0, x1] on the screen, fillets included).
    readonly property var notchSpan: {
        const w = notchSlot - Tokens.notchFillet * 2;
        const x = leftFor(placed.place, w) - Tokens.notchFillet;
        return [x, x + notchSlot];
    }
    onNotchSlotChanged: IslandState.setNotchSlot(screenName, notchSlot, placed.place, notchSpan)
    onNotchSpanChanged: IslandState.setNotchSlot(screenName, notchSlot, placed.place, notchSpan)

    // ── state ───────────────────────────────────────────────────
    readonly property bool expanded: IslandState.expanded && IslandState.screenName === (modelData?.name ?? "")
    readonly property bool overApps: Workspaces.windowCount(Workspaces.activeOn((modelData?.name ?? ""))) > 0
    // A notch in a top bar stays: the bar's line would have a hole without it.
    // With a bar along the top that stays, the Island stays too (it's part of that line).
    readonly property bool hidesOverApps: overApps && Config.options.motion.islandHoverReveal && !notchInBar && topBar === 0
    readonly property string activity: IslandState.activity
    readonly property bool hovered: bodyHover.hovered
    property bool revealed: false

    // New notifications show on the focused monitor (or the first one with an Island).
    readonly property var popup: Notifications.popup
    readonly property bool showsPopup: !!popup && Monitors.showing("island") === (modelData?.name ?? "")
    readonly property real notificationHeight: notificationContent.implicitHeight + Tokens.space3_5 * 2

    // Edit mode on this monitor: "Editing home · Done" (screens/EditMode), even over apps.
    readonly property bool editing: PanelState.panel === "editMode" && PanelState.screenName === (modelData?.name ?? "")

    // A preset from the Store is on the desktop: "Trying Kelp Side · Go back · Keep" (apps/Store).
    readonly property bool trying: Store.trying !== "" && Monitors.showing("island") === (modelData?.name ?? "")

    readonly property string mode: expanded ? "expanded"
        : showsPopup ? "notification"
        : editing || trying ? "editing"
        : (hovered && activity !== "" && Config.options.island.peek) ? "peek"
        : (hidesOverApps && !revealed && !hovered) ? "hidden"
        : activity !== "" ? activity : "rest"

    // The form the body takes; while hidden it keeps its last visible form.
    property string form: "rest"
    onModeChanged: {
        if (mode !== "hidden")
            form = mode;
        if (Motion.reduceMotion) {
            shownForm = form;
        } else {
            shownForm = "";
            fadeIn.restart();
        }
    }
    property string shownForm: form

    Timer {
        id: fadeIn
        interval: Motion.contentFadeDelay
        onTriggered: root.shownForm = root.form
    }

    readonly property real formWidth: form === "notification" ? Tokens.islandNotificationWidth
        : form === "peek" ? Tokens.islandPeekWidth
        : form === "expanded" ? expandedWidth
        : form === "editing" ? (trying ? tryingRow.implicitWidth + Tokens.space4 : Tokens.islandEditingWidth)
        : activityWidth(form)
    // The Tools tab is narrower (parts/Island-Tools); the Island morphs between them. The
    // Notch's Now tab is its wide row.
    readonly property real expandedWidth: IslandState.tab === "tools" ? Tokens.islandToolsWidth
        : notch && IslandState.tab === "now" ? Tokens.notchExpandedWidth
        : Tokens.islandExpandedWidth
    readonly property real formHeight: form === "peek" ? Tokens.islandPeekHeight
        : form === "expanded" ? expandedContent.implicitHeight + Tokens.space4 * 2
        : form === "notification" ? notificationHeight
        : form === "editing" ? Math.max(Tokens.islandBannerHeight, restHeight)
        : restHeight
    // A resting notch's lower corners are radius-lg (it's no pill); the open forms radius-xl.
    readonly property real formRadius: (form === "peek" || form === "expanded" || form === "notification") ? Tokens.radiusXl
        : notch ? Math.min(Tokens.radiusLg, Tokens.pill(formHeight)) : Tokens.pill(formHeight)

    // ── reveal over apps ────────────────────────────────────────
    Timer {
        id: revealTimer
        interval: Tokens.islandRevealDelay
        onTriggered: root.revealed = true
    }
    Timer {
        id: hideTimer
        interval: Tokens.islandHideDelay
        onTriggered: if (!stripHover.hovered && !bodyHover.hovered && !secondaryHover.hovered && !root.expanded) root.revealed = false
    }
    onHoveredChanged: if (!hovered) hideTimer.restart()
    onHidesOverAppsChanged: if (!hidesOverApps) revealed = false

    // Hidden, a thin strip along the top edge reveals the Island. Revealed, the same
    // zone runs from the top edge down through the Island (and the circle beside it),
    // so a pointer resting anywhere there, including the gap above the Island, keeps it
    // in. Otherwise the Island would drop away from a pointer pinned to the top edge
    // and the strip would bring it straight back, over and over.
    Item {
        id: revealStrip
        x: body.x + (body.width - width) / 2
        y: 0
        width: Math.max(Tokens.islandPeekWidth, body.width + (Tokens.space2 + Tokens.islandCollapsedHeight) * 2)
        height: !root.hidesOverApps ? 0
            : root.mode === "hidden" ? Tokens.islandRevealStrip
            : Math.max(Tokens.islandRevealStrip, body.y + Math.min(body.height, Tokens.islandPeekHeight))
        // Hidden over an app: dragging to the top center brings the Shelf down.
        DropArea {
            id: stripDrop
            anchors.fill: parent
            enabled: Config.options.island.dropToShelf
            onEntered: drag => {
                drag.accept(Qt.CopyAction);
                IslandState.open("shelf", (root.modelData?.name ?? ""));
            }
        }
        HoverHandler {
            id: stripHover
            onHoveredChanged: {
                if (hovered)
                    revealTimer.restart();
                else {
                    revealTimer.stop();
                    hideTimer.restart();
                }
            }
        }
    }

    // ── body ────────────────────────────────────────────────────
    Spring { id: wSpring; spec: Motion.spatialDefault; target: root.formWidth }
    Spring { id: hSpring; spec: Motion.spatialDefault; target: root.formHeight }
    Spring { id: rSpring; spec: Motion.spatialDefault; target: root.formRadius }
    Spring {
        id: ySpring
        spec: Motion.spatialDefault
        target: root.mode === "hidden" ? -(root.formHeight + root.shadowRoom) : root.restY
    }
    Spring {
        id: shadowOpacity
        spec: Motion.effectsDefault
        target: root.overApps || ["peek", "expanded", "notification"].includes(root.form) ? 1 : 0
    }

    // ── secondary activity ──────────────────────────────────────
    // With two live activities, the second shows as a small black circle beside the
    // Island holding just its glyph (in the Notch, at the notch's right end, which grows to
    // hold it). It slides out from behind the Island and follows it
    // through the peek; clicking it (or Super+Shift+I) puts it on the Island. Expanded,
    // every other activity moves into the pill under the Island instead.
    readonly property string secondary: IslandState.secondaryActivity
    readonly property bool secondaryShown: secondary !== "" && !expanded && mode !== "notification"
        && (mode === "peek" || IslandState.isActivity(mode))

    readonly property real secondaryRoom: notch ? secondaryOut.value : 0

    // Collapsed width of an activity (the resting pill for anything else).
    function activityWidth(key) {
        return IslandState.byKey(key)?.width ?? Tokens.islandCollapsedWidth;
    }

    property string shownSecondary: secondary
    onSecondaryChanged: {
        if (Motion.reduceMotion) {
            shownSecondary = secondary;
        } else {
            shownSecondary = "";
            secondaryFade.restart();
        }
    }
    Timer {
        id: secondaryFade
        interval: Motion.contentFadeDelay
        onTriggered: root.shownSecondary = root.secondary
    }

    Spring {
        id: secondaryOut
        spec: Motion.spatialDefault
        target: root.secondaryShown ? Tokens.space2 + Tokens.islandCollapsedHeight : 0
    }
    Spring {
        id: secondaryOpacity
        spec: Motion.effectsDefault
        target: root.secondaryShown ? 1 : 0
    }

    RectangularShadow {
        anchors.fill: secondaryCircle
        radius: secondaryCircle.radius
        offset.x: Colors.shadowIsland.x
        offset.y: Colors.shadowIsland.y
        blur: Colors.shadowIsland.blur
        color: Colors.shadowIsland.color
        opacity: shadowOpacity.value * secondaryOpacity.value * (1 - notchness.value)
        visible: secondaryCircle.visible && opacity > 0.01
    }

    Rectangle {
        id: secondaryCircle
        // Tucked behind the Island's right end, then out beside it; in the Notch, at its end.
        x: root.notch ? body.x + body.width - width - (root.restHeight - height) / 2 : body.x + body.width - width + secondaryOut.value
        y: body.y + (Math.min(body.height, root.form === "peek" ? Tokens.islandPeekHeight : root.restHeight) - height) / 2
        z: root.notch ? 1 : 0
        width: Tokens.islandCollapsedHeight
        height: width
        radius: Tokens.pill(width)
        color: Colors.island
        clip: true
        opacity: secondaryOpacity.value
        visible: opacity > 0.01

        Accessible.role: Accessible.Button
        Accessible.name: I18n.tr("%1. Put on the Island", IslandState.byKey(root.secondary)?.spoken ?? "")

        IslandActivity {
            anchors.fill: parent
            compact: true
            activity: IslandState.byKey(root.shownSecondary || root.secondary)
            opacity: secondaryContent.value
            visible: opacity > 0.01 && root.secondary !== ""
            Spring {
                id: secondaryContent
                spec: Motion.effectsFast
                target: root.shownSecondary !== "" ? 1 : 0
            }
        }

        // Hover state layer
        Rectangle {
            anchors.fill: parent
            radius: parent.radius
            color: Colors.on.island
            opacity: secondaryState.value
            Spring {
                id: secondaryState
                spec: Motion.effectsFast
                target: secondaryTap.pressed ? Tokens.statePressedOpacity : secondaryHover.hovered ? Tokens.stateHoverOpacity : 0
            }
        }

        HoverHandler {
            id: secondaryHover
            cursorShape: Qt.PointingHandCursor
            onHoveredChanged: if (!hovered) hideTimer.restart()
        }
        TapHandler {
            id: secondaryTap
            onTapped: IslandState.swap()
        }
    }

    // ── expanded: tabs and the activities pill ──────────────────
    Spring {
        id: besideOut
        spec: Motion.spatialDefault
        target: root.expanded ? 1 : 0
    }
    Spring {
        id: besideOpacity
        spec: Motion.effectsDefault
        target: root.expanded ? 1 : 0
    }

    // Tabs: circles to the left of the Island, sliding out from behind it.
    IslandTabs {
        id: tabs
        x: body.x - Tokens.space2 - width + (1 - besideOut.value) * (Tokens.space2 + width)
        y: body.y
        opacity: besideOpacity.value * (1 - notchness.value)
        visible: opacity > 0.01
        enabled: root.expanded && !root.notch
        shadowOpacity: shadowOpacity.value
    }

    // The other live activities, in a pill under the Island as wide as it.
    // (The Notch holds them itself, under its tab.)
    readonly property bool activitiesShown: expanded && !notch && activityRows.count > 0
    Spring {
        id: activitiesOpacity
        spec: Motion.effectsDefault
        target: root.activitiesShown ? 1 : 0
    }
    Spring {
        id: activitiesH
        spec: Motion.spatialDefault
        target: root.activitiesShown ? root.activitiesHeight : 0
    }

    RectangularShadow {
        anchors.fill: activitiesPill
        radius: activitiesPill.radius
        offset.x: Colors.shadowIsland.x
        offset.y: Colors.shadowIsland.y
        blur: Colors.shadowIsland.blur
        color: Colors.shadowIsland.color
        opacity: shadowOpacity.value * activitiesOpacity.value
        visible: activitiesPill.visible && opacity > 0.01
    }

    Rectangle {
        id: activitiesPill
        x: body.x + (body.width - width) / 2
        y: body.y + body.height + Tokens.space2 * besideOut.value
        width: body.width
        height: activitiesH.value
        radius: Math.min(Tokens.radiusXl, height / 2)
        color: Colors.island
        clip: true
        opacity: activitiesOpacity.value
        visible: opacity > 0.01
        enabled: root.activitiesShown

        Accessible.role: Accessible.Grouping
        Accessible.name: I18n.tr("Live activities")

        IslandActivities {
            id: activityRows
            x: Tokens.space3
            y: Tokens.space3
            // As wide as the Island is for its tab (Tools is narrower), so nothing is cut off.
            width: root.expandedWidth - Tokens.space3 * 2
        }
    }

    RectangularShadow {
        anchors.fill: body
        radius: body.radius
        offset.x: Colors.shadowIsland.x
        offset.y: Colors.shadowIsland.y
        blur: Colors.shadowIsland.blur
        color: Colors.shadowIsland.color
        opacity: shadowOpacity.value
        visible: opacity > 0.01 && body.y > -body.height
    }

    Rectangle {
        id: body
        x: root.bodyX
        y: ySpring.value
        // The Notch's end grows to hold the secondary activity.
        width: wSpring.value + root.secondaryRoom
        height: hSpring.value
        radius: Math.min(rSpring.value, height / 2)
        // Square against the top edge as a notch.
        topLeftRadius: radius * (1 - notchness.value)
        topRightRadius: radius * (1 - notchness.value)
        color: Colors.island
        clip: true

        Accessible.role: Accessible.Grouping
        Accessible.name: I18n.tr("The Island")

        HoverHandler {
            id: bodyHover
        }

        // Drop files or text anywhere on the Island: it opens on the Shelf and keeps them.
        DropArea {
            id: bodyDrop
            anchors.fill: parent
            enabled: Config.options.island.dropToShelf
            onEntered: drag => {
                drag.accept(Qt.CopyAction);
                IslandState.open("shelf", (root.modelData?.name ?? ""));
            }
            onDropped: drop => {
                Shelf.addDrop(drop);
                drop.accept(Qt.CopyAction);
            }
        }

        TapHandler {
            enabled: !root.expanded && root.form !== "notification" && root.form !== "editing"
            onTapped: IslandState.open("now", (root.modelData?.name ?? ""))
        }
        // Right-click at rest: the Island's context menu (open a tab, style, position).
        TapHandler {
            acceptedButtons: Qt.RightButton
            enabled: !root.expanded && root.form !== "notification" && root.form !== "editing"
            onTapped: eventPoint => ContextMenus.showAt(body, eventPoint.position.x, eventPoint.position.y, Menus.island(root.screenName), { name: I18n.tr("Island menu") })
        }

        // A notification stays while the pointer is on it or a reply is being typed.
        Binding {
            when: root.form === "notification"
            target: root
            property: "_holdPopup"
            value: bodyHover.hovered || notificationContent.replying
        }

        // Scroll over the Island to move between tabs.
        WheelHandler {
            enabled: root.expanded
            onWheel: event => {
                const tabs = IslandState.builtTabs;
                const i = tabs.indexOf(IslandState.tab) + (event.angleDelta.y < 0 ? 1 : -1);
                if (i >= 0 && i < tabs.length)
                    IslandState.tab = tabs[i];
            }
        }

        // Collapsed activities share one item; its kind follows the form.
        IslandActivity {
            id: activityContent
            x: (parent.width - root.secondaryRoom - width) / 2
            y: (Math.min(parent.height, root.restHeight) - height) / 2
            width: root.formWidth
            height: Tokens.islandCollapsedHeight
            activity: IslandState.byKey(IslandState.isActivity(root.form) ? root.form : root.activity)
            opacity: activityOpacity.value
            visible: opacity > 0.01
            Spring {
                id: activityOpacity
                spec: Motion.effectsFast
                target: IslandState.isActivity(root.shownForm) ? 1 : 0
            }
        }

        // Edit mode: what's being edited (the edit island's section) and Done.
        Item {
            id: editingContent
            anchors.fill: parent
            opacity: editingOpacity.value
            visible: opacity > 0.01
            enabled: root.shownForm === "editing"
            Spring {
                id: editingOpacity
                spec: Motion.effectsFast
                target: root.shownForm === "editing" ? 1 : 0
            }

            // Editing the bars, the rest of the banner opens the Island's card in edit mode.
            MouseArea {
                anchors.fill: parent
                enabled: PanelState.editSection === "bar" && !root.trying
                cursorShape: Qt.PointingHandCursor
                onClicked: PanelState.islandCardRequested(root.screenName)
                Accessible.role: Accessible.Button
                Accessible.name: I18n.tr("Island settings")
                activeFocusOnTab: enabled
                Keys.onReturnPressed: PanelState.islandCardRequested(root.screenName)
            }
            Row {
                id: tryingRow
                visible: root.trying
                x: Tokens.space4
                anchors.verticalCenter: parent.verticalCenter
                rightPadding: Tokens.cayPaddingTight
                spacing: Tokens.space2
                StyledText {
                    anchors.verticalCenter: parent.verticalCenter
                    rightPadding: Tokens.space2
                    style: "tileLabel"
                    color: Colors.on.island
                    text: I18n.tr("Trying %1", Store.byId(Store.trying)?.name ?? "")
                }
                IslandTextButton {
                    height: Tokens.islandBannerButton
                    text: I18n.tr("Go back")
                    textStyle: "chipLabel"
                    onClicked: Store.goBack()
                }
                IslandTextButton {
                    height: Tokens.islandBannerButton
                    text: I18n.tr("Keep")
                    textStyle: "chipLabel"
                    color: Colors.islandAccent
                    contentColor: Colors.on.islandAccent
                    onClicked: Store.keep()
                }
            }
            StyledText {
                visible: !root.trying
                x: Tokens.space4
                anchors.verticalCenter: parent.verticalCenter
                style: "tileLabel"
                color: Colors.on.island
                text: ({ bar: I18n.tr("Editing the bar"), controlCenter: I18n.tr("Editing tiles"), wallpaper: I18n.tr("Wallpaper") })[PanelState.editSection] ?? I18n.tr("Editing home")
            }
            IslandTextButton {
                anchors.right: parent.right
                anchors.rightMargin: Tokens.cayPaddingTight
                anchors.verticalCenter: parent.verticalCenter
                visible: !root.trying
                height: Tokens.islandBannerButton
                text: I18n.tr("Done")
                textStyle: "chipLabel"
                color: Colors.islandAccent
                contentColor: Colors.on.islandAccent
                onClicked: PanelState.closeAll()
            }
        }

        IslandPeek {
            x: (parent.width - root.secondaryRoom - width) / 2
            anchors.verticalCenter: parent.verticalCenter
            width: Tokens.islandPeekWidth
            height: Tokens.islandPeekHeight
            activity: IslandState.byKey(root.activity)
            opacity: peekOpacity.value
            visible: opacity > 0.01
            enabled: root.shownForm === "peek"
            Spring {
                id: peekOpacity
                spec: Motion.effectsFast
                target: root.shownForm === "peek" ? 1 : 0
            }
        }

        IslandNotification {
            id: notificationContent
            x: Tokens.space4
            y: Tokens.space3_5
            width: Tokens.islandNotificationWidth - Tokens.space4 - Tokens.space3_5
            notification: root.popup
            opacity: notificationOpacity.value
            visible: opacity > 0.01
            enabled: root.shownForm === "notification"
            onWantsKeyboard: root.typing = true
            Spring {
                id: notificationOpacity
                spec: Motion.effectsFast
                target: root.shownForm === "notification" ? 1 : 0
            }
        }

        Column {
            id: expandedContent
            x: Tokens.space4
            y: Tokens.space4
            width: root.expandedWidth - Tokens.space4 * 2
            spacing: Tokens.space3_5
            opacity: expandedOpacity.value
            visible: opacity > 0.01
            enabled: root.expanded

            Spring {
                id: expandedOpacity
                spec: Motion.effectsFast
                target: root.shownForm === "expanded" ? 1 : 0
            }

            // Only the current tab is built (the others load as they're picked), so the
            // Island holds one tab's controls, not five. Their state lives in services
            // (IslandState.toolsPage, Clipboard, Shelf, …); Coral's tab stays built once
            // opened, so a half-typed question survives a look at another tab.
            // The Notch's own header: its tabs as pills, and Settings.
            NotchTabs {
                width: parent.width
                visible: root.notch
            }
            Loader {
                width: parent.width
                visible: IslandState.tab === "now"
                active: IslandState.tab === "now"
                sourceComponent: root.notch ? notchNow : islandNow
                Component {
                    id: islandNow
                    NowTab {}
                }
                Component {
                    id: notchNow
                    NotchNowTab {}
                }
            }
            Loader {
                id: shelfTab
                width: parent.width
                visible: IslandState.tab === "shelf"
                active: IslandState.tab === "shelf"
                sourceComponent: ShelfTab {
                    dragOver: bodyDrop.containsDrag || stripDrop.containsDrag
                }
            }
            Loader {
                id: clipboardTab
                width: parent.width
                visible: IslandState.tab === "clipboard"
                active: IslandState.tab === "clipboard"
                sourceComponent: ClipboardTab {}
            }
            Loader {
                id: toolsTab
                width: parent.width
                visible: IslandState.tab === "tools"
                active: IslandState.tab === "tools"
                sourceComponent: ToolsTab {}
            }
            Loader {
                id: coralTab
                width: parent.width
                visible: IslandState.tab === "coral"
                active: IslandState.tab === "coral" || item !== null
                sourceComponent: CoralTab {}
            }
            // The Notch's other live activities, under a rule.
            Rectangle {
                width: parent.width
                height: 1
                visible: notchActivities.visible
                color: Colors.islandContainerHigh
            }
            IslandActivities {
                id: notchActivities
                width: parent.width
                visible: root.notch && count > 0
            }
        }
    }

    // The Notch's fillets: concave corners joining it to the top edge on either side. They
    // ride with the body (up behind the edge when it hides) and grow in with the style.
    EdgeFillet {
        corner: "topRight"
        size: Tokens.notchFillet * notchness.value
        x: body.x - size
        y: body.y
        color: Colors.island
        visible: notchness.value > 0.01 && body.y > -size
    }
    EdgeFillet {
        corner: "topLeft"
        size: Tokens.notchFillet * notchness.value
        x: body.x + body.width
        y: body.y
        color: Colors.island
        visible: notchness.value > 0.01 && body.y > -size
    }

    // Keep awake: inhibit idle while this surface is mapped.
    IdleInhibitor {
        window: root
        enabled: KeepAwake.active
    }

    // ── keyboard while expanded ─────────────────────────────────
    // Tab between controls, Escape or a click elsewhere closes.
    // Typing a reply to a notification also takes the keyboard.
    property bool typing: false
    property bool _holdPopup: false
    on_HoldPopupChanged: Notifications.holdPopup(_holdPopup)
    onPopupChanged: typing = false
    readonly property bool wantsKeys: expanded || (typing && mode === "notification")

    WlrLayershell.keyboardFocus: wantsKeys || trying ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None

    onWantsKeysChanged: {
        if (wantsKeys) {
            if (expanded)
                focusFirst.restart();
            else
                armGrab.restart();
        } else {
            grab.armed = false;
        }
    }

    // A new tab while open (a tab circle, Super+V): focus moves into it.
    Connections {
        target: IslandState
        function onTabChanged() {
            if (root.expanded)
                focusFirst.restart();
        }
    }

    Timer {
        id: focusFirst
        interval: 1
        onTriggered: {
            keys.forceActiveFocus();
            // The tab's own first control: the clipboard search, the calculator, …
            const tab = ({ shelf: shelfTab, clipboard: clipboardTab, tools: toolsTab, coral: coralTab })[IslandState.tab];
            tab?.item?.focusFirst();
            armGrab.restart();
        }
    }
    Timer {
        id: armGrab
        interval: 150
        onTriggered: grab.armed = root.wantsKeys
    }

    Item {
        id: keys
        focus: true
        Keys.onTabPressed: keys.nextItemInFocusChain(true)?.forceActiveFocus()
    }

    Shortcut {
        sequence: "Escape"
        enabled: root.wantsKeys || root.trying
        onActivated: root.expanded ? IslandState.close() : root.trying ? Store.goBack() : Notifications.closePopup()
    }

    HyprlandFocusGrab {
        id: grab
        property bool armed: false
        // A click in a context menu (the menu host) is inside.
        windows: [root].concat(ContextMenus.hosts[root.screenName] ? [ContextMenus.hosts[root.screenName]] : [])
        active: root.wantsKeys && armed
        onCleared: root.expanded ? IslandState.close() : (root.typing = false)
    }
}
