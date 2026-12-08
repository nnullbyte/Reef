import QtQuick
import qs.theme
import qs.services
import qs.components
import qs.modules
import qs.modules.menus

// Clock cay (parts/Cays-New → Clock): the time, and with bar.clockDate the date before it.
// Placed right before Status in the same zone it's docked instead, drawn inside the Status cay
// (BarCays.clockDocked), and this cay isn't built. On a side edge it's 09 over 41 in narrowed
// numerals, as the docked clock is.
// Resting on it (or clicking it, with Status menus on hover off) opens the calendar menu in
// the cay, as the Status cay does: it grows away from the screen edge into a card holding
// the menu (above the time along the bottom, under it on top, beside it on a side edge), and
// leaving it closes the menu after menu-close-delay.
Cay {
    id: root

    required property string screenName
    property bool keyboardActive: false

    readonly property bool menuOpen: PanelState.barMenu(screenName) === "calendar"
    readonly property bool hoverMenus: Config.options.bar.statusMenusOnHover
    readonly property bool fromTop: edge === "top"
    readonly property bool fromRight: edge === "right"

    // The menu's content, kept while the cay shrinks back so it can fade out.
    property bool menuShown: false
    onMenuOpenChanged: {
        if (menuOpen)
            menuShown = true;
        updateClose();
    }
    onGrownChanged: if (!grown && !menuOpen) menuShown = false
    readonly property bool hasMenu: menuOpen && content.item !== null
    // The card around the menu: space-4 around it, space-2 to the time.
    readonly property real menuWidth: !content.item ? 0 : vertical ? content.item.width + Tokens.space2 + Tokens.space4 : content.item.width + Tokens.space4 * 2
    readonly property real menuHeight: !content.item ? 0 : vertical ? content.item.height + Tokens.space4 * 2 : content.item.height + Tokens.space4 + Tokens.space2

    readonly property real rowWidth: face.implicitWidth + leftPadding + rightPadding
    readonly property real columnHeight: face.implicitHeight + leftPadding + rightPadding
    leftPadding: vertical ? Tokens.space2_5 : Tokens.cayPadding
    rightPadding: vertical ? Tokens.space2_5 : Tokens.cayPadding
    clipContent: false
    targetWidth: vertical ? Tokens.cayHeight + (hasMenu ? menuWidth : 0) : Math.max(rowWidth, hasMenu ? menuWidth : 0)
    targetHeight: vertical ? Math.max(columnHeight, hasMenu ? menuHeight : 0) : Tokens.cayHeight + (hasMenu ? menuHeight : 0)
    targetRadius: menuOpen ? Tokens.radiusXl : Tokens.cayHeight / 2
    color: bg.value

    ColorSpring {
        id: bg
        spec: Motion.effectsFast
        target: (mouse.containsMouse || root.activeFocus) && !root.menuOpen ? Colors.surfaceContainerHigh : Colors.surfaceContainer
    }

    // The time (and date): at the edge end of the cay, centered across it.
    Item {
        id: line
        parent: root
        x: root.vertical ? (root.fromRight ? root.width - Tokens.cayHeight : 0) : 0
        y: root.vertical ? 0 : root.fromTop ? 0 : root.height - Tokens.cayHeight
        width: root.vertical ? Tokens.cayHeight : root.width
        height: root.vertical ? root.columnHeight : Tokens.cayHeight

        Item {
            id: face
            anchors.centerIn: parent
            implicitWidth: root.vertical ? stacked.implicitWidth : flat.implicitWidth
            implicitHeight: root.vertical ? stacked.implicitHeight : flat.implicitHeight
            width: implicitWidth
            height: implicitHeight

            Row {
                id: flat
                visible: !root.vertical
                anchors.centerIn: parent
                spacing: Tokens.barClockDateGap
                StyledText {
                    visible: Config.options.bar.clockDate
                    anchors.verticalCenter: parent.verticalCenter
                    style: "barSubtitle"
                    color: Colors.on.surfaceVariant
                    text: Qt.formatDate(Time.now, "ddd d MMM")
                }
                StyledText {
                    anchors.verticalCenter: parent.verticalCenter
                    style: "barTitle"
                    text: Time.time
                }
            }
            // 09 over 41
            Column {
                id: stacked
                visible: root.vertical
                anchors.centerIn: parent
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
            menu: root.menuShown ? "calendar" : ""
            live: root.menuOpen
            x: root.vertical ? (root.fromRight ? Tokens.space4 : Tokens.space2) : (menuArea.width - width) / 2
            y: root.vertical ? Tokens.space4 : root.fromTop ? Tokens.space2 : menuArea.height - Tokens.space2 - height
            opacity: contentFade.value
            visible: opacity > 0.01
            enabled: root.menuOpen
            Accessible.role: Accessible.Dialog
            Accessible.name: "Calendar"
        }
    }

    activeFocusOnTab: true
    Accessible.role: Accessible.Button
    Accessible.name: `${Time.time}${Config.options.bar.clockDate ? ", " + Qt.formatDate(Time.now, "dddd d MMMM") : ""}. Calendar`
    Keys.onReturnPressed: PanelState.toggleBarMenu("calendar", screenName)
    Keys.onSpacePressed: PanelState.toggleBarMenu("calendar", screenName)

    // Only the time takes the pointer; the open card is the menu's own.
    MouseArea {
        id: mouse
        parent: root
        x: line.x
        y: line.y
        width: line.width
        height: line.height
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        onClicked: PanelState.toggleBarMenu("calendar", root.screenName)
        onContainsMouseChanged: {
            if (containsMouse && root.hoverMenus && !root.menuOpen && PanelState.panel === "")
                hoverOpen.restart();
            else
                hoverOpen.stop();
        }
    }
    Timer {
        id: hoverOpen
        interval: Tokens.menuHoverDelay
        onTriggered: if (mouse.containsMouse && PanelState.panel === "") PanelState.openBarMenu("calendar", root.screenName)
    }

    // Leaving the grown cay closes the menu, unless the keyboard drives it.
    readonly property bool pointerInside: cayHover.hovered || mouse.containsMouse
    Item {
        parent: root
        anchors.fill: parent
        HoverHandler {
            id: cayHover
        }
    }
    onPointerInsideChanged: updateClose()
    onKeyboardActiveChanged: updateClose()
    function updateClose() {
        if (menuOpen && !pointerInside && !keyboardActive)
            hoverClose.restart();
        else
            hoverClose.stop();
    }
    Timer {
        id: hoverClose
        interval: Tokens.menuCloseDelay
        onTriggered: if (root.menuOpen && !root.pointerInside && !root.keyboardActive) PanelState.closeAll()
    }
}
