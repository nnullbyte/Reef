import QtQuick
import QtQuick.Effects
import qs.theme
import qs.services
import qs.components
import qs.modules.island

// The lock screen on one monitor (SURFACES.md → Lock screen; screens/Lock, parts/Pearl-Lock).
// Hosted by a WlSessionLockSurface, or by an overlay for the preview.
//
// The desktop as it was, blurred (lock.background "blur"; else the wallpaper), and the Pearl
// (its face, or the Island's main activity: media is a small player). Bottom center, three
// compact pills in a row, after end-4's ii: you (an account glyph and name, then a keyboard
// glyph and the layout, which switches on a click), the password field (each character a
// shape, then a blinking caret, and a round arrow) and Sleep, Power off and Restart as bare
// glyphs. They grow out of the bar's cays (Dock, Navigator, Status) where they were and go
// back into them on unlock. Bottom right: the battery.
//
// Entry (MOTION.md → Island → Pearl): the Pearl starts as the resting Island at the top
// center, drops and rounds into its shape as it grows to pearl-lock-size on
// spatial-bouncy, stretching as it falls and squashing as it lands. One hero: everything
// else only fades in after it. It leaves the Island black and takes its own color on the
// way. A wrong password rocks it. A correct
// password folds it back toward the Island while the rest fades, then the lock lifts.
FocusScope {
    id: root

    // The monitor it covers: its Island is where the Pearl comes from and goes back to.
    property string screenName: ""
    readonly property bool leaving: Lock.unlocking
    // Locked from the power actions: the Pearl already out there carries on from where it
    // is instead of dropping from the Island. Read once, when the lock appears.
    property var handoff: null
    readonly property bool fromPearl: handoff !== null && !leaving
    readonly property string wallpaper: Config.options.look.wallpaper
    readonly property string snapshot: Lock.blurBackground ? (Lock.snapshots[screenName] ?? "") : ""
    // The bar's cays the islands come from (Lock.barFrom), or null: they rise from below.
    readonly property var barFrom: Lock.barFrom[screenName] ?? null

    // 0 = the resting Island, 1 = the Pearl in place. It drops in on spatial-bouncy,
    // overshoots and bounces back; leaving folds it up with spatial-default.
    Spring {
        id: form
        spec: root.leaving ? Motion.spatialDefault : Motion.spatialBouncy
        target: 0
    }
    // Everything but the Pearl, and the Pearl's own clock.
    Spring {
        id: content
        spec: Motion.effectsDefault
        target: form.target === 1 && form.value > 0.75 ? 1 : 0
    }

    // The lock surface learns its monitor a moment after it's made: the entry waits for it,
    // so a Pearl handed over from the power actions is found.
    property bool _entered: false
    Component.onCompleted: if (screenName !== "") Qt.callLater(enter)
    onScreenNameChanged: if (screenName !== "" && !_entered) Qt.callLater(enter)
    function enter() {
        if (_entered)
            return;
        _entered = true;
        if (Lock.handoff && Lock.handoff.screen === screenName)
            handoff = Lock.handoff;
        form.target = 1;
        dock.target = 1;
        bgBlur.target = 1;
        field.focusField();
    }
    onLeavingChanged: {
        if (leaving) {
            form.target = 0;
            dock.target = 0;
        }
    }

    // 0 = the bar's cays, 1 = the islands in their row. Leaving folds them back.
    Spring {
        id: dock
        spec: Motion.spatialDefault
        target: 0
    }
    // The desktop blurs as the lock comes up.
    Spring {
        id: bgBlur
        spec: Motion.effectsSlow
        target: 0
    }

    Connections {
        target: Lock
        function onFailed() {
            field.fail();
            pearl.wobble();
        }
    }

    // The preview closes with Escape (the field takes the first one to clear itself).
    Keys.onEscapePressed: {
        if (Lock.preview)
            Lock.showPreview(false);
    }

    // ── background ──────────────────────────────────────────────
    Rectangle {
        anchors.fill: parent
        color: Colors.surface
    }
    Image {
        anchors.fill: parent
        visible: root.wallpaper !== "" && shot.status !== Image.Ready
        // Not before it has a size: a sourceSize of 0 decodes the picture at full size.
        source: root.wallpaper !== "" && width > 0 ? "file://" + root.wallpaper : ""
        fillMode: Image.PreserveAspectCrop
        asynchronous: true
        sourceSize.width: root.width
    }
    Image {
        id: shot
        anchors.fill: parent
        visible: false
        source: root.snapshot
        fillMode: Image.PreserveAspectCrop
        cache: false
    }
    MultiEffect {
        anchors.fill: parent
        visible: shot.status === Image.Ready
        source: shot
        autoPaddingEnabled: false
        blurEnabled: true
        blurMax: Tokens.lockBlur
        blur: bgBlur.value
    }
    Rectangle {
        anchors.fill: parent
        visible: shot.status === Image.Ready
        color: Colors.scrim
        opacity: bgBlur.value * Tokens.lockScrimOpacity
    }

    HomeLogo {
        x: Tokens.space8
        y: Tokens.space8 - (Tokens.lockLogo - Tokens.iconMd) / 2
        size: Tokens.lockLogo
        color: Colors.on.surface
        opacity: content.value
    }

    // ── the Pearl ───────────────────────────────────────────────
    // Centered in the space above the islands, whose bottom edge is the bar cays'.
    readonly property real edgeGap: Config.options.bar.unified ? Tokens.barUnifiedPadding : Tokens.space2
    readonly property real rowY: height - edgeGap - Tokens.lockIslandHeight
    // From an island's edge to the round button or picture inside it.
    readonly property real inset: (Tokens.lockIslandHeight - Tokens.lockIslandButton) / 2
    readonly property real bottomRow: height - rowY + Tokens.space8
    readonly property real columnTop: (height - bottomRow - Tokens.pearlLockSize) / 2

    Pearl {
        id: pearl

        readonly property real t: form.value
        // Where it starts: the handed-over Pearl, else this monitor's Island (and where
        // it folds back to on unlock).
        readonly property var from: root.fromPearl ? root.handoff : IslandState.bodyRect(root.screenName, root.width)
        readonly property real placeX: (root.width - Tokens.pearlLockSize) / 2
        readonly property real fall: root.columnTop - from.y

        x: from.x + (placeX - from.x) * t
        y: from.y + fall * t
        width: from.w + (Tokens.pearlLockSize - from.w) * t
        height: from.h + (Tokens.pearlLockSize - from.h) * t

        activity: Config.options.lock.activity
        // A handed-over Pearl keeps its shape and content; leaving folds into the pill.
        resting: form.target !== 1 && !root.fromPearl
        spec: form.spec
        // Black while it's the Island, its own color once it's out.
        islandTint: root.fromPearl ? 0 : 1 - form.value
        contentOpacity: root.fromPearl ? 1 : content.value
        // The drop stretches it; the bounce at the bottom squashes it.
        travel: form.velocity * fall
    }

    // ── bottom center: user, password, power ────────────────────
    // Three pills after end-4's ii (surface-container-lowest, radius-full, shadow-float):
    // lock-island-height tall, space-3 apart, round lock-island-button buttons inset evenly,
    // text in body-lg, their bottom edge where the bar's is. Each grows out of the bar cay it replaces (Lock.barFrom) and goes
    // back into it on unlock; without a bar they rise into place.
    function _from(key, item) {
        const r = barFrom?.[key] ?? barFrom?.navigator ?? null;
        if (r)
            return r;
        return { x: row.x + item.x, y: row.y + Tokens.space8, w: item.width, h: item.height };
    }

    // The cays' shapes, flying from the bar into the row.
    Repeater {
        model: [
            { key: "dock", item: userIsland },
            { key: "navigator", item: field },
            { key: "status", item: powerIsland }
        ]
        Item {
            id: shell
            required property var modelData
            readonly property Item item: modelData.item
            readonly property var from: root._from(modelData.key, item)
            readonly property real t: dock.value
            visible: item.visible
            x: from.x + (row.x + item.x - from.x) * t
            y: from.y + (row.y + item.y - from.y) * t
            width: Math.max(0, from.w + (item.width - from.w) * t)
            height: Math.max(0, from.h + (item.height - from.h) * t)
            opacity: root.barFrom ? 1 : Math.max(0, Math.min(1, t))

            RectangularShadow {
                anchors.fill: parent
                visible: !Colors.frosted
                radius: Math.min(width, height) / 2
                offset.x: Colors.shadowFloat.x
                offset.y: Colors.shadowFloat.y
                blur: Colors.shadowFloat.blur
                color: Colors.shadowFloat.color
            }
            // The bar cay's color darkening into the pill's on the way.
            Rectangle {
                anchors.fill: parent
                radius: Math.min(width, height) / 2
                readonly property real k: root.barFrom ? Math.max(0, Math.min(1, shell.t)) : 1
                readonly property color a: Colors.surfaceContainer
                readonly property color b: Colors.surfaceContainerLowest
                // Frosted: see-through over the blurred desktop (it's already blurred, so no
                // compositor blur is needed), edged with a hairline.
                color: Qt.rgba(a.r + (b.r - a.r) * k, a.g + (b.g - a.g) * k, a.b + (b.b - a.b) * k, Colors.frost)
                border.width: Colors.frosted ? 1 : 0
                border.color: Colors.frostEdge
            }
        }
    }

    Row {
        id: row
        x: (root.width - width) / 2
        y: root.rowY
        spacing: Tokens.space3
        opacity: content.value

        // You: an account glyph (or your picture) and name, then the keyboard layout (a
        // keyboard glyph and its code, lowercase); a click on the layout switches it.
        Item {
            id: userIsland
            visible: Config.options.lock.user
            width: userRow.implicitWidth + Tokens.space2_5 + Tokens.space3_5 - Tokens.space2
            height: Tokens.lockIslandHeight

            Row {
                id: userRow
                x: Tokens.space2_5
                anchors.verticalCenter: parent.verticalCenter
                spacing: Tokens.space2

                Icon {
                    anchors.verticalCenter: parent.verticalCenter
                    visible: Lock.avatar === ""
                    name: "account_circle"
                    filled: true
                    size: Tokens.iconMd
                    color: Colors.on.surface
                }
                ShapeImage {
                    anchors.verticalCenter: parent.verticalCenter
                    visible: Lock.avatar !== ""
                    width: Tokens.iconLg
                    height: Tokens.iconLg
                    shape: "circle"
                    source: Lock.avatar
                    color: Colors.primaryContainer
                }
                StyledText {
                    anchors.verticalCenter: parent.verticalCenter
                    style: "bodyLg"
                    text: Lock.displayName
                }
                // The layout: a pill behind it on hover, like a Status item.
                Item {
                    id: layoutChip
                    anchors.verticalCenter: parent.verticalCenter
                    visible: Keyboard.short !== ""
                    width: layoutRow.implicitWidth + Tokens.space2 * 2
                    height: Tokens.lockIslandChip

                    activeFocusOnTab: Keyboard.multiple
                    Accessible.role: Accessible.Button
                    Accessible.name: "Keyboard layout " + Keyboard.layout
                    Keys.onReturnPressed: Keyboard.next()
                    Keys.onSpacePressed: Keyboard.next()

                    Rectangle {
                        anchors.fill: parent
                        radius: height / 2
                        color: Colors.surfaceContainerHigh
                        opacity: Keyboard.multiple && (layoutMouse.containsMouse || layoutChip.activeFocus) ? 1 : 0
                        border.width: layoutChip.activeFocus ? 2 : 0
                        border.color: Colors.primary
                        Behavior on opacity { MotionAnimation { spec: Motion.effectsFast } }
                    }
                    Row {
                        id: layoutRow
                        anchors.centerIn: parent
                        spacing: Tokens.space2
                        Icon {
                            anchors.verticalCenter: parent.verticalCenter
                            name: "keyboard"
                            size: Tokens.iconMd
                            color: Colors.on.surface
                        }
                        StyledText {
                            anchors.verticalCenter: parent.verticalCenter
                            style: "bodyLg"
                            text: Keyboard.short.toLowerCase()
                        }
                    }
                    MouseArea {
                        id: layoutMouse
                        anchors.fill: parent
                        enabled: Keyboard.multiple
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: Keyboard.next()
                    }
                }
            }
        }

        PasswordField {
            id: field
            focus: true
            width: Tokens.lockPasswordWidth
            height: Tokens.lockIslandHeight
            // The pill is its shell's (behind it), so frosted it isn't doubled; the field
            // only tints error-container on a wrong password.
            fillColor: "transparent"
            backdropColor: Colors.chrome(Colors.surfaceContainerLow)
            inkColor: Colors.on.surface
            contentPadding: Tokens.space4
            shapeSpacing: Tokens.space1
            caret: true
            submitSize: Tokens.lockIslandButton
            submitRadius: Tokens.lockIslandButton / 2
            busy: Lock.busy || Lock.unlocking
            onSubmitted: text => Lock.submit(text)
        }

        // Sleep, Power off and Restart: bare glyphs, a circle behind one on hover.
        Item {
            id: powerIsland
            visible: Config.options.lock.powerButtons
            width: powerRow.implicitWidth + root.inset * 2
            height: Tokens.lockIslandHeight

            Row {
                id: powerRow
                anchors.centerIn: parent
                spacing: Tokens.spaceHalf

                Repeater {
                    model: [
                        { icon: "bedtime", label: "Sleep", run: () => Session.suspend() },
                        { icon: "power_settings_new", label: "Power off", danger: true, run: () => Session.poweroff() },
                        { icon: "restart_alt", label: "Restart", run: () => Session.reboot() }
                    ]
                    CayButton {
                        required property var modelData
                        readonly property bool danger: modelData.danger ?? false
                        anchors.verticalCenter: parent.verticalCenter
                        size: Tokens.lockIslandButton
                        iconSize: Tokens.iconMd
                        icon: modelData.icon
                        label: modelData.label
                        filled: false
                        contentColor: Colors.on.surface
                        // Power off warns on hover or focus, as in the power actions.
                        selected: danger && (hovered || activeFocus)
                        selectedColor: Colors.errorContainer
                        selectedContentColor: Colors.on.errorContainer
                        // The preview only shows the lock screen: its power buttons do nothing.
                        onClicked: Lock.locked ? modelData.run() : console.info("Lock preview:", modelData.label, "(not run)")
                    }
                }
            }
        }
    }

    // ── bottom right: battery (and the layout without You), as a small island ──
    readonly property bool statusShown: Config.options.lock.status && (Battery.present || (!Config.options.lock.user && Keyboard.short !== ""))
    Rectangle {
        visible: root.statusShown
        x: root.width - root.edgeGap - width
        y: root.rowY
        width: statusRow.implicitWidth + Tokens.space4 * 2
        height: Tokens.lockIslandHeight
        radius: height / 2
        color: Colors.chrome(Colors.surfaceContainerLowest)
        border.width: Colors.frosted ? 1 : 0
        border.color: Colors.frostEdge
        opacity: content.value

        Row {
            id: statusRow
            anchors.centerIn: parent
            spacing: Tokens.space2

            Icon {
                anchors.verticalCenter: parent.verticalCenter
                visible: Battery.present
                name: Battery.icon
                size: Tokens.iconMd
                color: Battery.low ? Colors.error : Colors.on.surfaceVariant
                Accessible.ignored: false
                Accessible.name: Battery.label
            }
            StyledText {
                anchors.verticalCenter: parent.verticalCenter
                visible: Battery.present
                style: "bodyLg"
                text: Battery.percent
            }
            StyledText {
                anchors.verticalCenter: parent.verticalCenter
                visible: !Config.options.lock.user && Keyboard.short !== ""
                style: "keyboardLayout"
                color: Colors.on.surfaceVariant
                text: Keyboard.short
                Accessible.name: "Keyboard layout " + Keyboard.layout
            }
        }
    }
}
