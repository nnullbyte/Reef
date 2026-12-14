import QtQuick
import qs.theme
import qs.services
import qs.components
import qs.modules
import qs.modules.menus

// A one-thing cay that can grow into its quick menu (SURFACES.md → Bar, Quick menus): the
// Clock, Date, Wi-Fi, Bluetooth, Sound, Battery and System Menu cays. Its face (the children)
// sits centered at the screen-edge end of the cay. Resting on it (or clicking it, with Status
// menus on hover off) opens `menu` in the cay: it grows away from the screen edge into a
// radius-xl card holding the menu (above the face along the bottom, under it on top, beside it
// on a side edge), and leaving it closes the menu after menu-close-delay. The menu is this
// cay's own (`owner`, PanelState.menuOwner), so the Status cay doesn't open it too.
// Without a menu, a click (or Enter) emits `activated`. Scrolling emits `scrolled`.
//
//   MenuCay { owner: "wifi"; menu: "wifi"; label: Network.label; screenName: …; Icon { … } }
Cay {
    id: root

    required property string screenName
    property bool keyboardActive: false
    // The quick menu (MenuContent's name), or "" for a cay that only clicks.
    property string menu: ""
    // This cay's id: the owner of the menu while it's grown out of this cay.
    property string owner: ""
    property string label: ""
    default property alias face: faceHolder.data
    // The face is pointed at, focused or open: icons brighten (on-surface).
    // A menu shown apart from the cay (the System Menu's list) is open: the face stays bright.
    property bool listOpen: false
    readonly property bool hot: hovered || activeFocus || menuOpen || listOpen
    signal activated
    signal scrolled(int direction)

    readonly property bool menuOpen: menu !== "" && PanelState.barMenu(screenName, owner) === menu
    readonly property bool hoverMenus: Config.options.bar.statusMenusOnHover
    readonly property bool fromTop: edge === "top"
    readonly property bool fromRight: edge === "right"

    function toggleMenu() {
        PanelState.toggleBarMenu(menu, screenName, owner);
    }
    function use() {
        if (menu !== "")
            toggleMenu();
        else
            activated();
    }

    // The menu's content, kept while the cay shrinks back so it can fade out.
    property bool menuShown: false
    onMenuOpenChanged: {
        if (menuOpen)
            menuShown = true;
        updateClose();
    }
    onGrownChanged: if (!grown && !menuOpen) menuShown = false
    readonly property bool hasMenu: menuOpen && content.item !== null
    // The card around the menu: space-4 around it, space-2 to the face.
    readonly property real menuWidth: !content.item ? 0 : vertical ? content.item.width + Tokens.space2 + Tokens.space4 : content.item.width + Tokens.space4 * 2
    readonly property real menuHeight: !content.item ? 0 : vertical ? content.item.height + Tokens.space4 * 2 : content.item.height + Tokens.space4 + Tokens.space2

    readonly property real rowWidth: Math.max(Tokens.cayHeight, faceHolder.implicitWidth + leftPadding + rightPadding)
    readonly property real columnHeight: Math.max(Tokens.cayHeight, faceHolder.implicitHeight + leftPadding + rightPadding)
    leftPadding: vertical ? Tokens.space2_5 : Tokens.cayPadding
    rightPadding: vertical ? Tokens.space2_5 : Tokens.cayPadding
    clipContent: false
    targetWidth: vertical ? Tokens.cayHeight + (hasMenu ? menuWidth : 0) : Math.max(rowWidth, hasMenu ? menuWidth : 0)
    targetHeight: vertical ? Math.max(columnHeight, hasMenu ? menuHeight : 0) : Tokens.cayHeight + (hasMenu ? menuHeight : 0)
    targetRadius: menuOpen ? Tokens.radiusXl : Tokens.pill(Tokens.cayHeight)
    hoverLayer: true
    highlight: (hovered || activeFocus) && !menuOpen && !grown

    // The face: at the edge end of the cay, centered across it.
    Item {
        id: line
        parent: root
        x: root.vertical ? (root.fromRight ? root.width - Tokens.cayHeight : 0) : 0
        y: root.vertical ? 0 : root.fromTop ? 0 : root.height - Tokens.cayHeight
        width: root.vertical ? Tokens.cayHeight : root.width
        height: root.vertical ? root.columnHeight : Tokens.cayHeight

        Item {
            id: faceHolder
            anchors.centerIn: parent
            implicitWidth: childrenRect.width
            implicitHeight: childrenRect.height
            width: implicitWidth
            height: implicitHeight
        }
    }

    // The menu area: the rest of the cay, clipped so the card is uncovered as the cay grows.
    Item {
        id: menuArea
        parent: root
        x: root.vertical ? (root.fromRight ? 0 : Tokens.cayHeight) : 0
        y: root.vertical ? 0 : root.fromTop ? Tokens.cayHeight : 0
        width: root.vertical ? Math.max(0, root.width - Tokens.cayHeight) : root.width
        height: root.vertical ? root.height : Math.max(0, root.height - Tokens.cayHeight)
        clip: true

        Spring {
            id: contentFade
            spec: Motion.effectsDefault
            target: root.menuOpen ? 1 : 0
        }
        MenuContent {
            id: content
            menu: root.menuShown ? root.menu : ""
            live: root.menuOpen
            x: root.vertical ? (root.fromRight ? Tokens.space4 : Tokens.space2) : (menuArea.width - width) / 2
            y: root.vertical ? Tokens.space4 : root.fromTop ? Tokens.space2 : menuArea.height - Tokens.space2 - height
            opacity: contentFade.value
            visible: opacity > 0.01
            enabled: root.menuOpen
            Accessible.role: Accessible.Dialog
            Accessible.name: title
        }
    }

    // A busy menu (typing a Wi-Fi password) holds the cay open.
    readonly property bool holdOpen: menuOpen && content.holdOpen

    activeFocusOnTab: true
    Accessible.role: Accessible.Button
    Accessible.name: label
    Keys.onReturnPressed: use()
    Keys.onSpacePressed: use()

    // Only the face takes the pointer; the open card is the menu's own.
    MouseArea {
        id: mouse
        parent: root
        x: line.x
        y: line.y
        width: line.width
        height: line.height
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        onClicked: root.use()
        onWheel: event => {
            const d = event.angleDelta.y || -event.angleDelta.x;
            if (Math.abs(d) >= 1)
                root.scrolled(d > 0 ? 1 : -1);
        }
        onContainsMouseChanged: {
            if (containsMouse && root.menu !== "" && root.hoverMenus && !root.menuOpen && PanelState.panel === "")
                hoverOpen.restart();
            else
                hoverOpen.stop();
        }
    }
    Timer {
        id: hoverOpen
        interval: Tokens.menuHoverDelay
        onTriggered: if (mouse.containsMouse && PanelState.panel === "") PanelState.openBarMenu(root.menu, root.screenName, root.owner)
    }

    // Leaving the grown cay closes the menu, unless it's busy or the keyboard drives it.
    // On the cay itself (Cay.hovered): an ancestor of the menu, so the menu's own rows
    // (hover-enabled MouseAreas) don't hide the pointer from it.
    readonly property bool pointerInside: hovered || mouse.containsMouse
    onPointerInsideChanged: updateClose()
    onKeyboardActiveChanged: updateClose()
    onHoldOpenChanged: updateClose()
    function updateClose() {
        if (menuOpen && !pointerInside && !holdOpen && !keyboardActive)
            hoverClose.restart();
        else
            hoverClose.stop();
    }
    Timer {
        id: hoverClose
        interval: Tokens.menuCloseDelay
        onTriggered: if (root.menuOpen && !root.pointerInside && !root.holdOpen && !root.keyboardActive) PanelState.closeAll()
    }
}
