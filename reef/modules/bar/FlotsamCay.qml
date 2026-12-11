import QtQuick
import QtQuick.Effects
import Quickshell
import Quickshell.Widgets
import qs.theme
import qs.services
import qs.components

// Flotsam cay (parts/Cays-New → Flotsam): background apps (the system tray). The first
// bar.flotsamVisible show as icons, the rest fold into a +N chip. Click an icon to activate
// the app, right-click (or the Menu key) for its own menu, drawn as a Reef menu
// (surface-container-high, radius-xl, shadow-menu) on the bar's inner side of the icon; a
// submenu replaces it with a Back row. The +N chip grows into the same menu listing the
// rest. On a side edge the icons stack, +N last. It folds away with no background apps.
// Up/Down move through a menu, Enter picks, Escape or a click elsewhere closes it.
Cay {
    id: root

    readonly property var items: Tray.items
    readonly property int visibleCount: Math.max(1, Config.options.bar.flotsamVisible)
    readonly property var shown: items.length > visibleCount + 1 ? items.slice(0, visibleCount) : items
    readonly property var rest: items.length > visibleCount + 1 ? items.slice(visibleCount) : []

    empty: items.length === 0
    leftPadding: vertical ? Tokens.cayPaddingTight : Tokens.space1
    rightPadding: vertical ? Tokens.cayPaddingTight : Tokens.space1

    Accessible.role: Accessible.ToolBar
    Accessible.name: "Background apps"

    Grid {
        id: icons
        x: root.vertical ? (parent.width - width) / 2 : 0
        y: root.vertical ? 0 : (parent.height - height) / 2
        columns: root.vertical ? 1 : 99
        spacing: Tokens.spaceHalf

        Repeater {
            model: ScriptModel {
                values: root.shown
            }
            delegate: TrayButton {
                required property var modelData
                item: modelData
            }
        }
        // +N
        Item {
            id: more
            visible: root.rest.length > 0
            width: Tokens.cayButton
            height: Tokens.cayButton
            activeFocusOnTab: visible
            Accessible.role: Accessible.Button
            Accessible.name: `${root.rest.length} more background apps`
            Keys.onReturnPressed: root.openList(more)
            Keys.onSpacePressed: root.openList(more)
            Rectangle {
                anchors.centerIn: parent
                width: Tokens.cayItemSm
                height: Tokens.cayItemSm
                radius: height / 2
                color: moreMouse.containsMouse || root.menuFor === more ? Colors.surfaceContainerHighest : Colors.surfaceContainerHigh
                border.width: more.activeFocus ? 2 : 0
                border.color: Colors.primary
                StyledText {
                    anchors.centerIn: parent
                    style: "chipLabel"
                    text: "+" + root.rest.length
                }
            }
            MouseArea {
                id: moreMouse
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: root.menuFor === more ? root.closeMenu() : root.openList(more)
            }
        }
    }

    component TrayButton: Item {
        id: button
        property var item
        width: Tokens.cayButton
        height: Tokens.cayButton
        activeFocusOnTab: true
        Accessible.role: Accessible.Button
        Accessible.name: Tray.label(item)
        Keys.onReturnPressed: Tray.activate(item, () => root.openApp(item, button))
        Keys.onSpacePressed: Tray.activate(item, () => root.openApp(item, button))
        Keys.onMenuPressed: root.openApp(item, button)
        Rectangle {
            anchors.fill: parent
            radius: height / 2
            color: Qt.alpha(Colors.surfaceContainerHighest, mouse.containsMouse || root.menuFor === button ? 1 : 0)
            border.width: button.activeFocus ? 2 : 0
            border.color: Colors.primary
            Behavior on color { ColorAnimation { duration: Motion.duration(Motion.effectsFast) } }
        }
        IconImage {
            anchors.centerIn: parent
            width: Tokens.iconMd
            height: Tokens.iconMd
            implicitSize: Tokens.iconMd * (QsWindow.window?.contentScale ?? 1)
            source: button.item?.icon ?? ""
            asynchronous: true
        }
        MouseArea {
            id: mouse
            anchors.fill: parent
            hoverEnabled: true
            acceptedButtons: Qt.LeftButton | Qt.RightButton | Qt.MiddleButton
            cursorShape: Qt.PointingHandCursor
            onClicked: event => {
                if (event.button === Qt.RightButton)
                    root.openApp(button.item, button);
                else if (event.button === Qt.MiddleButton)
                    button.item.secondaryActivate();
                else
                    Tray.activate(button.item, () => root.openApp(button.item, button));
            }
            onWheel: event => button.item.scroll(event.angleDelta.y || -event.angleDelta.x, event.angleDelta.y === 0)
        }
    }

    // ── the menu ────────────────────────────────────────────────
    // What it shows: the list of the rest ("list"), or an app's menu (a stack of handles).
    property Item menuFor: null
    property string menuKind: ""
    property var menuStack: []
    readonly property bool menuOpen: menuFor !== null
    readonly property bool menuShown: menu.visible
    function openList(anchor) {
        menuKind = "list";
        menuStack = [];
        menuFor = anchor;
        menuPop.restartFrom(Motion.reduceMotion ? 1 : 0.9);
        focusMenu.restart();
    }
    function openApp(item, anchor) {
        if (!item?.hasMenu)
            return;
        menuKind = "app";
        menuStack = [item.menu];
        menuFor = anchor;
        menuPop.restartFrom(Motion.reduceMotion ? 1 : 0.9);
        focusMenu.restart();
    }
    function closeMenu() {
        menuFor = null;
    }
    function push(handle) {
        menuStack = menuStack.concat([handle]);
        focusMenu.restart();
    }
    function back() {
        menuStack = menuStack.slice(0, -1);
        if (menuStack.length === 0 && menuKind === "app")
            closeMenu();
        focusMenu.restart();
    }
    onItemsChanged: if (menuFor && !root.empty && menuKind === "list" && rest.length === 0) closeMenu()
    // The menu's rect in another item's coordinates (the bar: its mask and blur).
    // Both corners mapped: on a Compact or Large bar the menu is drawn scaled.
    function menuRect(target) {
        const p = menu.mapToItem(target, 0, 0), q = menu.mapToItem(target, menu.width, menu.height);
        return Qt.rect(p.x, p.y, q.x - p.x, q.y - p.y);
    }
    Timer {
        id: focusMenu
        interval: 1
        onTriggered: rowsColumn.children[0]?.forceActiveFocus()
    }

    QsMenuOpener {
        id: opener
        menu: root.menuStack.length > 0 ? root.menuStack[root.menuStack.length - 1] : null
    }
    // The rows: the rest's apps, or the current menu's entries.
    readonly property var entries: menuKind === "list" && menuStack.length === 0 ? rest.map(i => ({ kind: "app", item: i }))
        : (opener.children?.values ?? []).map(e => ({ kind: "entry", entry: e }))

    Spring {
        id: menuFade
        spec: Motion.effectsFast
        target: root.menuOpen ? 1 : 0
    }
    Spring {
        id: menuPop
        spec: Motion.spatialFast
        target: root.menuOpen ? 1 : 0.92
    }

    // On the bar's inner side of its anchor, centered on it along the bar, kept on screen.
    readonly property point anchorAt: {
        if (!menuFor)
            return Qt.point(0, 0);
        const p = menuFor.mapToItem(root, menuFor.width / 2, menuFor.height / 2);
        return Qt.point(p.x, p.y);
    }
    Item {
        id: menu
        parent: root
        z: 10
        width: Tokens.appMenuWidth
        height: rowsColumn.implicitHeight + Tokens.space2 * 2
        readonly property point screenPos: root.mapToItem(null, 0, 0)
        // The window in this cay's own units (it's drawn scaled on a Compact or Large bar).
        readonly property real k: QsWindow.window?.contentScale ?? 1
        readonly property real windowW: (root.Window.window?.width ?? 0) / k
        readonly property real windowH: (root.Window.window?.height ?? 0) / k
        function clampX(v) { return Math.max(Tokens.space2 - screenPos.x / k, Math.min(windowW - Tokens.space2 - width - screenPos.x / k, v)); }
        function clampY(v) { return Math.max(Tokens.space2 - screenPos.y / k, Math.min(windowH - Tokens.space2 - height - screenPos.y / k, v)); }
        x: root.edge === "left" ? root.width + Tokens.space2 : root.edge === "right" ? -width - Tokens.space2 : clampX(root.anchorAt.x - width / 2)
        y: root.edge === "top" ? root.height + Tokens.space2 : root.edge === "bottom" ? -height - Tokens.space2 : clampY(root.anchorAt.y - height / 2)
        transformOrigin: root.edge === "left" ? Item.Left : root.edge === "right" ? Item.Right : root.edge === "top" ? Item.Top : Item.Bottom
        opacity: menuFade.value
        scale: menuPop.value
        visible: opacity > 0.01
        enabled: root.menuOpen

        Accessible.role: Accessible.PopupMenu
        Accessible.name: root.menuKind === "list" ? "More background apps" : "App menu"

        RectangularShadow {
            anchors.fill: card
            radius: card.radius
            offset.x: Colors.shadowMenu.x
            offset.y: Colors.shadowMenu.y
            blur: Colors.shadowMenu.blur
            color: Colors.shadowMenu.color
            cached: true
            visible: !Colors.frosted
        }
        Rectangle {
            id: card
            anchors.fill: parent
            radius: Tokens.radiusXl
            color: Colors.chrome(Colors.surfaceContainerHigh)
            border.width: Colors.frosted ? 1 : 0
            border.color: Colors.frostEdge
        }

        Column {
            id: rowsColumn
            x: Tokens.space2
            y: Tokens.space2
            width: parent.width - Tokens.space2 * 2
            spacing: Tokens.spaceHalf

            // Back, inside a submenu (or from an app's menu to the list).
            MenuRow {
                visible: root.menuStack.length > 1 || (root.menuKind === "list" && root.menuStack.length > 0)
                icon: "arrow_back"
                text: "Back"
                onPicked: root.back()
            }
            Repeater {
                model: root.entries
                Item {
                    id: holder
                    required property var modelData
                    width: rowsColumn.width
                    height: modelData.kind === "entry" && modelData.entry.isSeparator ? Tokens.space2 : Tokens.appMenuRow
                    Rectangle {
                        visible: holder.modelData.kind === "entry" && holder.modelData.entry.isSeparator
                        anchors.centerIn: parent
                        width: parent.width - Tokens.space4
                        height: 1
                        color: Colors.outlineVariant
                    }
                    MenuRow {
                        visible: !(holder.modelData.kind === "entry" && holder.modelData.entry.isSeparator)
                        anchors.fill: parent
                        readonly property var entry: holder.modelData.entry ?? null
                        readonly property var app: holder.modelData.item ?? null
                        image: app ? (app.icon ?? "") : (entry?.icon ?? "")
                        text: app ? Tray.label(app) : (entry?.text ?? "").replace(/_(?=\S)/, "")
                        checked: entry ? entry.checkState === Qt.Checked : false
                        checkable: entry ? entry.buttonType !== 0 : false
                        submenu: entry?.hasChildren ?? false
                        enabled: entry ? entry.enabled : true
                        onPicked: {
                            if (app) {
                                if (app.onlyMenu && app.hasMenu)
                                    root.push(app.menu);
                                else {
                                    app.activate();
                                    root.closeMenu();
                                }
                            } else if (entry.hasChildren) {
                                root.push(entry);
                            } else {
                                entry.triggered();
                                root.closeMenu();
                            }
                        }
                        onSecondary: if (app && app.hasMenu) root.push(app.menu)
                    }
                }
            }
        }
    }

    component MenuRow: Item {
        id: row
        property string icon: ""
        property string image: ""
        property string text: ""
        property bool checkable: false
        property bool checked: false
        property bool submenu: false
        signal picked
        signal secondary
        width: rowsColumn.width
        height: Tokens.appMenuRow
        opacity: enabled ? 1 : 0.38

        activeFocusOnTab: root.menuOpen && enabled
        Accessible.role: Accessible.MenuItem
        Accessible.name: text
        Accessible.checkable: checkable
        Accessible.checked: checked
        Keys.onReturnPressed: picked()
        Keys.onEnterPressed: picked()
        Keys.onSpacePressed: picked()
        Keys.onRightPressed: if (submenu) picked()
        Keys.onLeftPressed: root.back()
        Keys.onUpPressed: nextItemInFocusChain(false)?.forceActiveFocus()
        Keys.onDownPressed: nextItemInFocusChain(true)?.forceActiveFocus()
        Keys.onEscapePressed: root.closeMenu()

        Rectangle {
            anchors.fill: parent
            radius: Tokens.radiusLg
            color: Qt.alpha(Colors.on.surface, rowMouse.pressed ? Tokens.statePressedOpacity : rowMouse.containsMouse ? Tokens.stateHoverOpacity : 0)
            border.width: row.activeFocus ? 2 : 0
            border.color: Colors.primary
        }
        Row {
            x: Tokens.space3
            anchors.verticalCenter: parent.verticalCenter
            spacing: Tokens.space3
            Item {
                anchors.verticalCenter: parent.verticalCenter
                width: Tokens.iconSm
                height: Tokens.iconSm
                Icon {
                    anchors.centerIn: parent
                    visible: row.checkable ? true : row.icon !== ""
                    name: row.checkable ? (row.checked ? "check" : "") : row.icon
                    size: Tokens.iconSm
                    color: Colors.on.surfaceVariant
                }
                IconImage {
                    anchors.fill: parent
                    visible: !row.checkable && row.icon === "" && row.image !== ""
                    source: row.image
                    asynchronous: true
                }
            }
            StyledText {
                anchors.verticalCenter: parent.verticalCenter
                width: row.width - Tokens.iconSm * 2 - Tokens.space3 * 4
                style: "segmentLabel"
                elide: Text.ElideRight
                text: row.text
            }
        }
        Icon {
            visible: row.submenu
            anchors.right: parent.right
            anchors.rightMargin: Tokens.space3
            anchors.verticalCenter: parent.verticalCenter
            name: "chevron_right"
            size: Tokens.iconSm
            color: Colors.on.surfaceVariant
        }
        MouseArea {
            id: rowMouse
            anchors.fill: parent
            hoverEnabled: true
            acceptedButtons: Qt.LeftButton | Qt.RightButton
            cursorShape: Qt.PointingHandCursor
            onClicked: event => event.button === Qt.RightButton ? row.secondary() : row.picked()
        }
    }
}
