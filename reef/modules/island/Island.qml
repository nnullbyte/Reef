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
// The old content fades out (effects-fast) and the new one fades in after
// content-fade-delay. It never reserves space.
PanelWindow {
    id: root

    required property ShellScreen modelData
    screen: modelData

    // Anchored to the top only, so it's centered and just as wide as it needs to be:
    // the Island's animations then only redraw that part of the screen.
    anchors.top: true
    // Edit mode's islands at the top (editing the bar or the wallpaper with the bar along the
    // bottom): the Island steps aside to the top-left corner (spatial-slow) to give them the
    // room. The surface spans the screen only while it's aside or on its way.
    readonly property bool aside: PanelState.editAtTop(modelData?.name ?? "")
    Spring {
        id: asideSpring
        spec: Motion.spatialSlow
        target: root.aside ? 1 : 0
    }
    readonly property bool wide: aside || asideSpring.value > 0.001
    anchors.left: wide
    anchors.right: wide
    // Where the body sits: centered, or space-4 from the left edge.
    readonly property real bodyX: (width - body.width) / 2 * (1 - asideSpring.value) + Tokens.space4 * asideSpring.value
    implicitWidth: Math.max(Tokens.islandNotificationWidth, Tokens.islandPeekWidth + (Tokens.space2 + Tokens.islandCollapsedHeight) * 2,
        Tokens.islandExpandedWidth + (Tokens.space2 + Tokens.islandTab) * 2) + shadowRoom * 2
    exclusionMode: ExclusionMode.Ignore
    color: "transparent"
    WlrLayershell.layer: WlrLayer.Top
    WlrLayershell.namespace: "reef-island"

    // While the Island is out being the Pearl (power actions), it isn't here; nor while the
    // lock takes its picture of the desktop (the lock's Pearl comes out of it, so a blurred
    // copy mustn't stay behind).
    readonly property bool away: IslandState.pearlScreen === (modelData?.name ?? "") || Lock.capturing
    Binding {
        target: root.contentItem
        property: "opacity"
        value: root.away ? 0 : 1
    }
    readonly property var _bodyRect: () => ({
            x: ((root.modelData?.width ?? 0) - root.width) / 2 + body.x,
            y: body.y,
            w: body.width,
            h: body.height
        })
    // The screen is gone (null) by the time an unplugged monitor's Island is destroyed:
    // unregister under the name it registered with.
    property string _registeredAs: ""
    Component.onCompleted: {
        publishSlot();
        _registeredAs = modelData?.name ?? "";
        IslandState.registerBody(_registeredAs, _bodyRect);
    }
    Component.onDestruction: IslandState.unregisterBody(_registeredAs, _bodyRect)

    // Tall enough for the expanded Island plus its shadow; only the body takes input.
    readonly property real shadowRoom: Colors.shadowIsland.blur + Colors.shadowIsland.y * 2
    readonly property real activitiesHeight: activityRows.implicitHeight + Tokens.space3 * 2
    // Room for the tallest of: the expanded Island and its activities pill, the tab
    // circles beside it (taller than a short Island: "Nothing playing"), a notification.
    implicitHeight: Tokens.space2 + Math.max(expandedContent.implicitHeight + Tokens.space4 * 2 + Tokens.space2 + activitiesHeight,
        tabs.implicitHeight, notificationHeight) + shadowRoom

    mask: Region {
        Region { item: body }
        Region { item: revealStrip }
        Region { item: secondaryCircle }
        Region { item: tabs }
        Region { item: activitiesPill }
    }

    // ── state ───────────────────────────────────────────────────
    readonly property bool expanded: IslandState.expanded && IslandState.screenName === (modelData?.name ?? "")
    readonly property bool overApps: Workspaces.windowCount(Workspaces.activeOn((modelData?.name ?? ""))) > 0
    readonly property bool hidesOverApps: overApps && Config.options.motion.islandHoverReveal
    readonly property string activity: IslandState.activity
    readonly property bool hovered: bodyHover.hovered
    property bool revealed: false

    // New notifications show on the focused monitor (or the first one with an Island).
    readonly property var popup: Notifications.popup
    readonly property bool showsPopup: !!popup && Monitors.showing("island") === (modelData?.name ?? "")
    readonly property real notificationHeight: notificationContent.implicitHeight + Tokens.space3_5 * 2

    // Edit mode on this monitor: "Editing home · Done" (screens/EditMode), even over apps.
    readonly property bool editing: PanelState.panel === "editMode" && PanelState.screenName === (modelData?.name ?? "")

    // ── the Island slot (SURFACES.md → Bar on top) ──────────────
    // With the bar on top the Island sits in the middle of its center zone: on the cay line
    // (floating styles) or hanging from the backdrop as a notch (flush styles). It's always
    // shown there (inside the bar's exclusive zone), and its peek, expanded body and
    // notifications flare out below the bar from a neck as wide as its resting form.
    readonly property string screenName: modelData?.name ?? ""
    readonly property bool slotted: BarLayout.islandSlot(screenName)
    readonly property bool notched: BarLayout.notch(screenName)
    readonly property real barThickness: BarLayout.thickness(screenName)
    readonly property bool flared: slotted && ["peek", "expanded", "notification", "editing"].includes(form)
    readonly property real restWidth: activityWidth(IslandState.isActivity(activity) ? activity : "")
    function publishSlot() {
        BarLayout.setIslandWidth(screenName, restWidth, secondaryShown ? Tokens.space2 + Tokens.islandCollapsedHeight : 0);
    }
    onRestWidthChanged: publishSlot()
    onSecondaryShownChanged: publishSlot()
    onSlottedChanged: publishSlot()

    readonly property string mode: expanded ? "expanded"
        : showsPopup ? "notification"
        : editing ? "editing"
        : (hovered && activity !== "" && Config.options.island.peek) ? "peek"
        : (hidesOverApps && !revealed && !hovered && !slotted) ? "hidden"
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
        : form === "editing" ? Tokens.islandEditingWidth
        : activityWidth(form)
    // The Tools tab is narrower (parts/Island-Tools); the Island morphs between them.
    readonly property real expandedWidth: IslandState.tab === "tools" ? Tokens.islandToolsWidth : Tokens.islandExpandedWidth
    readonly property real formHeight: form === "peek" ? Tokens.islandPeekHeight
        : form === "expanded" ? expandedContent.implicitHeight + Tokens.space4 * 2
        : form === "notification" ? notificationHeight
        : form === "editing" ? Tokens.islandBannerHeight
        : Tokens.islandCollapsedHeight
    readonly property real formRadius: (form === "peek" || form === "expanded" || form === "notification") ? Tokens.radiusXl : formHeight / 2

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
        target: root.mode === "hidden" ? -(root.formHeight + root.shadowRoom)
            : root.flared ? root.barThickness + (root.notched ? Tokens.barNotchDepth : 0)
            : root.notched ? root.barThickness + Tokens.barNotchDepth - root.formHeight
            : root.slotted ? BarLayout.slotCenter(root.screenName) - root.formHeight / 2
            : Tokens.space2
    }
    Spring {
        id: shadowOpacity
        spec: Motion.effectsDefault
        target: root.slotted ? (root.flared ? 1 : 0) : root.overApps || ["peek", "expanded", "notification"].includes(root.form) ? 1 : 0
    }

    // ── secondary activity ──────────────────────────────────────
    // With two live activities, the second shows as a small black circle beside the
    // Island holding just its glyph. It slides out from behind the Island and follows it
    // through the peek; clicking it (or Super+Shift+I) puts it on the Island. Expanded,
    // every other activity moves into the pill under the Island instead.
    readonly property string secondary: IslandState.secondaryActivity
    readonly property bool secondaryShown: secondary !== "" && !expanded && mode !== "notification"
        && (mode === "peek" || IslandState.isActivity(mode))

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
        opacity: shadowOpacity.value * secondaryOpacity.value
        visible: secondaryCircle.visible && opacity > 0.01
    }

    Rectangle {
        id: secondaryCircle
        // Tucked behind the Island's right end, then out beside it.
        x: body.x + body.width - width + secondaryOut.value
        y: body.y + (Math.min(body.height, Tokens.islandPeekHeight) - height) / 2
        width: Tokens.islandCollapsedHeight
        height: width
        radius: width / 2
        color: Colors.island
        clip: true
        opacity: secondaryOpacity.value
        visible: opacity > 0.01

        Accessible.role: Accessible.Button
        Accessible.name: (IslandState.byKey(root.secondary)?.spoken ?? "") + ". Put on the Island"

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
        opacity: besideOpacity.value
        visible: opacity > 0.01
        enabled: root.expanded
        shadowOpacity: shadowOpacity.value
    }

    // The other live activities, in a pill under the Island as wide as it.
    readonly property bool activitiesShown: expanded && activityRows.count > 0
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
        Accessible.name: "Live activities"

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

    // The neck (and the notch): the Island's resting width, joining the slot to a body
    // that flares out below the bar, or hanging the notch from the top edge.
    Spring {
        id: neckFade
        spec: Motion.effectsDefault
        target: root.slotted && (root.flared || root.notched) ? 1 : 0
    }
    Spring {
        id: neckWidth
        spec: Motion.spatialDefault
        target: root.flared ? root.restWidth : wSpring.target
    }
    Item {
        id: neck
        readonly property real topY: root.notched ? 0 : BarLayout.slotCenter(root.screenName) - Tokens.islandCollapsedHeight / 2
        x: (root.width - width) / 2
        y: topY
        width: root.flared ? neckWidth.value : body.width
        height: Math.max(0, body.y - topY + Math.min(body.height / 2, Tokens.radiusXl))
        opacity: neckFade.value
        visible: opacity > 0.01
        Rectangle {
            anchors.fill: parent
            topLeftRadius: root.notched ? 0 : Tokens.islandCollapsedHeight / 2
            topRightRadius: topLeftRadius
            color: Colors.island
        }
        // Where the body flares out of the neck.
        EdgeFillet {
            visible: root.flared
            size: Tokens.islandNeckFillet
            x: -size
            y: body.y - neck.y - size
            corner: "bottomRight"
            color: Colors.island
        }
        EdgeFillet {
            visible: root.flared
            size: Tokens.islandNeckFillet
            x: parent.width
            y: body.y - neck.y - size
            corner: "bottomLeft"
            color: Colors.island
        }
        // Where the notch leaves the flush bar.
        EdgeFillet {
            visible: root.notched
            size: Tokens.barNotchFillet
            x: -size
            y: root.barThickness - neck.y
            corner: "topRight"
            color: Colors.island
        }
        EdgeFillet {
            visible: root.notched
            size: Tokens.barNotchFillet
            x: parent.width
            y: root.barThickness - neck.y
            corner: "topLeft"
            color: Colors.island
        }
    }

    Rectangle {
        id: body
        x: root.bodyX
        y: ySpring.value
        width: wSpring.value
        height: hSpring.value
        radius: Math.min(rSpring.value, height / 2)
        color: Colors.island
        clip: true

        Accessible.role: Accessible.Grouping
        Accessible.name: "The Island"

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
            width: root.formWidth
            height: Tokens.islandCollapsedHeight
            anchors.centerIn: parent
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

            StyledText {
                x: Tokens.space4
                anchors.verticalCenter: parent.verticalCenter
                style: "tileLabel"
                color: Colors.on.island
                text: ({ bar: "Editing the bar", controlCenter: "Editing tiles", wallpaper: "Wallpaper" })[PanelState.editSection] ?? "Editing home"
            }
            IslandTextButton {
                anchors.right: parent.right
                anchors.rightMargin: Tokens.cayPaddingTight
                anchors.verticalCenter: parent.verticalCenter
                height: Tokens.islandBannerButton
                text: "Done"
                textStyle: "chipLabel"
                color: Colors.islandAccent
                contentColor: Colors.on.islandAccent
                onClicked: PanelState.closeAll()
            }
        }

        IslandPeek {
            width: Tokens.islandPeekWidth
            height: Tokens.islandPeekHeight
            anchors.centerIn: parent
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
            Loader {
                width: parent.width
                visible: IslandState.tab === "now"
                active: IslandState.tab === "now"
                sourceComponent: NowTab {}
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
        }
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

    WlrLayershell.keyboardFocus: wantsKeys ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None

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
        enabled: root.wantsKeys
        onActivated: root.expanded ? IslandState.close() : Notifications.closePopup()
    }

    HyprlandFocusGrab {
        id: grab
        property bool armed: false
        windows: [root]
        active: root.wantsKeys && armed
        onCleared: root.expanded ? IslandState.close() : (root.typing = false)
    }
}
