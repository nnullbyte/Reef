import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Hyprland
import qs.theme
import qs.services
import qs.components

// The Settings app (SURFACES.md → Settings app; screens/Settings). A normal window
// (Hyprland draws its rounding and border) with a sidebar on surface-container: the
// search field, then the pages in Pixel-style groups (SettingsState.categories): a card of
// rows per group on surface-container-low, outer corners radius-xl and inner ones
// radius-xs, each icon on a circle in the group's tint; the current page turns into a
// secondary-container pill. The page
// sits on surface-container-low with its title in settings-title. Typing in the search
// field lists the matching settings across pages; picking one opens its page.
// The close button, or closing the window, leaves; it remembers the page.
//
// Zoom: the window is the designed size times the zoom, kept inside the screen. Hyprland
// only takes a window's size when it maps, so when the zoom changes while Settings is open
// Reef asks Hyprland to resize it (it finds its own window by pid and title). The minimum
// size never exceeds the window, or Qt would draw past the edge the compositor set.
FloatingWindow {
    id: root

    title: "Settings"
    // Its text and icons are larger than the shell's (StyledText and Icon read this).
    readonly property real textScale: Tokens.settingsTextScale
    readonly property real screenWidth: screen?.width ?? Quickshell.screens[0]?.width ?? Tokens.settingsWidth
    readonly property real screenHeight: screen?.height ?? Quickshell.screens[0]?.height ?? Tokens.settingsHeight
    readonly property int wantWidth: Math.round(Math.min(Tokens.settingsWidth, screenWidth - Tokens.space6 * 2))
    readonly property int wantHeight: Math.round(Math.min(Tokens.settingsHeight, screenHeight - Tokens.cayHeight - Tokens.space6 * 2))
    implicitWidth: wantWidth
    implicitHeight: wantHeight
    minimumSize: Qt.size(Math.min(wantWidth, Tokens.settingsNavWidth + Tokens.settingsWidth / 3), Math.min(wantHeight, Tokens.settingsHeight / 2))
    color: Colors.surfaceContainerLow

    // Once mapped, in case the compositor chose another size.
    Component.onCompleted: fit.restart()
    onWantWidthChanged: fit.restart()
    onWantHeightChanged: fit.restart()
    Timer {
        id: fit
        interval: 250        // let a burst of zoom changes settle, and the window map
        onTriggered: {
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
                    if (!own)
                        return;
                    const w = root.wantWidth, h = root.wantHeight;
                    Hyprland.dispatch(Hyprland.usingLua ? `hl.dsp.window.resize({ x = ${w}, y = ${h}, window = "address:${own.address}" })`
                        : `resizewindowpixel exact ${w} ${h},address:${own.address}`);
                } catch (e) {
                    console.warn("Settings: could not resize for the zoom:", e);
                }
            }
        }
    }

    onClosed: SettingsState.close()

    readonly property var results: {
        const q = SettingsState.query.trim().toLowerCase();
        if (q === "")
            return [];
        return SettingsState.index
            .filter(e => e[1].toLowerCase().includes(q) || e[2].includes(q) || SettingsState.title(e[0]).toLowerCase().includes(q))
            .map(e => ({ page: e[0], label: e[1] }));
    }
    readonly property bool searching: SettingsState.query.trim() !== ""

    Item {
        anchors.fill: parent
        focus: true
        Keys.onEscapePressed: {
            if (root.searching)
                SettingsState.query = "";
            else
                SettingsState.close();
        }

        // ── sidebar ──
        Rectangle {
            id: nav
            width: Tokens.settingsNavWidth
            height: parent.height
            color: Colors.surfaceContainer

            Accessible.role: Accessible.PageTabList
            Accessible.name: "Settings sections"

            // Scrolls when the rows don't fit (a large zoom on a short screen).
            Flickable {
                anchors.fill: parent
                contentHeight: navColumn.implicitHeight + Tokens.space4 * 2
                boundsBehavior: Flickable.StopAtBounds
                clip: true

                Column {
                    id: navColumn
                    x: Tokens.space4
                    y: Tokens.space4
                    width: nav.width - Tokens.space4 * 2
                    spacing: Tokens.spaceHalf

                    // Search settings
                    Rectangle {
                        width: parent.width
                        height: Tokens.settingsNavRow
                        radius: height / 2
                        color: Colors.surfaceContainerLow
                        border.width: search.activeFocus ? 2 : 0
                        border.color: Colors.primary

                        Icon {
                            id: searchIcon
                            x: Tokens.space3_5
                            anchors.verticalCenter: parent.verticalCenter
                            name: "search"
                            size: Tokens.iconSm
                        }
                        TextInput {
                            id: search
                            anchors.left: searchIcon.right
                            anchors.leftMargin: Tokens.space2
                            anchors.right: parent.right
                            anchors.rightMargin: Tokens.space3_5
                            anchors.verticalCenter: parent.verticalCenter
                            clip: true
                            color: Colors.on.surface
                            selectionColor: Colors.primaryContainer
                            selectedTextColor: Colors.on.primaryContainer
                            font: Type.font("segmentLabel", undefined, QsWindow.window?.textScale ?? 1)
                            text: SettingsState.query
                            onTextChanged: SettingsState.query = text
                            activeFocusOnTab: true
                            Accessible.role: Accessible.EditableText
                            Accessible.name: "Search settings"
                            Keys.onReturnPressed: if (root.results.length > 0) root.pick(root.results[0].page)

                            StyledText {
                                anchors.verticalCenter: parent.verticalCenter
                                visible: search.text === ""
                                style: "segmentLabel"
                                color: Colors.on.surfaceVariant
                                text: "Search settings"
                            }
                        }
                    }
                    Item {
                        width: 1
                        height: Tokens.space2 - parent.spacing
                    }

                    // Pixel-style groups: a card of rows per category, the outer corners
                    // round and the inner ones tight, space-2 between the cards.
                    Repeater {
                        model: SettingsState.categories

                        Column {
                            id: group
                            required property var modelData
                            required property int index
                            width: parent.width
                            spacing: Tokens.spaceHalf
                            topPadding: index > 0 ? Tokens.space2 : 0

                            Accessible.role: Accessible.Grouping
                            Accessible.name: modelData.title

                            Repeater {
                                model: group.modelData.pages

                                Item {
                                    id: navRow
                                    required property string modelData
                                    required property int index
                                    readonly property var pageInfo: SettingsState.pageById(modelData)
                                    readonly property bool first: index === 0
                                    readonly property bool last: index === group.modelData.pages.length - 1
                                    readonly property bool current: !root.searching && SettingsState.page === modelData
                                    readonly property bool matches: !root.searching || root.results.some(r => r.page === modelData)
                                    readonly property string tint: group.modelData.tint

                                    width: parent.width
                                    height: Tokens.settingsNavRow
                                    opacity: matches ? 1 : Tokens.disabledOpacity

                                    activeFocusOnTab: true
                                    Accessible.role: Accessible.PageTab
                                    Accessible.name: pageInfo?.title ?? modelData
                                    Accessible.selected: current
                                    Keys.onReturnPressed: root.pick(modelData)
                                    Keys.onSpacePressed: root.pick(modelData)
                                    Keys.onUpPressed: nextItemInFocusChain(false)?.forceActiveFocus()
                                    Keys.onDownPressed: nextItemInFocusChain(true)?.forceActiveFocus()

                                    ColorSpring {
                                        id: navBg
                                        spec: Motion.effectsFast
                                        target: navRow.current ? Colors.secondaryContainer : Colors.surfaceContainerLow
                                    }
                                    // The selected row becomes a pill; the others keep the card's corners.
                                    Spring {
                                        id: outer
                                        spec: Motion.spatialFast
                                        target: navRow.current ? navRow.height / 2 : Tokens.radiusXl
                                    }
                                    Spring {
                                        id: inner
                                        spec: Motion.spatialFast
                                        target: navRow.current ? navRow.height / 2 : Tokens.radiusXs
                                    }
                                    Rectangle {
                                        anchors.fill: parent
                                        topLeftRadius: navRow.first ? outer.value : inner.value
                                        topRightRadius: navRow.first ? outer.value : inner.value
                                        bottomLeftRadius: navRow.last ? outer.value : inner.value
                                        bottomRightRadius: navRow.last ? outer.value : inner.value
                                        color: navBg.value
                                        border.width: navRow.activeFocus ? 2 : 0
                                        border.color: Colors.primary

                                        Rectangle {
                                            anchors.fill: parent
                                            topLeftRadius: parent.topLeftRadius
                                            topRightRadius: parent.topRightRadius
                                            bottomLeftRadius: parent.bottomLeftRadius
                                            bottomRightRadius: parent.bottomRightRadius
                                            color: Colors.on.surface
                                            opacity: navMouse.pressed ? Tokens.statePressedOpacity : navMouse.containsMouse && !navRow.current ? Tokens.stateHoverOpacity : 0
                                        }
                                    }
                                    Row {
                                        x: (navRow.height - Tokens.settingsNavIcon) / 2
                                        anchors.verticalCenter: parent.verticalCenter
                                        spacing: Tokens.space3
                                        // The icon on a circle in the group's tint.
                                        Rectangle {
                                            anchors.verticalCenter: parent.verticalCenter
                                            width: Tokens.settingsNavIcon
                                            height: Tokens.settingsNavIcon
                                            radius: width / 2
                                            color: navRow.tint === "tertiary" ? Colors.tertiaryContainer
                                                : navRow.tint === "secondary" ? Colors.secondaryContainer : Colors.primaryContainer
                                            Icon {
                                                anchors.centerIn: parent
                                                name: navRow.pageInfo?.icon ?? ""
                                                filled: navRow.current
                                                size: Tokens.iconMd
                                                color: navRow.tint === "tertiary" ? Colors.on.tertiaryContainer
                                                    : navRow.tint === "secondary" ? Colors.on.secondaryContainer : Colors.on.primaryContainer
                                            }
                                        }
                                        StyledText {
                                            anchors.verticalCenter: parent.verticalCenter
                                            style: navRow.current ? "tileLabel" : "segmentLabel"
                                            color: navRow.current ? Colors.on.secondaryContainer : Colors.on.surface
                                            text: navRow.pageInfo?.title ?? navRow.modelData
                                        }
                                    }
                                    MouseArea {
                                        id: navMouse
                                        anchors.fill: parent
                                        hoverEnabled: true
                                        cursorShape: Qt.PointingHandCursor
                                        onClicked: root.pick(navRow.modelData)
                                    }
                                }
                            }
                        }
                    }
                }
            }
        }

        // ── page ──
        Flickable {
            id: flick
            anchors.left: nav.right
            anchors.right: parent.right
            height: parent.height
            contentHeight: page.implicitHeight + Tokens.space6 * 2
            clip: true
            boundsBehavior: Flickable.StopAtBounds

            Column {
                id: page
                x: Tokens.settingsPagePadding
                y: Tokens.space6
                width: flick.width - Tokens.settingsPagePadding * 2
                spacing: Tokens.settingsGap

                StyledText {
                    width: parent.width - Tokens.settingsClose - Tokens.space2
                    style: "settingsTitle"
                    elide: Text.ElideRight
                    text: root.searching ? "Search" : SettingsState.title(SettingsState.page)
                    Accessible.role: Accessible.Heading
                }

                // Search results
                Column {
                    width: parent.width
                    visible: root.searching
                    spacing: Tokens.spaceHalf

                    StyledText {
                        visible: root.results.length === 0
                        style: "bodyMd"
                        color: Colors.on.surfaceVariant
                        text: "No settings match"
                    }
                    Repeater {
                        model: root.searching ? root.results : []
                        ListRow {
                            required property var modelData
                            width: page.width
                            icon: SettingsState.pages.find(p => p.id === modelData.page)?.icon ?? ""
                            title: modelData.label
                            subtitle: SettingsState.title(modelData.page)
                            onClicked: root.pick(modelData.page)
                        }
                    }
                }

                Loader {
                    id: pageLoader
                    width: parent.width
                    visible: !root.searching
                    source: ({
                        look: "LookPage.qml",
                        apps: "AppsPage.qml",
                        widgets: "WidgetsPage.qml",
                        lock: "LockPage.qml",
                        user: "UserPage.qml",
                        displays: "DisplaysPage.qml",
                        bar: "BarIslandPage.qml",
                        sound: "SoundPage.qml",
                        network: "NetworkPage.qml",
                        bluetooth: "BluetoothPage.qml",
                        coral: "CoralPage.qml",
                        keyboard: "KeyboardPage.qml",
                        power: "PowerPage.qml",
                        accessibility: "AccessibilityPage.qml",
                        about: "AboutPage.qml"
                    })[SettingsState.page] ?? ""
                    opacity: pageFade.value
                    Spring {
                        id: pageFade
                        spec: Motion.effectsDefault
                        target: 1
                    }
                    onSourceChanged: {
                        pageFade.restartFrom(0);
                        flick.contentY = 0;
                    }
                }
            }
        }

        // Close
        Rectangle {
            anchors.right: parent.right
            anchors.top: parent.top
            anchors.margins: Tokens.space3
            width: Tokens.settingsClose
            height: Tokens.settingsClose
            radius: height / 2
            color: Colors.surfaceContainerHigh
            CayButton {
                anchors.fill: parent
                size: Tokens.settingsClose
                icon: "close"
                iconSize: Tokens.iconSm
                label: "Close settings"
                onClicked: SettingsState.close()
            }
        }
    }

    function pick(id) {
        SettingsState.query = "";
        SettingsState.page = id;
    }
}
