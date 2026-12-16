import QtQuick
import qs.theme
import qs.services
import qs.components
import qs.modules
import qs.modules.menus

// Status cay (SURFACES.md → Bar, Quick menus): the clock on the left, then a gap, then
// the controls (keyboard layout, notifications bell, network, Bluetooth, volume, battery)
// on the right. The keyboard layout shows with more than one layout (Settings → Bar &
// Island turns it off); clicking it switches to the next one.
//
// Clicking anywhere on the row opens the control center. Resting the pointer on the
// clock, network or volume opens its quick menu *in the cay*: the cay grows up and out
// (spatial-default) into a card that holds the menu above the row, and the chosen
// control slides to the right end on its own while the others close up on the left
// (the clock never moves). Leaving the cay closes it after menu-close-delay.
// Scrolling over the row changes the volume. The bell fills when there are
// notifications and shows Do not disturb.
// With the bar on the left (`vertical`, screens/BarLeft) the row is a column: the clock
// stacked as 09 over 41 in narrowed numerals, then network, volume, bell and battery.
// A menu grows the cay out to the right, beside the column: the menu sits to the column's
// right, at the top of the cay. Column and menu stretch to the taller of the two (a menu's
// button goes to its bottom); the column re-forms like the row (the clock at the top, the
// chosen control alone at the bottom), and the unified bar bulges around the cay and moves
// the cays in its group out of the way (Bar.qml).
// On the top edge everything mirrors downward (the menu grows under the row), and on the
// right edge leftward (the menu sits left of the column). Without the clock (`showClock`
// off: the Clock cay isn't docked here) the row starts with the controls, and the
// calendar menu belongs to the Clock cay instead. A control that has its own cay on the bar
// (Wi-Fi, Bluetooth, Sound, Battery, Notifications, Keyboard: BarCays.singles) is left out
// here, so it never shows twice.
Cay {
    id: root

    required property string screenName
    // The bar is in keyboard mode (Super+B): menus then stay until Escape.
    property bool keyboardActive: false
    // The clock is docked here (BarCays.dockedIn).
    property bool showClock: true
    // The other cays on its component: a control with its own cay there is left out here.
    property var siblings: []
    // Its menus' owner (PanelState.menuOwner): this Status, on this bar.
    property string owner: "status"
    readonly property bool fromTop: edge === "top"
    readonly property bool fromRight: edge === "right"

    leftPadding: vertical ? Tokens.space2_5 : Tokens.cayPadding
    rightPadding: vertical ? Tokens.space2_5 : Tokens.cayPadding
    // A cay of several items (as Apps and Toggles): the item pointed at lights its own circle,
    // every item alike; the cay itself doesn't (no layer turning on and off between items).
    color: panelOpen ? Colors.surfaceContainerHighest : Colors.surfaceContainer
    // The row's hover circles reach into the paddings; only the menu area clips.
    clipContent: false

    readonly property bool panelOpen: PanelState.screenName === screenName && PanelState.panel === "controlCenter"
    readonly property string menu: {
        const m = PanelState.barMenu(screenName, owner);
        return m === "calendar" && !showClock ? "" : m;
    }
    readonly property bool menuOpen: menu !== ""
    readonly property bool hoverMenus: Config.options.bar.statusMenusOnHover
    // A busy menu (typing a Wi-Fi password) holds the cay open.
    readonly property bool holdOpen: menuOpen && content.holdOpen

    // ── the menu ────────────────────────────────────────────────
    // The menu being shown; kept while the cay shrinks back so it can fade out.
    property string shown: ""
    onMenuChanged: {
        if (menu === "")
            return;
        if (shown === "" || Motion.reduceMotion)
            shown = menu;
        else
            swap.restart();
    }
    onGrownChanged: if (!grown && !menuOpen) shown = ""
    Timer {
        id: swap
        interval: Motion.contentFadeDelay
        onTriggered: root.shown = root.menu
    }

    // Along the bottom the menu sits above the row (space-4 around it, space-2 to the row);
    // on the left it sits beside the column (space-2 to the column, space-4 elsewhere).
    readonly property real menuWidth: !content.item ? 0
        : vertical ? content.item.width + Tokens.space2 + Tokens.space4 : content.item.width + Tokens.space4 * 2
    readonly property real menuHeight: !content.item ? 0
        : vertical ? content.item.height + Tokens.space4 * 2 : content.item.height + Tokens.space4 + Tokens.space2

    // On the left the column already stretches to the menu's height.
    readonly property real rowHeight: vertical ? layout.height + leftPadding + rightPadding : Tokens.cayHeight
    targetHeight: !(menuOpen && content.item) || vertical ? rowHeight : rowHeight + menuHeight
    targetWidth: !vertical ? contentWidth + leftPadding + rightPadding
        : menuOpen && content.item ? Tokens.cayHeight + menuWidth : Tokens.cayHeight
    targetRadius: menuOpen ? Tokens.radiusXl : Tokens.pill(Tokens.cayHeight)
    contentWidth: layout.width
    // Everything it shows has its own cay, and the clock isn't docked: nothing left to show.
    empty: !showClock && [kb, bell, net, bt, vol, battery].every(i => !i.visible)


    Spring {
        id: contentFade
        spec: Motion.effectsDefault
        target: root.menuOpen && root.shown === root.menu ? 1 : 0
    }

    // The menu area above the row (under it on top, beside the column on a side edge),
    // clipped so the menu is uncovered as the cay grows.
    Item {
        id: menuArea
        x: root.vertical ? (root.fromRight ? 0 : Tokens.cayHeight) : -root.leftPadding
        y: root.vertical ? -root.leftPadding : root.fromTop ? row.height : 0
        width: root.vertical ? Math.max(0, root.width - Tokens.cayHeight) : root.width
        height: root.vertical ? root.height : root.fromTop ? Math.max(0, parent.height - row.height) : row.y - y
        clip: true

        MenuContent {
            id: content
            menu: root.shown
            live: root.menuOpen
            x: root.vertical ? (root.fromRight ? Tokens.space4 : Tokens.space2) : Tokens.space4
            // Sits on the row (hangs from it on top); beside the column, at the top of the cay
            // (the column may be taller than the menu, and the menu starts right under the
            // cay's top edge).
            y: root.vertical ? Tokens.space4 : root.fromTop ? Tokens.space2 : menuArea.height - Tokens.space2 - height
            // On the left a menu is at least as tall as the column beside it, so its button
            // sits at the bottom, level with the chosen control.
            minHeight: root.vertical ? root.columnNatural + root.leftPadding + root.rightPadding - Tokens.space4 * 2 : 0
            opacity: contentFade.value
            visible: opacity > 0.01
            enabled: root.menuOpen
            Accessible.role: Accessible.Dialog
            Accessible.name: title
        }
    }

    // ── the row ─────────────────────────────────────────────────
    // x of every item (holder coordinates) and the row's width.
    readonly property var layout: vertical ? columnLayout : rowLayout
    // On the left: one column that re-forms around a menu like the row does along the
    // bottom. The column stretches to the menu's height; the clock stays at its top, the
    // chosen control goes to the bottom alone (level with the menu's bottom) and the others
    // close up under the clock. With the calendar (or no control chosen) the controls pack
    // at the bottom, away from the clock.
    readonly property var columnControls: [kb, net, bt, vol, bell, battery].filter(i => i.visible)
    // The column's own height, before stretching to a menu.
    readonly property real clockLength: showClock ? (vertical ? clock.implicitHeight : clock.implicitWidth) : 0
    readonly property real columnNatural: {
        const gap = Tokens.space2;
        const controls = columnControls;
        const sum = controls.reduce((s, i) => s + i.implicitHeight, 0);
        const lead = clockLength > 0 ? 1 : 0;
        if (controls.some(i => i.menu !== "" && i.menu === root.menu)) {
            // The clock and the others (a gap between each), the split, the chosen one.
            const others = controls.length - 1;
            return clockLength + sum + Math.max(0, others + lead - 1) * gap + (others + lead > 0 ? Tokens.cayStatusSplit : 0);
        }
        return clockLength + sum + Math.max(0, controls.length + lead - 1) * gap;
    }
    readonly property var columnLayout: {
        const gap = Tokens.space2;
        const controls = columnControls;
        const selected = controls.find(i => i.menu !== "" && i.menu === root.menu) ?? null;
        const inner = root.menuOpen && content.item ? root.menuHeight - root.leftPadding - root.rightPadding : 0;
        const ys = { clock: 0 };
        if (selected) {
            let y = root.clockLength;
            for (const i of controls) {
                if (i === selected)
                    continue;
                if (y > 0)
                    y += gap;
                ys[i.key] = y;
                y += i.implicitHeight;
            }
            const h = Math.max(root.columnNatural, inner);
            ys[selected.key] = h - selected.implicitHeight;
            return { xs: {}, ys: ys, width: Tokens.cayHeight, height: h };
        }
        const controlsHeight = controls.reduce((s, i, n) => s + i.implicitHeight + (n > 0 ? gap : 0), 0);
        const h = Math.max(root.columnNatural, inner);
        let y = h - controlsHeight;
        for (const i of controls) {
            ys[i.key] = y;
            y += i.implicitHeight + gap;
        }
        return { xs: {}, ys: ys, width: Tokens.cayHeight, height: h };
    }
    readonly property var rowLayout: {
        const gap = Tokens.cayGapStatus;
        const controls = [kb, bell, net, bt, vol, battery].filter(i => i.visible);
        const selected = controls.find(i => i.menu !== "" && i.menu === root.menu) ?? null;
        const inner = root.menuOpen ? root.menuWidth - root.leftPadding - root.rightPadding : 0;
        const xs = { clock: 0 };
        if (selected) {
            // The others close up after the clock; the chosen one goes to the end alone.
            let x = root.clockLength;
            for (const i of controls) {
                if (i === selected)
                    continue;
                if (x > 0)
                    x += gap;
                xs[i.key] = x;
                x += i.implicitWidth;
            }
            const w = Math.max(x + (x > 0 ? Tokens.cayStatusSplit : 0) + selected.implicitWidth, inner);
            xs[selected.key] = w - selected.implicitWidth;
            return { xs: xs, width: w };
        }
        const controlsWidth = controls.reduce((s, i, n) => s + i.implicitWidth + (n > 0 ? gap : 0), 0);
        const w = Math.max(root.clockLength + (root.clockLength > 0 ? Tokens.cayStatusSplit : 0) + controlsWidth, inner);
        let x = w - controlsWidth;
        for (const i of controls) {
            xs[i.key] = x;
            x += i.implicitWidth + gap;
        }
        return { xs: xs, width: w };
    }

    Item {
        id: row
        width: root.vertical ? Tokens.cayHeight : parent.width
        height: root.vertical ? root.layout.height : Tokens.cayHeight
        x: root.fromRight ? parent.width - width : 0
        y: root.fromTop && !root.vertical ? 0 : parent.height - height

        StatusItem {
            id: clock
            screenName: root.screenName
            owner: root.owner
            menu: "calendar"
            key: "clock"
            visible: root.showClock
            label: I18n.tr("%1. Calendar", Time.time)
            targetX: root.layout.xs[key] ?? 0
            targetY: root.layout.ys?.[key] ?? 0
            vertical: root.vertical
            hovered: rowMouse.under === clock
            StyledText {
                visible: !root.vertical
                width: visible ? implicitWidth : 0
                height: visible ? implicitHeight : 0
                style: "barTitle"
                text: Time.time
            }
            // 09 over 41
            Column {
                visible: root.vertical
                width: visible ? implicitWidth : 0
                height: visible ? implicitHeight : 0
                Repeater {
                    model: root.vertical ? Time.time.split(/[:.\s]/).slice(0, 2) : []
                    StyledText {
                        required property string modelData
                        anchors.horizontalCenter: parent.horizontalCenter
                        style: "barClockVertical"
                        wdth: 75
                        text: modelData
                    }
                }
            }
        }

        StatusItem {
            id: kb
            screenName: root.screenName
            owner: root.owner
            key: "keyboard"
            label: I18n.tr("Keyboard layout %1", Keyboard.layout)
            visible: Config.options.bar.statusKeyboard && Keyboard.multiple && Keyboard.short !== "" && !root.siblings.includes("keyboard")
            hovered: rowMouse.under === kb
            targetX: root.layout.xs[key] ?? 0
            targetY: root.layout.ys?.[key] ?? 0
            vertical: root.vertical
            StyledText {
                style: "keyboardLayout"
                color: rowMouse.under === kb ? Colors.on.surface : Colors.on.surfaceVariant
                text: Keyboard.short
            }
        }

        StatusItem {
            id: bell
            screenName: root.screenName
            owner: root.owner
            key: "bell"
            hovered: rowMouse.under === bell
            visible: !root.siblings.includes("notifications")
            targetX: root.layout.xs[key] ?? 0
            targetY: root.layout.ys?.[key] ?? 0
            vertical: root.vertical
            Icon {
                name: Notifications.dnd ? "notifications_off" : Notifications.count > 0 ? "notifications_unread" : "notifications"
                filled: Notifications.count > 0
                size: Tokens.iconSm
                color: bell.hovered || (Notifications.count > 0 && !Notifications.dnd) ? Colors.on.surface : Colors.on.surfaceVariant
            }
        }

        StatusItem {
            id: net
            screenName: root.screenName
            owner: root.owner
            menu: "wifi"
            visible: !root.siblings.includes("wifi")
            label: Network.label
            targetX: root.layout.xs[key] ?? 0
            targetY: root.layout.ys?.[key] ?? 0
            vertical: root.vertical
            hovered: rowMouse.under === net
            Icon {
                name: Network.icon
                size: Tokens.iconSm
                color: net.hovered || net.active ? Colors.on.surface : Colors.on.surfaceVariant
            }
        }

        StatusItem {
            id: bt
            screenName: root.screenName
            owner: root.owner
            menu: "bluetooth"
            label: I18n.tr("Bluetooth, %1", BluetoothState.label)
            visible: BluetoothState.available && Config.options.bar.statusBluetooth && !root.siblings.includes("bluetooth")
            targetX: root.layout.xs[key] ?? 0
            targetY: root.layout.ys?.[key] ?? 0
            vertical: root.vertical
            hovered: rowMouse.under === bt
            Icon {
                name: !BluetoothState.enabled ? "bluetooth_disabled" : BluetoothState.connected.length > 0 ? "bluetooth_connected" : "bluetooth"
                size: Tokens.iconSm
                color: bt.hovered || bt.active ? Colors.on.surface : Colors.on.surfaceVariant
            }
        }

        StatusItem {
            id: vol
            screenName: root.screenName
            owner: root.owner
            menu: "audio"
            visible: !root.siblings.includes("sound")
            label: Audio.label
            targetX: root.layout.xs[key] ?? 0
            targetY: root.layout.ys?.[key] ?? 0
            vertical: root.vertical
            hovered: rowMouse.under === vol
            Icon {
                name: Audio.icon
                size: Tokens.iconSm
                color: vol.hovered || vol.active ? Colors.on.surface : Colors.on.surfaceVariant
            }
        }

        StatusItem {
            id: battery
            screenName: root.screenName
            owner: root.owner
            key: "battery"
            hovered: rowMouse.under === battery
            visible: Battery.present && !root.siblings.includes("battery")
            targetX: root.layout.xs[key] ?? 0
            targetY: root.layout.ys?.[key] ?? 0
            vertical: root.vertical
            Icon {
                name: Battery.icon
                size: Tokens.iconSm
                color: Battery.low ? Colors.error : battery.hovered ? Colors.on.surface : Colors.on.surfaceVariant
            }
        }
    }

    // ── pointer ─────────────────────────────────────────────────
    activeFocusOnTab: true
    Accessible.role: Accessible.Button
    Accessible.name: I18n.tr("Control center") + ". " + I18n.trn("%1 notification", "%1 notifications", Notifications.count) + (Notifications.dnd ? I18n.tr(", do not disturb") : "") + ". " + (Battery.present ? Battery.label : "")
    Keys.onReturnPressed: PanelState.toggle("controlCenter", screenName)
    Keys.onSpacePressed: PanelState.toggle("controlCenter", screenName)

    // The row: click → control center, rest on an item → its menu, scroll → volume.
    MouseArea {
        id: rowMouse
        parent: root
        z: 1
        x: root.fromRight ? parent.width - width : 0
        y: root.fromTop && !root.vertical ? 0 : parent.height - height
        width: root.vertical ? Tokens.cayHeight : parent.width
        height: root.rowHeight
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor

        // The item under the pointer. Only real pointer movement updates it, so items
        // sliding under a resting pointer (the row re-forming) don't switch menus.
        property Item under: null
        property point last: Qt.point(-1, -1)

        function itemAt(px, py) {
            const half = (root.vertical ? Tokens.space2 : Tokens.cayGapStatus) / 2;
            for (const i of [clock, kb, bell, net, bt, vol, battery]) {
                if (!i.visible)
                    continue;
                if (root.vertical) {
                    const top = height - root.rightPadding - row.height + i.y;
                    if (py >= top - half && py <= top + i.height + half)
                        return i;
                } else {
                    const left = root.leftPadding + i.x;
                    if (px >= left - half && px <= left + i.width + half)
                        return i;
                }
            }
            return null;
        }

        // Compared in window coordinates: the cay itself moves as it re-forms.
        function track(x, y) {
            const p = mapToItem(null, x, y);
            if (Math.abs(p.x - last.x) < 1 && Math.abs(p.y - last.y) < 1)
                return;
            last = p;
            under = itemAt(x, y);
        }
        onEntered: track(mouseX, mouseY)
        onPositionChanged: mouse => track(mouse.x, mouse.y)
        onExited: {
            under = null;
            last = Qt.point(-1, -1);
        }
        onClicked: {
            if (under === kb)
                Keyboard.next();
            else if (!root.hoverMenus && under && under.menu !== "")
                PanelState.toggleBarMenu(under.menu, root.screenName, root.owner);
            else
                PanelState.toggle("controlCenter", root.screenName);
        }
        onWheel: event => {
            const d = event.angleDelta.y || -event.angleDelta.x;
            if (Math.abs(d) >= 1)
                Audio.setVolume(Audio.volume + (d > 0 ? 0.05 : -0.05));
        }
    }

    readonly property Item pointed: rowMouse.under
    onPointedChanged: {
        if (pointed && pointed.menu !== "" && pointed.menu !== menu && hoverMenus && PanelState.panel === "")
            hoverOpen.restart();
        else
            hoverOpen.stop();
    }
    Timer {
        id: hoverOpen
        interval: Tokens.menuHoverDelay
        onTriggered: {
            const i = root.pointed;
            if (i && i.menu !== "" && PanelState.panel === "")
                PanelState.openBarMenu(i.menu, root.screenName, root.owner);
        }
    }

    // Leaving the grown cay closes its menu, unless it's busy or the keyboard drives it.
    // (The row's MouseArea takes hover from the handler beneath it, so count both.)
    // On the cay itself (Cay.hovered): an ancestor of the menu, so the menu's own rows
    // (hover-enabled MouseAreas) don't hide the pointer from it.
    readonly property bool pointerInside: hovered || rowMouse.containsMouse
    onPointerInsideChanged: updateClose()
    onMenuOpenChanged: updateClose()
    onHoldOpenChanged: updateClose()
    onKeyboardActiveChanged: updateClose()
    function updateClose() {
        if (menuOpen && !pointerInside && !holdOpen && !keyboardActive)
            hoverClose.restart();
        else
            hoverClose.stop();
    }
    Timer {
        id: hoverClose
        interval: Tokens.menuCloseDelay
        onTriggered: {
            if (root.menuOpen && !root.pointerInside && !root.holdOpen && !root.keyboardActive)
                PanelState.closeAll();
        }
    }
}
