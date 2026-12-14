import QtQuick
import QtQuick.Effects
import Quickshell
import Quickshell.Wayland
import Quickshell.Hyprland
import qs.theme
import qs.services
import qs.components
import qs.modules
import qs.modules.menus

// Control and notification center (SURFACES.md; screens/ControlCenter).
// A Tide panel: full height on the right edge, no shadow, surface-container-low, with
// concave fillets where its inner edge meets the top and bottom of the screen. It slides
// in from its edge with spatial-default. Three cards: notifications (fills the free
// space), quick toggles, sliders. Escape, the Status cay or a click outside closes it.
// The quick toggles' header holds Edit home, Settings and the power actions. Its edit state
// is edit mode's Control center section (beside the edit island): the tile editor (drag,
// resize, remove) and the tiles that can be added; Done or Escape go back to edit mode.
// Quick menus opened while it's open (a tile's menu, the Island's output button, a
// keybind) float inside it as an elevated card over a scrim; Escape or a click on the
// scrim closes just the menu. The bar moves aside for it (Bar.qml).
// Beside a bar on the right edge it opens from the left instead (`fromLeft`), mirrored: its
// fillets on its right side, its outer corners the screen's left ones; it never meets that
// bar, so nothing is pushed.
PanelWindow {
    id: root

    required property ShellScreen modelData
    // Part of the focus grab, so clicking the (pushed-aside) Status cay toggles the panel.
    property var barWindow: null
    // Every bar component's window on this monitor (a cay on any of them toggles the panel).
    property var barWindows: []
    screen: modelData

    readonly property bool fromLeft: BarLayout.coverOn(modelData?.name ?? "", "right") > 0 && BarLayout.coverOn(modelData?.name ?? "", "left") === 0
    anchors {
        top: true
        bottom: true
        right: !root.fromLeft
        left: root.fromLeft
    }
    exclusionMode: ExclusionMode.Ignore
    color: "transparent"
    WlrLayershell.layer: WlrLayer.Top
    WlrLayershell.namespace: "reef-controlcenter"
    implicitWidth: Tokens.panelWidth + Tokens.radiusXl

    // Also open in edit mode's Control center section, in its edit state.
    readonly property bool open: (PanelState.panel === "controlCenter" || PanelState.controlCenterEditing) && PanelState.screenName === (modelData?.name ?? "")
    readonly property bool editing: open && PanelState.controlCenterEditing
    // Open, its side of the screen is taken (the Island keeps clear: ScreenOccupancy).
    readonly property var occupied: !open ? [] : [{ x: fromLeft ? 0 : (modelData?.width ?? 0) - Tokens.panelWidth, y: 0, w: Tokens.panelWidth, h: modelData?.height ?? 0 }]
    onOccupiedChanged: ScreenOccupancy.set(modelData?.name ?? "", "controlCenter", occupied)
    onEditingChanged: if (open) focusFirst.restart()
    readonly property string menu: open ? PanelState.menu : ""
    readonly property bool menuOpen: menu !== ""
    // The last menu shown, so it can animate out.
    property string shownMenu: ""
    onMenuChanged: if (menu !== "") shownMenu = menu
    onMenuOpenChanged: {
        if (menuOpen)
            menuFocus.restart();
        else if (open)
            keys.forceActiveFocus();
    }
    Timer {
        id: menuFocus
        interval: 1
        onTriggered: menuCard.nextItemInFocusChain(true)?.forceActiveFocus()
    }

    Spring {
        id: slide
        spec: Motion.spatialDefault
        target: root.open ? 0 : root.implicitWidth
    }
    visible: open || slide.value < root.implicitWidth - 0.5

    mask: Region { item: panel }
    // Frosted: the compositor blurs behind exactly the panel and its fillets.
    // An empty item anchors the region: with every part below off (solid, or fading) the
    // region would otherwise be empty, which the compositor takes as the whole surface.
    Item { id: noBlur }
    BackgroundEffect.blurRegion: Region {
        Region { item: noBlur }
        FrostRegion {
            bounds: Qt.rect(0, 0, root.width, root.height)
            area: Qt.rect(panel.x + body.x, body.y, body.width, body.height)
        }
        FilletRegion {
            bounds: Qt.rect(0, 0, root.width, root.height)
            at: Qt.point(panel.x + topFillet.x, topFillet.y)
            corner: topFillet.corner
            size: topFillet.size
        }
        FilletRegion {
            bounds: Qt.rect(0, 0, root.width, root.height)
            at: Qt.point(panel.x + bottomFillet.x, bottomFillet.y)
            corner: bottomFillet.corner
            size: bottomFillet.size
        }
    }

    // ── keyboard and dismissal ──────────────────────────────────
    WlrLayershell.keyboardFocus: open ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None
    onOpenChanged: {
        if (open)
            focusFirst.restart();
        else
            grab.armed = false;
    }
    Timer {
        id: focusFirst
        interval: 1
        onTriggered: {
            keys.forceActiveFocus();
            armGrab.restart();
        }
    }
    Timer {
        id: armGrab
        interval: 150
        onTriggered: grab.armed = root.open
    }
    Item {
        id: keys
        focus: true
        Keys.onTabPressed: keys.nextItemInFocusChain(true)?.forceActiveFocus()
    }
    Shortcut {
        sequence: "Escape"
        enabled: root.open
        onActivated: root.menuOpen ? PanelState.closeMenu()
            : root.editing ? (PanelState.editSection = "") : PanelState.closeAll()
    }
    HyprlandFocusGrab {
        id: grab
        property bool armed: false
        windows: [root].concat(root.barWindows.length > 0 ? root.barWindows : root.barWindow ? [root.barWindow] : [])
            .concat(ContextMenus.hosts[root.modelData?.name ?? ""] ? [ContextMenus.hosts[root.modelData?.name ?? ""]] : [])
        active: root.open && armed
        onCleared: if (PanelState.panel === "controlCenter") PanelState.closeAll()
    }

    // Relative times tick while open.
    property real now: Date.now()
    Timer {
        running: root.open
        interval: 30000
        repeat: true
        triggeredOnStart: true
        onTriggered: root.now = Date.now()
    }

    // ── panel ───────────────────────────────────────────────────
    Item {
        id: panel
        x: root.fromLeft ? -slide.value : slide.value
        width: root.width
        height: root.height

        // Positioned, not anchored: an anchor released when the side changes would stay put.
        EdgeFillet {
            id: topFillet
            x: root.fromLeft ? body.width : body.x - width
            y: 0
            corner: root.fromLeft ? "topLeft" : "topRight"
            color: Colors.chrome(Colors.surfaceContainerLow)
        }
        EdgeFillet {
            id: bottomFillet
            x: root.fromLeft ? body.width : body.x - width
            y: parent.height - height
            corner: root.fromLeft ? "bottomLeft" : "bottomRight"
            color: Colors.chrome(Colors.surfaceContainerLow)
        }

        Rectangle {
            id: body
            x: root.fromLeft ? 0 : parent.width - width
            width: Tokens.panelWidth
            height: parent.height
            color: Colors.chrome(Colors.surfaceContainerLow)

            Accessible.role: Accessible.Pane
            Accessible.name: I18n.tr("Control center")

            Loader {
                anchors.fill: parent
                anchors.topMargin: Tokens.space3
                anchors.bottomMargin: Tokens.space3
                anchors.rightMargin: Tokens.space3
                anchors.leftMargin: Tokens.space3
                // The cards are built while the panel shows (open, or sliding in or out).
                active: root.visible
                sourceComponent: Column {
                    id: cards
                    spacing: Tokens.space2_5

                    // ── notifications (grows to fill) ──
                    Card {
                        id: notificationsCard
                        visible: !root.editing
                        width: parent.width
                        height: parent.height - togglesCard.height - slidersCard.height - parent.spacing * 2
                        title: Notifications.count === 0 ? I18n.tr("Notifications")
                            : Notifications.count === 1 ? "1 notification" : `${Notifications.count} notifications`
                        header: [
                            Chip {
                                visible: Notifications.count > 0
                                text: I18n.tr("Clear all")
                                onClicked: Notifications.clearAll()
                            }
                        ]

                        ListView {
                            id: list
                            width: parent.width
                            height: notificationsCard.height - Tokens.space3_5 * 2 - Tokens.chipHeight - Tokens.space2_5
                            clip: true
                            spacing: Tokens.space2
                            boundsBehavior: Flickable.StopAtBounds
                            model: ScriptModel {
                                values: Notifications.list
                            }
                            delegate: NotificationCard {
                                required property var modelData
                                width: list.width
                                notification: modelData
                                now: root.now
                            }

                            // New cards slide in; removed ones fade.
                            add: Transition {
                                NumberAnimation { property: "opacity"; from: 0; to: 1; duration: Motion.duration(Motion.effectsDefault) }
                            }
                            displaced: Transition {
                                NumberAnimation { property: "y"; duration: Motion.reduceMotion ? 0 : Motion.duration(Motion.spatialDefault); easing.type: Easing.BezierSpline; easing.bezierCurve: Motion.curve(Motion.spatialDefault) }
                            }

                            StyledText {
                                anchors.centerIn: parent
                                visible: Notifications.count === 0
                                style: "bodyMd"
                                color: Colors.on.surfaceVariant
                                text: Notifications.dnd ? I18n.tr("Do not disturb is on") : I18n.tr("No notifications")
                            }
                        }
                    }

                    // ── quick toggles ──
                    Card {
                        id: togglesCard
                        visible: !root.editing
                        width: parent.width
                        title: I18n.tr("Quick toggles")
                        // Edit mode (its Control center section edits the tiles); Settings; the
                        // power actions (the panel closes and the Navigator re-forms into them).
                        header: [
                            CayButton {
                                icon: "dashboard_customize"
                                label: I18n.tr("Edit home")
                                onClicked: PanelState.open("editMode", (root.modelData?.name ?? ""))
                            },
                            CayButton {
                                icon: "settings"
                                label: I18n.tr("Settings")
                                onClicked: {
                                    PanelState.closeAll();
                                    Actions.openSettings("");
                                }
                            },
                            CayButton {
                                icon: "power_settings_new"
                                label: I18n.tr("Power actions")
                                onClicked: PanelState.open("power", (root.modelData?.name ?? ""))
                            }
                        ]

                        // Four columns, one button group per row, in the order edit mode
                        // saved (QuickTiles). A pressed tile widens and its row makes room.
                        Column {
                            width: parent.width
                            spacing: Tokens.space2

                            Repeater {
                                model: QuickTiles.rows

                                ButtonGroup {
                                    required property var modelData
                                    width: parent.width

                                    Repeater {
                                        model: modelData

                                        Tile {
                                            id: tileItem
                                            required property string modelData
                                            wide: QuickTiles.wide(modelData)
                                            icon: QuickTiles.icon(modelData)
                                            label: QuickTiles.label(modelData)
                                            sublabel: wide ? QuickTiles.sublabel(modelData) : ""
                                            checked: QuickTiles.checked(modelData)
                                            enabledState: QuickTiles.available(modelData)
                                            hasMenu: QuickTiles.hasMenu(modelData)
                                            onToggled: QuickTiles.toggle(modelData)
                                            onMenuRequested: QuickTiles.openMenu(modelData)
                                            onContextRequested: at => ContextMenus.showAt(tileItem, at.x, at.y, Menus.tile(modelData, root.modelData?.name ?? ""), { header: { icon: QuickTiles.icon(modelData), title: QuickTiles.label(modelData) } })
                                        }
                                    }
                                }
                            }
                        }
                    }

                    // ── sliders ──
                    Card {
                        id: slidersCard
                        visible: !root.editing
                        width: parent.width

                        ExpressiveSlider {
                            width: parent.width
                            icon: Audio.icon
                            label: I18n.tr("Volume")
                            value: Audio.muted ? 0 : Audio.volume
                            onMoved: v => Audio.setVolume(v)
                        }
                        ExpressiveSlider {
                            width: parent.width
                            visible: Brightness.available
                            icon: "light_mode"
                            label: I18n.tr("Brightness")
                            value: Brightness.level
                            onMoved: v => Brightness.set(v)
                        }
                    }

                    // ── edit state: the tiles, and the ones to add ──
                    Flickable {
                        id: editView
                        visible: root.editing
                        width: parent.width
                        height: parent.height
                        contentHeight: editColumn.height
                        clip: true
                        boundsBehavior: Flickable.StopAtBounds

                        Column {
                            id: editColumn
                            width: parent.width
                            spacing: Tokens.space2_5

                            Card {
                                width: parent.width
                                title: I18n.tr("Edit tiles")
                                header: [
                                    Chip {
                                        text: I18n.tr("Reset")
                                        onClicked: QuickTiles.reset()
                                    },
                                    Chip {
                                        tone: "accent"
                                        text: I18n.tr("Done")
                                        onClicked: PanelState.editSection = ""
                                    }
                                ]

                                TileEditor {
                                    width: parent.width
                                }
                            }

                            Card {
                                width: parent.width
                                visible: QuickTiles.hidden.length > 0
                                title: I18n.tr("Add tiles")

                                Flow {
                                    width: parent.width
                                    spacing: Tokens.space2

                                    Repeater {
                                        model: QuickTiles.hidden

                                        Item {
                                            id: addTile
                                            required property string modelData
                                            width: (parent.width - parent.spacing) / 2
                                            height: Tokens.editRowHeight

                                            activeFocusOnTab: true
                                            Accessible.role: Accessible.Button
                                            Accessible.name: "Add " + QuickTiles.label(modelData)
                                            Keys.onReturnPressed: QuickTiles.add(modelData)
                                            Keys.onSpacePressed: QuickTiles.add(modelData)

                                            Rectangle {
                                                anchors.fill: parent
                                                radius: Tokens.pill(height)
                                                color: Colors.surfaceContainerHigh
                                                border.width: addTile.activeFocus ? 2 : 0
                                                border.color: Colors.primary
                                                Rectangle {
                                                    anchors.fill: parent
                                                    radius: parent.radius
                                                    color: Colors.on.surface
                                                    opacity: addMouse.pressed ? Tokens.statePressedOpacity : addMouse.containsMouse ? Tokens.stateHoverOpacity : 0
                                                }
                                            }
                                            Row {
                                                x: Tokens.space3
                                                anchors.verticalCenter: parent.verticalCenter
                                                width: parent.width - Tokens.space3 * 2
                                                spacing: Tokens.space2
                                                Icon {
                                                    anchors.verticalCenter: parent.verticalCenter
                                                    name: QuickTiles.icon(addTile.modelData)
                                                    size: Tokens.iconMd
                                                    color: Colors.on.surface
                                                }
                                                StyledText {
                                                    anchors.verticalCenter: parent.verticalCenter
                                                    width: parent.width - Tokens.iconMd - Tokens.iconSm - parent.spacing * 2
                                                    style: "tileSublabel"
                                                    elide: Text.ElideRight
                                                    text: QuickTiles.label(addTile.modelData)
                                                }
                                                Icon {
                                                    anchors.verticalCenter: parent.verticalCenter
                                                    name: "add"
                                                    size: Tokens.iconSm
                                                    color: Colors.primary
                                                }
                                            }
                                            MouseArea {
                                                id: addMouse
                                                anchors.fill: parent
                                                hoverEnabled: true
                                                cursorShape: Qt.PointingHandCursor
                                                onClicked: QuickTiles.add(addTile.modelData)
                                            }
                                        }
                                    }
                                }
                            }
                        }
                    }
                }
            }

            // ── floating quick menu ──
            Spring {
                id: menuGrow
                spec: Motion.spatialDefault
                target: root.menuOpen ? 1 : 0
            }
            Spring {
                id: menuFade
                spec: Motion.effectsDefault
                target: root.menuOpen ? 1 : 0
            }

            Rectangle {
                id: scrim
                anchors.fill: parent
                color: Colors.scrim
                opacity: menuFade.value
                visible: opacity > 0.01
                MouseArea {
                    anchors.fill: parent
                    enabled: root.menuOpen
                    onClicked: PanelState.closeMenu()
                    onWheel: event => event.accepted = true
                }
            }

            RectangularShadow {
                anchors.fill: menuCard
                radius: menuCard.radius
                offset.x: Colors.shadowMenu.x
                offset.y: Colors.shadowMenu.y
                blur: Colors.shadowMenu.blur
                color: Colors.shadowMenu.color
                opacity: menuCard.opacity
                scale: menuCard.scale
                visible: menuCard.visible
            }

            Rectangle {
                id: menuCard
                anchors.centerIn: parent
                width: menuContent.width + Tokens.space4 * 2
                height: menuContent.height + Tokens.space4 * 2
                radius: Tokens.radiusXl
                color: Colors.surfaceContainerHigh
                opacity: menuFade.value
                scale: 0.85 + 0.15 * menuGrow.value
                visible: opacity > 0.01
                enabled: root.menuOpen

                Accessible.role: Accessible.Dialog
                Accessible.name: menuContent.title

                MenuContent {
                    id: menuContent
                    x: Tokens.space4
                    y: Tokens.space4
                    menu: root.shownMenu
                    live: root.menuOpen
                }
            }
        }
    }
}
