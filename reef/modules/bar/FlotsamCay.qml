import QtQuick
import QtQuick.Effects
import Quickshell
import Quickshell.Widgets
import qs.theme
import qs.services
import qs.components

// Flotsam cay (parts/Cays-New → Flotsam): background apps (the system tray). The first
// bar.flotsamVisible show as icons, the rest fold into a +N chip. Click an icon to activate
// the app, right-click (or the Menu key) for its own menu, a context menu (ContextMenus) on
// the bar's inner side of the icon; a submenu replaces it with a Back row. The +N chip opens
// the same menu listing the rest. On a side edge the icons stack, +N last. It folds away with
// no background apps.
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
    Accessible.name: I18n.tr("Background apps")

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
            Accessible.name: I18n.trn("%1 more background app", "%1 more background apps", root.rest.length)
            Keys.onReturnPressed: root.openList(more)
            Keys.onSpacePressed: root.openList(more)
            Rectangle {
                anchors.centerIn: parent
                width: Tokens.cayItemSm
                height: Tokens.cayItemSm
                radius: Tokens.pill(height)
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
            radius: Tokens.pill(height)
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
    // What it shows: the list of the rest ("list"), or an app's menu (a stack of handles). It's
    // a context menu (ContextMenus) on the bar's inner side of its anchor, kept live as the
    // app's menu loads; going into a submenu (or an app from the list) replaces it, with Back.
    property Item menuFor: null
    property string menuKind: ""
    property var menuStack: []
    readonly property bool menuOpen: menuFor !== null
    function openList(anchor) {
        menuKind = "list";
        menuStack = [];
        menuFor = anchor;
        showMenu();
    }
    function openApp(item, anchor) {
        if (!item?.hasMenu)
            return;
        menuKind = "app";
        menuStack = [item.menu];
        menuFor = anchor;
        showMenu();
    }
    function showMenu() {
        ContextMenus.showBeside(menuFor, trayModel, {
            side: ({ bottom: "above", top: "below", left: "right", right: "left" })[root.edge] ?? "above",
            owner: root,
            name: menuKind === "list" ? "More background apps" : "App menu",
            onClosed: () => root.menuFor = null
        });
    }
    function closeMenu() {
        if (!menuFor)
            return;
        menuFor = null;
        if (ContextMenus.owner === root)
            ContextMenus.hide();
    }
    function push(handle) {
        menuStack = menuStack.concat([handle]);
    }
    function back() {
        menuStack = menuStack.slice(0, -1);
        if (menuStack.length === 0 && menuKind === "app")
            closeMenu();
    }
    onItemsChanged: if (menuFor && !root.empty && menuKind === "list" && rest.length === 0) closeMenu()
    onTrayModelChanged: if (menuOpen) ContextMenus.update(root, trayModel)

    QsMenuOpener {
        id: opener
        menu: root.menuStack.length > 0 ? root.menuStack[root.menuStack.length - 1] : null
    }
    // The rows: the rest's apps, or the current menu's entries.
    readonly property var entries: menuKind === "list" && menuStack.length === 0 ? rest.map(i => ({ kind: "app", item: i }))
        : (opener.children?.values ?? []).map(e => ({ kind: "entry", entry: e }))
    // As a ContextMenu model: Back (inside a submenu, or from an app's menu to the list), then
    // the rows, split into groups at the app's separators.
    readonly property var trayModel: {
        const groups = [[]];
        if (menuStack.length > 1 || (menuKind === "list" && menuStack.length > 0))
            groups[0].push({ icon: "arrow_back", text: I18n.tr("Back"), keepOpen: true, run: () => root.back() });
        for (const e of entries) {
            const g = groups[groups.length - 1];
            if (e.kind === "app") {
                const app = e.item;
                const menuOnly = app.onlyMenu && app.hasMenu;
                g.push({ image: app.icon ?? "", text: Tray.label(app), opens: menuOnly, keepOpen: menuOnly,
                    run: () => menuOnly ? root.push(app.menu) : app.activate() });
            } else if (e.entry.isSeparator) {
                if (g.length > 0)
                    groups.push([]);
            } else {
                const en = e.entry;
                g.push({ image: en.icon ?? "", text: (en.text ?? "").replace(/_(?=\S)/, ""),
                    checked: en.buttonType !== 0 ? en.checkState === Qt.Checked : undefined,
                    enabled: en.enabled, opens: en.hasChildren, keepOpen: en.hasChildren,
                    run: () => en.hasChildren ? root.push(en) : en.triggered() });
            }
        }
        return groups.filter(g => g.length > 0);
    }
}
