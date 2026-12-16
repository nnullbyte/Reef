import QtQuick
import QtQuick.Effects
import qs.theme
import qs.services
import qs.components
import qs.modules.island

// The lock screen on one monitor (SURFACES.md → Lock screen; screens/Lock, parts/Pearl-Lock).
// Hosted by a WlSessionLockSurface, or by an overlay for the preview.
//
// The desktop as it was, blurred (lock.background "blur"; else the wallpaper), in two stages:
//
//   Locked: the face (lock.face): a big clock in one of the Pixel-like styles (LockClock),
//   or the Pearl. Bottom left, the weather and battery; bottom center (clock face only), the
//   Island's main activity; bottom right, Sleep, Power off and Restart. Any key or a click
//   goes on to the password, and that key is the password's first character.
//
//   Password (lock.password):
//     minimal   the face stays; the password joins a row of pills at the bottom: you, the
//               field, and the power buttons (Pearl face, flying in from the corner) or the
//               activity (clock face, sliding over from the center).
//     windowed  the face recedes (the Pearl flies into your picture) and three windows open:
//               the middle one with your picture, name, @login and the field, the side ones
//               (sliding out from behind it, left first) with home widgets (lock.windows).
//
//   It goes back to Locked after lock-idle-return with no typing, or on Escape.
//
// The login screen (sddm/) runs this same file with Lock.greeter on: the pills and the
// middle window add the session and, with more than one person, who logs in.
//
// Every pill is one item that springs between its places (spatial-default) and fades and
// pops in or out (effects-default, spatial-bouncy) as the stage changes, so a change is
// one continuous motion and can be interrupted. Coming up, the pills grow out of the bar's
// cays where they were (Lock.barFrom; without a bar they rise into place); unlocking sends
// them back as the Pearl folds into the Island (MOTION.md → Island → Pearl).
FocusScope {
    id: root

    // The monitor it covers: its Island is where the Pearl comes from and goes back to.
    property string screenName: ""
    readonly property bool leaving: Lock.unlocking
    readonly property var opts: Config.options.lock
    readonly property bool pearlFace: opts.face === "pearl"
    readonly property bool windowed: opts.password === "windowed"

    // Locked from the power actions: the Pearl already out there carries on from where it
    // is instead of dropping from the Island. Read once, when the lock appears.
    property var handoff: null
    readonly property bool fromPearl: handoff !== null && !leaving
    readonly property string wallpaper: Config.wallpaperImage
    readonly property string snapshot: Lock.blurBackground ? (Lock.snapshots[screenName] ?? "") : ""
    // The bar's cays the pills come from (Lock.barFrom), or null: they rise from below.
    readonly property var barFrom: Lock.barFrom[screenName] ?? null

    Accessible.role: Accessible.Pane
    Accessible.name: password ? I18n.tr("Lock screen, password") : I18n.tr("Lock screen. Press any key to unlock")

    // ── stages ──────────────────────────────────────────────────
    property string stage: "locked"
    readonly property bool password: stage === "password"
    // The windows' widgets load the first time they're wanted, then stay.
    property bool _windowsWanted: false

    // Goes on to the password; `text` (the key that woke it) is its first character.
    function wake(text) {
        if (leaving)
            return;
        if (!password) {
            stage = "password";
            if (windowed)
                _windowsWanted = true;
        }
        field.focusField();
        if (text)
            field.type(text);
        idle.restart();
    }
    function rest() {
        if (leaving || Lock.busy || !password)
            return;
        stage = "locked";
        idle.stop();
        field.clear();
        root.forceActiveFocus();
    }
    Timer {
        id: idle
        interval: Tokens.lockIdleReturn
        onTriggered: root.rest()
    }
    Connections {
        target: field
        function onTextChanged() {
            if (!root.password)
                return;
            idle.restart();
            // Each character typed nudges the next digit of the clock.
            if (field.text.length > 0)
                clock.nudge(field.text.length - 1);
        }
    }

    Keys.onPressed: event => {
        if (leaving)
            return;
        if (event.key === Qt.Key_Escape) {
            if (password)
                rest();
            else if (Lock.preview)
                Lock.showPreview(false);
            event.accepted = true;
            return;
        }
        if (!password) {
            const t = event.text;
            wake(t.length === 1 && t.charCodeAt(0) >= 32 ? t : "");
            event.accepted = true;
        }
    }

    // ── motion ──────────────────────────────────────────────────
    // 0 = the resting Island, 1 = the face in place. It drops in on spatial-bouncy,
    // overshoots and bounces back; leaving folds it up with spatial-default.
    Spring {
        id: form
        spec: root.leaving ? Motion.spatialDefault : Motion.spatialBouncy
        target: 0
    }
    // What's inside the pills, and the Pearl's own clock: in once the face is nearly there.
    Spring {
        id: content
        spec: Motion.effectsDefault
        target: form.target === 1 && form.value > 0.75 ? 1 : 0
    }
    // 0 = the bar's cays, 1 = the pills in place. Leaving folds them back.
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
    // The windowed password: the middle window (and the face receding), then the sides.
    Spring {
        id: win
        spec: Motion.spatialDefault
        target: root.password && root.windowed && !root.leaving ? 1 : 0
    }
    property bool _leftOpen: false
    property bool _rightOpen: false
    onPasswordChanged: _sides()
    onLeavingChanged: {
        _sides();
        if (leaving) {
            form.target = 0;
            dock.target = 0;
            idle.stop();
        }
    }
    function _sides() {
        const open = password && windowed && !leaving;
        if (!open) {
            _leftOpen = _rightOpen = false;
            stagger.stop();
        } else if (!_leftOpen) {
            stagger.restart();
        }
    }
    Timer {
        id: stagger
        interval: Tokens.lockWindowStagger / Math.max(0.1, Config.options.motion.speed)
        onTriggered: {
            if (!root._leftOpen) {
                root._leftOpen = true;
                restart();
            } else {
                root._rightOpen = true;
            }
        }
    }
    Spring {
        id: leftIn
        spec: Motion.spatialBouncy
        target: root._leftOpen ? 1 : 0
    }
    Spring {
        id: rightIn
        spec: Motion.spatialBouncy
        target: root._rightOpen ? 1 : 0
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
        if (pearlFace && Lock.handoff && Lock.handoff.screen === screenName)
            handoff = Lock.handoff;
        for (const p of [statusPill, activityPill, userPill, fieldPill, powerPill])
            p.settle();
        form.target = 1;
        dock.target = 1;
        bgBlur.target = 1;
        if (!pearlFace)
            clock.enter();
        root.forceActiveFocus();
    }

    Connections {
        target: Lock
        function onFailed() {
            field.fail();
            pearl.wobble();
            clock.shake();
            idle.restart();
        }
    }

    // ── background ──────────────────────────────────────────────
    Rectangle {
        anchors.fill: parent
        color: Colors.surface
    }
    // The desktop's picture, else the wallpaper, blurred under a scrim so the face reads.
    Image {
        id: wall
        anchors.fill: parent
        visible: false
        // Not before it has a size: a sourceSize of 0 decodes the picture at full size. Only
        // without a picture of the desktop (or when it can't be read): decoding a big
        // wallpaper the lock won't show held up the lock coming up.
        source: root.wallpaper !== "" && width > 0 && (root.snapshot === "" || shot.status === Image.Error) ? "file://" + root.wallpaper : ""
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
        readonly property Image picture: shot.status === Image.Ready ? shot : wall
        visible: picture.status === Image.Ready
        source: picture
        autoPaddingEnabled: false
        blurEnabled: true
        blurMax: Tokens.lockBlur
        blur: bgBlur.value
    }
    Rectangle {
        anchors.fill: parent
        color: Colors.scrim
        opacity: bgBlur.value * Tokens.lockScrimOpacity
    }

    // A click anywhere on the locked stage goes on to the password.
    MouseArea {
        anchors.fill: parent
        onClicked: root.password ? field.focusField() : root.wake("")
    }

    HomeLogo {
        x: Tokens.space8
        y: Tokens.space8 - (Tokens.lockLogo - Tokens.iconMd) / 2
        size: Tokens.lockLogo
        color: Colors.on.surface
        opacity: content.value
    }

    // ── geometry ────────────────────────────────────────────────
    // The pills' bottom edge is the bar cays'.
    readonly property real edgeGap: BarLayout.edgeGap(BarLayout.main) * BarLayout.scaleOf(BarLayout.main)
    readonly property real rowY: height - edgeGap - Tokens.lockIslandHeight
    readonly property real bottomRow: height - rowY + Tokens.space8
    readonly property real columnTop: (height - bottomRow - Tokens.pearlLockSize) / 2

    // The middle window, centered above the row.
    readonly property real winW: Tokens.lockWindowWidth
    readonly property real winH: Tokens.lockWindowHeight
    readonly property real winX: (width - winW) / 2
    readonly property real winY: Math.max(Tokens.space12, (height - bottomRow - winH) / 2)
    readonly property real avatarY: winY + Tokens.space8 + Tokens.space2
    readonly property real winPad: Tokens.space5
    // The middle window's content: centered, or along its left or right edge (lock.windowAlign).
    readonly property string align: opts.windowAlign
    readonly property real avatarX: align === "left" ? winX + winPad
        : align === "right" ? winX + winW - winPad - Tokens.lockAvatar : winX + (winW - Tokens.lockAvatar) / 2
    readonly property int textAlign: align === "left" ? Text.AlignLeft : align === "right" ? Text.AlignRight : Text.AlignHCenter

    // The minimal password's row: you, the field, then the power buttons (Pearl) or the
    // activity (clock).
    readonly property string activityKey: !opts.activity || pearlFace ? ""
        : IslandState.activity !== "" ? IslandState.activity
        : IslandState.settings.media && Media.active ? "media" : ""
    readonly property var row: windowed ? [] : [
            opts.user ? userPill : null,
            fieldPill,
            pearlFace ? (opts.powerButtons && powerActions.length > 0 ? powerPill : null) : (activityKey !== "" ? activityPill : null)
        ].filter(p => p !== null)
    function slot(pill) {
        let total = 0;
        for (const p of row)
            total += p.width;
        total += Tokens.space3 * Math.max(0, row.length - 1);
        let x = (width - total) / 2;
        for (const p of row) {
            if (p === pill)
                return x;
            x += p.width + Tokens.space3;
        }
        return (width - pill.width) / 2;
    }

    // ── the clock ───────────────────────────────────────────────
    // Minimal password: it stays where it is, its digits pulling together; windowed: it
    // recedes behind the windows.
    LockClock {
        id: clock
        visible: !root.pearlFace && opacity > 0.01
        style: root.opts.clock.style
        tone: root.opts.clock.color
        date: root.opts.clock.date
        grab: root.password && !root.leaving ? 1 : 0
        x: (root.width - width) / 2
        width: implicitWidth
        height: implicitHeight
        // Unlocking lifts it away.
        y: (root.height - root.bottomRow - height) / 2 - (root.leaving ? (1 - content.value) * Tokens.space12 : 0)
        scale: 1 - (1 - Tokens.lockFaceWindowed) * win.value
        opacity: (root.leaving ? content.value : 1) * (1 - Math.min(1, win.value * 1.4))
    }

    // ── the side windows (behind the middle one) ────────────────
    LockSideWindow {
        id: leftWindow
        side: "left"
        open: root._leftOpen
        load: root._windowsWanted && root.windowed
        x: root.winX - Tokens.lockWindowGap - width + (1 - leftIn.value) * width / 2
        y: root.winY + (root.winH - height) / 2
        opacity: Math.max(0, Math.min(1, leftIn.value))
        visible: packed.tiles.length > 0 && opacity > 0.01
        // A step behind the middle window.
        transformOrigin: Item.Right
        scale: Tokens.lockSideDepth
    }
    LockSideWindow {
        id: rightWindow
        side: "right"
        open: root._rightOpen
        load: root._windowsWanted && root.windowed
        x: root.winX + root.winW + Tokens.lockWindowGap - (1 - rightIn.value) * width / 2
        y: root.winY + (root.winH - height) / 2
        opacity: Math.max(0, Math.min(1, rightIn.value))
        visible: packed.tiles.length > 0 && opacity > 0.01
        transformOrigin: Item.Left
        scale: Tokens.lockSideDepth
    }

    // ── the middle window ───────────────────────────────────────
    Item {
        id: middle
        x: root.winX
        y: root.winY
        width: root.winW
        height: root.winH
        visible: win.value > 0.01
        opacity: Math.max(0, Math.min(1, win.value * 1.4))
        scale: 0.9 + 0.1 * win.value

        // In front: the deeper shadow (frosted too: the lock's background is a still picture,
        // so a shadow under the glass reads as depth, not as a smudge).
        RectangularShadow {
            anchors.fill: parent
            radius: Tokens.radius2xl
            offset.x: Colors.shadowMenu.x
            offset.y: Colors.shadowMenu.y
            blur: Colors.shadowMenu.blur
            color: Colors.shadowMenu.color
            cached: true
        }
        Rectangle {
            anchors.fill: parent
            radius: Tokens.radius2xl
            color: Colors.chrome(Colors.surfaceContainer)
            border.width: Colors.frosted ? 1 : 0
            border.color: Colors.frostEdge
        }

        // Your picture (the Pearl flies into it), name, @login and keyboard layout.
        ShapeImage {
            id: avatar
            x: root.avatarX - root.winX
            y: root.avatarY - root.winY
            width: Tokens.lockAvatar
            height: Tokens.lockAvatar
            shape: Config.options.user.shape
            source: middle.visible ? Lock.avatar : ""
            icon: "person"
            iconSize: Tokens.lockAvatar / 2
            color: Colors.primaryContainer
            iconColor: Colors.on.primaryContainer
            // With the Pearl it appears as the Pearl arrives.
            opacity: root.pearlFace ? Math.max(0, (win.value - 0.6) / 0.4) : 1
        }
        Column {
            x: root.winPad
            y: avatar.y + avatar.height + Tokens.space4
            width: parent.width - root.winPad * 2
            spacing: Tokens.spaceHalf

            StyledText {
                width: parent.width
                horizontalAlignment: root.textAlign
                elide: Text.ElideRight
                style: "lockWindowName"
                text: Lock.displayName
            }
            StyledText {
                width: parent.width
                visible: Config.options.user.handle && Lock.userName !== ""
                horizontalAlignment: root.textAlign
                elide: Text.ElideRight
                style: "bodyMd"
                color: Colors.on.surfaceVariant
                text: "@" + Lock.userName
            }
            Item {
                width: 1
                height: Tokens.space2
            }
            // The keyboard layout (and, logging in, who and which session).
            Row {
                x: root.align === "left" ? 0 : root.align === "right" ? parent.width - width : (parent.width - width) / 2
                spacing: Tokens.space1
                LayoutChip {}
                UserChip {}
                SessionChip {}
            }
        }
    }

    // ── the Pearl ───────────────────────────────────────────────
    Pearl {
        id: pearl
        visible: root.pearlFace && opacity > 0.01

        readonly property real t: form.value
        // Where it starts: the handed-over Pearl, else this monitor's Island (and where
        // it folds back to on unlock).
        readonly property var from: root.fromPearl ? root.handoff : IslandState.bodyRect(root.screenName, root.width)
        readonly property real placeX: (root.width - Tokens.pearlLockSize) / 2
        readonly property real fall: root.columnTop - from.y
        // In place, then (windowed) into your picture.
        readonly property real a: win.value
        readonly property real baseX: from.x + (placeX - from.x) * t
        readonly property real baseY: from.y + fall * t
        readonly property real baseW: from.w + (Tokens.pearlLockSize - from.w) * t
        readonly property real baseH: from.h + (Tokens.pearlLockSize - from.h) * t

        width: baseW + (Tokens.lockAvatar - baseW) * a
        height: baseH + (Tokens.lockAvatar - baseH) * a
        x: baseX + (root.avatarX - baseX) * a
        y: baseY + (root.avatarY - baseY) * a
        opacity: 1 - Math.max(0, Math.min(1, (a - 0.6) / 0.4))

        activity: root.opts.activity
        // A handed-over Pearl keeps its shape and content; leaving folds into the pill.
        resting: form.target !== 1 && !root.fromPearl
        spec: form.spec
        // Black while it's the Island, its own color once it's out.
        islandTint: root.fromPearl ? 0 : 1 - form.value
        contentOpacity: (root.fromPearl ? 1 : content.value) * (1 - Math.min(1, a * 2))
        // The drop stretches it; the bounce at the bottom squashes it.
        travel: form.velocity * fall
    }

    // The line under the locked Pearl (lock.pearl.companion): it comes in with the Pearl's
    // content, rising into place, stays for the minimal password and leaves with the windows.
    Spring {
        id: companionRise
        spec: Motion.spatialBouncy
        target: content.target
    }
    PearlCompanion {
        id: companion
        kind: root.pearlFace ? root.opts.pearl.companion : "none"
        custom: root.opts.pearl.companionText
        live: root.pearlFace && !(root.password && root.windowed) && !root.leaving
        x: (root.width - width) / 2
        y: root.columnTop + Tokens.pearlLockSize + Tokens.lockCompanionGap + (1 - companionRise.value) * Tokens.space4
        opacity: Math.max(0, Math.min(1, content.value)) * (1 - Math.min(1, win.value * 2))
        visible: kind !== "none" && any && opacity > 0.01
    }

    // ── the pills ───────────────────────────────────────────────
    // Weather and battery, bottom left (locked).
    Pill {
        id: statusPill
        cay: "dock"
        shown: !root.password && root.opts.status && statusRow.any
        tx: root.edgeGap
        ty: root.rowY
        width: statusRow.implicitWidth + Tokens.space4 * 2

        // The weather reads only while someone holds it.
        readonly property bool reading: root.opts.status && !root.password
        property bool _held: false
        function _sync() {
            if (reading === _held)
                return;
            _held = reading;
            reading ? Weather.hold() : Weather.release();
        }
        onReadingChanged: _sync()
        Component.onCompleted: _sync()
        Component.onDestruction: if (_held) Weather.release()

        Row {
            id: statusRow
            readonly property bool any: Weather.ready || Battery.present
            anchors.centerIn: parent
            spacing: Tokens.space2

            Icon {
                anchors.verticalCenter: parent.verticalCenter
                visible: Weather.ready
                name: Weather.icon
                size: Tokens.iconMd
                color: Colors.on.surfaceVariant
            }
            StyledText {
                anchors.verticalCenter: parent.verticalCenter
                visible: Weather.ready
                style: "bodyLg"
                text: Weather.temperature
            }
            Rectangle {
                anchors.verticalCenter: parent.verticalCenter
                visible: Weather.ready && Battery.present
                width: Tokens.spaceHalf * 2
                height: width
                radius: Tokens.pill(width)
                color: Colors.outline
            }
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
        }
    }

    // The Island's activity (clock face): bottom center, then into the password row.
    Pill {
        id: activityPill
        cay: "navigator"
        shown: root.activityKey !== "" && !(root.password && root.windowed)
        tx: root.password && !root.windowed ? root.slot(activityPill) : (root.width - width) / 2
        ty: root.rowY
        width: activity.implicitWidth

        LockActivity {
            id: activity
            anchors.fill: parent
            key: root.activityKey !== "" ? root.activityKey : _last
            live: activityPill.visible
            // Keeps showing what it showed while it fades out.
            property string _last: ""
            Connections {
                target: root
                function onActivityKeyChanged() {
                    if (root.activityKey !== "")
                        activity._last = root.activityKey;
                }
            }
        }
    }

    // You (minimal password): your picture or an account glyph, name, and keyboard layout.
    Pill {
        id: userPill
        cay: "dock"
        shown: root.password && !root.windowed && root.opts.user
        tx: root.slot(userPill)
        ty: root.rowY
        width: userRow.implicitWidth + Tokens.space2_5 + Tokens.space3_5 - Tokens.space2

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
                shape: Config.options.user.shape
                source: userPill.visible ? Lock.avatar : ""
                color: Colors.primaryContainer
            }
            StyledText {
                anchors.verticalCenter: parent.verticalCenter
                style: "bodyLg"
                text: Lock.displayName
            }
            LayoutChip {
                anchors.verticalCenter: parent.verticalCenter
            }
            UserChip {
                anchors.verticalCenter: parent.verticalCenter
            }
            SessionChip {
                anchors.verticalCenter: parent.verticalCenter
            }
        }
    }

    // The password: in the row (minimal) or at the bottom of the middle window.
    Pill {
        id: fieldPill
        cay: "navigator"
        shown: root.password
        fill: root.windowed ? Colors.surfaceContainerHigh : Colors.surfaceContainerLowest
        shadow: !root.windowed
        tx: root.windowed ? root.winX + root.winPad : root.slot(fieldPill)
        ty: root.windowed ? root.winY + root.winH - root.winPad - Tokens.lockWindowField : root.rowY
        width: root.windowed ? root.winW - root.winPad * 2 : Tokens.lockPasswordWidth
        height: root.windowed ? Tokens.lockWindowField : Tokens.lockIslandHeight
        // In the window it comes with the window.
        bodyOpacity: root.windowed ? Math.max(0, Math.min(1, win.value * 1.4)) : 1

        PasswordField {
            id: field
            anchors.fill: parent
            // The pill is the shell's (behind it), so frosted it isn't doubled; the field
            // only tints error-container on a wrong password.
            fillColor: "transparent"
            backdropColor: root.windowed ? "transparent" : Colors.chrome(Colors.surfaceContainerLow)
            inkColor: Colors.on.surface
            contentPadding: Tokens.space4
            shapeSpacing: Tokens.space1
            caret: true
            submitSize: Tokens.lockIslandButton
            submitRadius: Tokens.pill(Tokens.lockIslandButton)
            busy: Lock.busy || Lock.unlocking
            onSubmitted: text => Lock.submit(text)
            onKeystroke: erased => Sounds.keystroke(erased)
        }
    }

    // Sleep, Power off and Restart: bottom right, or (Pearl, minimal password) in the row.
    Pill {
        id: powerPill
        cay: "status"
        shown: root.opts.powerButtons && root.powerActions.length > 0
        tx: root.password && root.pearlFace && !root.windowed ? root.slot(powerPill) : root.width - root.edgeGap - width
        ty: root.rowY
        width: powerRow.implicitWidth + (Tokens.lockIslandHeight - Tokens.lockIslandButton)

        Row {
            id: powerRow
            anchors.centerIn: parent
            spacing: Tokens.spaceHalf

            Repeater {
                model: root.powerActions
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

    // The power buttons, as far as the system allows them (the login screen asks SDDM).
    readonly property var powerActions: [
        { icon: "bedtime", label: I18n.tr("Sleep"), can: Session.canSuspend, run: () => Session.suspend() },
        { icon: "power_settings_new", label: I18n.tr("Power off"), danger: true, can: Session.canPowerOff, run: () => Session.poweroff() },
        { icon: "restart_alt", label: I18n.tr("Restart"), can: Session.canReboot, run: () => Session.reboot() }
    ].filter(b => b.can)

    // ── parts ───────────────────────────────────────────────────
    // A lock pill: surface-container-lowest, radius-full, shadow-float. It springs to
    // (tx, ty) and fades and pops with `shown`; coming up it grows out of its bar cay
    // (`cay`), and unlocking sends it back there.
    component Pill: Item {
        id: pill

        property string cay: "navigator"
        property real tx: 0
        property real ty: 0
        property bool shown: false
        property color fill: Colors.surfaceContainerLowest
        property bool shadow: true
        property real bodyOpacity: 1
        default property alias contents: body.data

        readonly property var from: root.barFrom?.[cay] ?? null
        readonly property real t: Math.max(0, Math.min(1, dock.value))

        // Straight to its place (the lock coming up), not from wherever it was made.
        function settle() {
            sx.restartFrom(sx.target);
            sy.restartFrom(sy.target);
            fade.restartFrom(fade.target);
            pop.restartFrom(pop.target);
        }

        Spring {
            id: sx
            spec: Motion.spatialDefault
            target: pill.tx
        }
        Spring {
            id: sy
            spec: Motion.spatialDefault
            target: pill.ty
        }
        Spring {
            id: fade
            spec: Motion.effectsDefault
            target: pill.shown ? 1 : 0
        }
        Spring {
            id: pop
            spec: Motion.spatialBouncy
            target: pill.shown ? 1 : 0
        }

        x: sx.value
        y: sy.value + (from ? 0 : (1 - t) * Tokens.space8)
        height: Tokens.lockIslandHeight
        visible: fade.value > 0.01
        opacity: Math.max(0, Math.min(1, fade.value)) * (from ? 1 : t) * bodyOpacity
        scale: 0.8 + 0.2 * pop.value
        enabled: shown

        // The bar cay's shape, flying from the bar into the pill.
        Item {
            id: shell
            readonly property real k: pill.from ? pill.t : 1
            x: pill.from ? (pill.from.x - pill.x) * (1 - k) : 0
            y: pill.from ? (pill.from.y - pill.y) * (1 - k) : 0
            width: Math.max(0, pill.from ? pill.from.w + (pill.width - pill.from.w) * k : pill.width)
            height: Math.max(0, pill.from ? pill.from.h + (pill.height - pill.from.h) * k : pill.height)

            RectangularShadow {
                anchors.fill: parent
                visible: pill.shadow && !Colors.frosted
                radius: Tokens.pill(Math.min(width, height))
                offset.x: Colors.shadowFloat.x
                offset.y: Colors.shadowFloat.y
                blur: Colors.shadowFloat.blur
                color: Colors.shadowFloat.color
            }
            // The bar cay's color darkening into the pill's on the way. Frosted: see-through
            // over the blurred desktop (already blurred, so no compositor blur), with a hairline.
            Rectangle {
                anchors.fill: parent
                radius: Tokens.pill(Math.min(width, height))
                readonly property color a: Colors.surfaceContainer
                readonly property color b: pill.fill
                readonly property real k: shell.k
                color: Qt.rgba(a.r + (b.r - a.r) * k, a.g + (b.g - a.g) * k, a.b + (b.b - a.b) * k, Colors.frost)
                border.width: Colors.frosted ? 1 : 0
                border.color: Colors.frostEdge
            }
        }
        Item {
            id: body
            anchors.fill: parent
            opacity: content.value
        }
    }

    // A glyph and a word in a lock-island-chip pill that shows on hover or focus; with more
    // than one to choose from, a click (or Return / Space) goes on to the next.
    component CycleChip: Item {
        id: chip
        property string icon: ""
        property string text: ""
        property string spoken: ""
        property bool multiple: false
        signal activated

        width: chipRow.implicitWidth + Tokens.space2 * 2
        height: Tokens.lockIslandChip

        activeFocusOnTab: multiple
        Accessible.role: Accessible.Button
        Accessible.name: spoken
        Keys.onReturnPressed: if (multiple) activated()
        Keys.onSpacePressed: if (multiple) activated()

        Rectangle {
            anchors.fill: parent
            radius: Tokens.pill(height)
            color: Colors.surfaceContainerHigh
            opacity: chip.multiple && (chipMouse.containsMouse || chip.activeFocus) ? 1 : 0
            border.width: chip.activeFocus ? 2 : 0
            border.color: Colors.primary
            Behavior on opacity {
                MotionAnimation {
                    spec: Motion.effectsFast
                }
            }
        }
        Row {
            id: chipRow
            anchors.centerIn: parent
            spacing: Tokens.space2
            Icon {
                anchors.verticalCenter: parent.verticalCenter
                name: chip.icon
                size: Tokens.iconMd
                color: Colors.on.surface
            }
            StyledText {
                anchors.verticalCenter: parent.verticalCenter
                visible: text !== ""
                style: "bodyLg"
                text: chip.text
            }
        }
        MouseArea {
            id: chipMouse
            anchors.fill: parent
            enabled: chip.multiple
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: chip.activated()
        }
    }

    // The keyboard layout: a keyboard glyph and its code, lowercase.
    component LayoutChip: CycleChip {
        visible: Keyboard.short !== ""
        icon: "keyboard"
        text: Keyboard.short.toLowerCase()
        spoken: I18n.tr("Keyboard layout %1", Keyboard.layout)
        multiple: Keyboard.multiple
        onActivated: Keyboard.next()
    }
    // Logging in with more than one person: the next one.
    component UserChip: CycleChip {
        visible: Lock.greeter && Lock.userCount > 1
        icon: "switch_account"
        spoken: I18n.tr("Switch user, now %1", Lock.displayName)
        multiple: true
        onActivated: Lock.nextUser()
    }
    // Logging in: the session it starts (Reef first).
    component SessionChip: CycleChip {
        visible: Lock.greeter && Lock.session !== ""
        icon: "desktop_windows"
        text: Lock.session
        spoken: I18n.tr("Session %1", Lock.session)
        multiple: Lock.sessionCount > 1
        onActivated: Lock.nextSession()
    }
}
