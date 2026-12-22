import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Hyprland
import qs.theme
import qs.services

// The window Reef's apps share (SURFACES.md → Apps (shared window); apps/Window): Settings,
// Coral, and the apps after them. A normal window (Hyprland floats and centers it and draws
// its rounding and border) with:
//   - a sidebar on surface-container: the app's search field (searchPlaceholder; none when
//     empty), an optional main action (actionText, a primary-container pill), then the app's
//     own rows (navItems: AppNavRow groups and labels) and an optional footer (navFooter);
//     it scrolls when it doesn't fit;
//   - the content (the default property) on surface-container-low, beside the sidebar;
//   - a close button at the top right.
// All its text and icons are textScale (app-text-scale) times the shell's: StyledText and
// Icon read the window's textScale.
//
// Narrow: below app-compact-width the sidebar springs to an app-rail-width rail, the rows
// showing only their tinted icons; the search and main action become round buttons, and
// the search opens the sidebar out again while it's in use.
//
// Zoom: the window is the designed size times the zoom, kept inside the screen. Hyprland
// only takes a window's size when it maps, so when the zoom changes while it's open the
// window asks Hyprland to resize it (it finds itself by pid and title). The minimum size
// never exceeds the window, or Qt would draw past the edge the compositor set.
//
// Tiled (tiled: true, the Coral app): Hyprland's layout sets the size, so the window never
// resizes itself and its minimum is only the rail and a little content.
//
// Keys: Ctrl+F searches, Ctrl+W closes (closeRequested), Ctrl+1…9 emit pageRequested(0…8),
// Escape emits escapePressed (the app decides: clear the search, close a dialog, close).
FloatingWindow {
    id: root

    property real designWidth: Tokens.appWidth
    property real designHeight: Tokens.appHeight
    property real navWidth: Tokens.appNavWidth
    property real navRow: Tokens.appNavRow
    property real minimumContentWidth: designWidth / 3
    readonly property real textScale: Tokens.appTextScale
    property bool tiled: false

    property string searchPlaceholder: ""
    property alias searchText: search.text
    property string actionText: ""
    property string actionIcon: "add"
    property string closeLabel: I18n.tr("Close %1", title)
    // The close button's colors (Weather's sits on the sky, in the scene's shade).
    property color closeColor: Colors.surfaceContainerHigh
    property color closeContentColor: Colors.on.surfaceVariant
    property alias navItems: navSlot.data
    property alias navFooter: footerSlot.data
    default property alias content: contentArea.data
    readonly property alias contentItem: contentArea
    readonly property alias searchField: search

    signal closeRequested
    signal escapePressed
    signal actionTriggered
    signal searchAccepted
    signal pageRequested(int index)

    readonly property bool compact: width < Tokens.appCompactWidth
    // The rail opens out while its search is in use.
    readonly property bool railOpen: compact && (search.activeFocus || search.text !== "")
    readonly property bool folded: compact && !railOpen

    readonly property real screenWidth: screen?.width ?? Quickshell.screens[0]?.width ?? designWidth
    readonly property real screenHeight: screen?.height ?? Quickshell.screens[0]?.height ?? designHeight
    readonly property int wantWidth: Math.round(Math.min(designWidth, screenWidth - Tokens.space6 * 2))
    readonly property int wantHeight: Math.round(Math.min(designHeight, screenHeight - Tokens.cayHeight - Tokens.space6 * 2))
    implicitWidth: wantWidth
    implicitHeight: wantHeight
    minimumSize: tiled ? Qt.size(Tokens.appRailWidth + Tokens.space12, Tokens.space12)
        : Qt.size(Math.min(wantWidth, navWidth + minimumContentWidth), Math.min(wantHeight, designHeight / 2))
    color: Colors.surfaceContainerLow

    // Scrolls the sidebar just enough to show one of its rows (AppNavRow: the current one,
    // or the one with the keyboard focus).
    property Item _navShown: null
    function revealNav(row) {
        _navShown = row;
        const y = row.mapToItem(navColumn, 0, 0).y + navColumn.y, pad = Tokens.space4;
        navFlick.contentY = Math.max(0, Math.min(y - pad, Math.max(navFlick.contentY, y + row.height + pad - navFlick.height)));
    }

    function focusSearch() {
        if (searchPlaceholder !== "")
            search.forceActiveFocus();
    }

    // Once mapped, in case the compositor chose another size.
    Component.onCompleted: if (!tiled) fit.restart()
    onWantWidthChanged: fit.restart()
    onWantHeightChanged: fit.restart()
    Timer {
        id: fit
        interval: 250        // let a burst of zoom changes settle, and the window map
        onTriggered: {
            if (root.tiled)
                return;
            if (Math.abs(root.width - root.wantWidth) < 2 && Math.abs(root.height - root.wantHeight) < 2)
                return;
            clients.running = false;
            clients.running = true;
        }
    }
    Process {
        id: clients
        command: ["hyprctl", "clients", "-j"]
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    const own = JSON.parse(text).find(c => c.pid === Quickshell.processId && c.title === root.title);
                    if (!own || !own.floating)
                        return;      // tiled by the user: the layout decides
                    const w = root.wantWidth, h = root.wantHeight;
                    Hyprland.dispatch(Hyprland.usingLua ? `hl.dsp.window.resize({ x = ${w}, y = ${h}, window = "address:${own.address}" })`
                        : `resizewindowpixel exact ${w} ${h},address:${own.address}`);  // i18n: keep
                } catch (e) {
                    console.warn(root.title + ": could not resize for the zoom:", e);
                }
            }
        }
    }

    Shortcut {
        sequence: "Ctrl+F"
        enabled: root.searchPlaceholder !== ""
        onActivated: root.focusSearch()
    }
    Shortcut {
        sequence: "Ctrl+W"
        onActivated: root.closeRequested()
    }
    Instantiator {
        model: 9
        delegate: Shortcut {
            required property int index
            sequence: "Ctrl+" + (index + 1)
            onActivated: root.pageRequested(index)
        }
    }

    // Resizes the window's contents one frame late: under the basic render loop the first
    // frame at the new size goes into a buffer of the old one, and without another it stays
    // on screen, stretched, with the clicks landing beside what they show.
    property bool _resized: false
    onWidthChanged: _resized = true
    onHeightChanged: _resized = true
    Connections {
        target: root._resized ? body.Window.window : null
        function onFrameSwapped() {
            root._resized = false;
            body.Window.window.update();
        }
    }

    Item {
        id: body
        anchors.fill: parent
        focus: true
        Keys.onEscapePressed: root.escapePressed()

        // ── sidebar ──
        Spring {
            id: navSpring
            spec: Motion.spatialDefault
            target: root.folded ? Tokens.appRailWidth : root.navWidth
        }
        Rectangle {
            id: nav
            width: navSpring.value
            height: parent.height
            color: Colors.surfaceContainer
            clip: true

            Accessible.role: Accessible.PageTabList
            Accessible.name: root.title

            Flickable {
                id: navFlick
                anchors.fill: parent
                onHeightChanged: if (root._navShown) root.revealNav(root._navShown)
                contentHeight: navColumn.implicitHeight + Tokens.space4 * 2
                boundsBehavior: Flickable.StopAtBounds
                clip: true

                Column {
                    id: navColumn
                    // In the rail the column is one row wide, centered.
                    x: root.folded ? (nav.width - root.navRow) / 2 : Tokens.space4
                    y: Tokens.space4
                    width: root.folded ? root.navRow : nav.width - Tokens.space4 * 2
                    spacing: Tokens.spaceHalf

                    // Search
                    Rectangle {
                        id: searchBox
                        visible: root.searchPlaceholder !== ""
                        width: parent.width
                        height: root.navRow
                        radius: Tokens.pill(height)
                        color: Colors.surfaceContainerLow
                        border.width: search.activeFocus ? 2 : 0
                        border.color: Colors.primary

                        Icon {
                            id: searchIcon
                            x: root.folded ? (parent.width - width) / 2 : Tokens.space3_5
                            anchors.verticalCenter: parent.verticalCenter
                            name: "search"
                            size: Tokens.iconSm
                        }
                        TextInput {
                            TypingSounds {}
                            id: search
                            visible: !root.folded
                            anchors.left: searchIcon.right
                            anchors.leftMargin: Tokens.space2
                            anchors.right: parent.right
                            anchors.rightMargin: Tokens.space3_5
                            anchors.verticalCenter: parent.verticalCenter
                            clip: true
                            color: Colors.on.surface
                            selectionColor: Colors.primaryContainer
                            selectedTextColor: Colors.on.primaryContainer
                            font: Type.font("segmentLabel", undefined, root.textScale)
                            activeFocusOnTab: true
                            Accessible.role: Accessible.EditableText
                            Accessible.name: root.searchPlaceholder
                            Keys.onReturnPressed: root.searchAccepted()

                            StyledText {
                                anchors.verticalCenter: parent.verticalCenter
                                visible: search.text === ""
                                style: "segmentLabel"
                                color: Colors.on.surfaceVariant
                                text: root.searchPlaceholder
                            }
                        }
                        // Folded: the box is a round button that opens the rail out.
                        MouseArea {
                            anchors.fill: parent
                            visible: root.folded
                            cursorShape: Qt.PointingHandCursor
                            Accessible.role: Accessible.Button
                            Accessible.name: root.searchPlaceholder
                            onClicked: search.forceActiveFocus()
                        }
                    }

                    // Main action
                    Item {
                        id: action
                        visible: root.actionText !== ""
                        width: parent.width
                        height: root.navRow + (searchBox.visible ? Tokens.space2 : 0)
                        activeFocusOnTab: visible
                        Accessible.role: Accessible.Button
                        Accessible.name: root.actionText
                        Keys.onReturnPressed: root.actionTriggered()
                        Keys.onSpacePressed: root.actionTriggered()

                        Rectangle {
                            id: actionBg
                            anchors.bottom: parent.bottom
                            width: parent.width
                            height: root.navRow
                            radius: Tokens.pill(height)
                            color: Colors.primaryContainer
                            border.width: action.activeFocus ? 2 : 0
                            border.color: Colors.primary
                            Rectangle {
                                anchors.fill: parent
                                radius: parent.radius
                                color: Colors.on.primaryContainer
                                opacity: actionMouse.pressed ? Tokens.statePressedOpacity : actionMouse.containsMouse ? Tokens.stateHoverOpacity : 0
                            }
                            Row {
                                x: root.folded ? (parent.width - actionIconItem.width) / 2 : Tokens.space3_5
                                anchors.verticalCenter: parent.verticalCenter
                                spacing: Tokens.space3
                                Icon {
                                    id: actionIconItem
                                    anchors.verticalCenter: parent.verticalCenter
                                    name: root.actionIcon
                                    size: Tokens.iconMd
                                    color: Colors.on.primaryContainer
                                }
                                StyledText {
                                    anchors.verticalCenter: parent.verticalCenter
                                    visible: !root.folded
                                    style: "tileLabel"
                                    color: Colors.on.primaryContainer
                                    text: root.actionText
                                }
                            }
                            MouseArea {
                                id: actionMouse
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: root.actionTriggered()
                            }
                        }
                    }
                    Item {
                        width: 1
                        height: Tokens.space2 - parent.spacing
                        visible: searchBox.visible || action.visible
                    }

                    // The app's groups
                    Column {
                        id: navSlot
                        width: parent.width
                        spacing: Tokens.spaceHalf
                    }

                    Column {
                        id: footerSlot
                        width: parent.width
                        visible: children.length > 0 && !root.folded
                        topPadding: Tokens.space4
                    }
                }
            }
        }

        // ── content ──
        Item {
            id: contentArea
            anchors.left: nav.right
            anchors.right: parent.right
            height: parent.height
        }

        // Close
        Rectangle {
            anchors.right: parent.right
            anchors.top: parent.top
            anchors.margins: Tokens.space3
            width: Tokens.settingsClose
            height: Tokens.settingsClose
            radius: Tokens.pill(height)
            color: root.closeColor
            z: 10
            CayButton {
                anchors.fill: parent
                size: Tokens.settingsClose
                icon: "close"
                iconSize: Tokens.iconSm
                contentColor: root.closeContentColor
                label: root.closeLabel
                onClicked: root.closeRequested()
            }
        }
    }
}
