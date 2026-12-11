import QtQuick
import QtQuick.Effects
import Quickshell
import Quickshell.Wayland
import qs.theme
import qs.services
import qs.components
import qs.modules

// The home screen's right-click menu (SURFACES.md → Home → Menu), one per monitor, drawn
// above windows so it's never covered. Like the app menu: a surface-container-high
// radius-xl card with shadow-menu (frosted when that's on), popping from the pointer
// (spatial-fast scale, effects-fast fade). Up/Down move, Enter picks, Escape or a click
// anywhere else closes it.
//
// On the desktop: Edit home, Change wallpaper (edit mode's wallpaper switcher), Wallpaper & style, Widget settings, Open
// terminal and Display settings. On a widget: its icon and name, its size (Small / Medium /
// Large), Customize (edit mode with it selected) and Remove.
//
//   menu.showDesktop(x, y)        menu.showWidget(entry, x, y)   (the Desktop's coordinates)
PanelWindow {
    id: root

    required property ShellScreen modelData
    screen: modelData
    readonly property string screenName: modelData?.name ?? ""

    anchors {
        top: true
        bottom: true
        left: true
        right: true
    }
    // The desktop's own frame (beside the bar's zone), so its points land where they were.
    exclusionMode: ExclusionMode.Normal
    exclusiveZone: 0
    color: "transparent"
    WlrLayershell.layer: WlrLayer.Top
    WlrLayershell.namespace: "reef-home-menu"
    WlrLayershell.keyboardFocus: open ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None

    property bool open: false
    // The widget's entry ({ id, kind, size, … }), or null on the desktop.
    property var widget: null
    property point at: Qt.point(0, 0)

    function showDesktop(x, y) {
        _show(null, x, y);
    }
    function showWidget(entry, x, y) {
        _show(entry, x, y);
    }
    function _show(entry, x, y) {
        widget = entry;
        at = Qt.point(x, y);
        open = true;
        pop.restartFrom(Motion.reduceMotion ? 1 : 0.85);
        focusFirst.restart();
    }
    function hide() {
        open = false;
    }

    visible: open || fade.value > 0.01
    mask: Region { item: catcher }

    Shortcut {
        sequence: "Escape"
        enabled: root.open
        onActivated: root.hide()
    }

    // Anything that takes the screen closes it.
    Connections {
        target: PanelState
        function onPanelChanged() { if (PanelState.panel !== "") root.hide(); }
    }

    // A click anywhere else closes it (and goes no further).
    MouseArea {
        id: catcher
        width: root.open ? root.width : 0
        height: root.open ? root.height : 0
        acceptedButtons: Qt.AllButtons
        onPressed: root.hide()
    }

    Timer {
        id: focusFirst
        interval: 1
        onTriggered: (root.widget ? sizes : rows.itemAt(0))?.forceActiveFocus()
    }

    // ── what it offers ──────────────────────────────────────────
    readonly property var actions: widget ? (widget.kind === "clock" ? [{ icon: "alarm", text: "Open Clock", run: () => Clock.open("") }] : []).concat([
            { icon: "tune", text: "Customize", run: () => {
                    Home.select(root.screenName, root.widget.id);
                    PanelState.open("editMode", root.screenName);
                } },
            { icon: "delete", text: "Remove", danger: true, run: () => Home.remove(root.screenName, root.widget.id) }
        ]) : [
            { icon: "widgets", text: "Edit home", run: () => PanelState.open("editMode", root.screenName) },
            { icon: "wallpaper", text: "Change wallpaper", run: () => PanelState.edit("wallpaper", root.screenName) },
            { icon: "palette", text: "Wallpaper & style", run: () => Actions.openSettings("look") },
            { icon: "dashboard_customize", text: "Widget settings", run: () => Actions.openSettings("widgets") },
            { icon: "terminal", text: "Open terminal", run: () => Quickshell.execDetached(["sh", "-c",
                    'cd "$HOME"; command -v xdg-terminal-exec >/dev/null && exec xdg-terminal-exec; exec "${TERMINAL:-kitty}"']) },
            { icon: "desktop_windows", text: "Display settings", run: () => Actions.openSettings("displays") }
        ]

    // ── the card ────────────────────────────────────────────────
    Spring {
        id: fade
        spec: Motion.effectsFast
        target: root.open ? 1 : 0
    }
    Spring {
        id: pop
        spec: Motion.spatialFast
        target: root.open ? 1 : 0.92
    }

    function _clamp(v, lo, hi) { return Math.max(lo, Math.min(hi, v)); }

    // Frosted: the compositor blurs behind exactly the card.
    // An empty item anchors the region: with every part below off (solid, or fading) the
    // region would otherwise be empty, which the compositor takes as the whole surface.
    Item { id: noBlur }
    BackgroundEffect.blurRegion: Region {
        Region { item: noBlur }
        FrostRegion {
            bounds: Qt.rect(0, 0, root.width, root.height)
            shown: root.open
            area: Qt.rect(menu.x, menu.y, menu.width, menu.height)
            cornerRadius: Tokens.radiusXl
        }
    }

    Item {
        id: menu
        width: Tokens.appMenuWidth
        height: column.implicitHeight + Tokens.space2 * 2
        // Opens down and right of the pointer, flipping where the screen runs out.
        readonly property bool flipX: root.at.x + width > root.width - Tokens.space2
        readonly property bool flipY: root.at.y + height > root.height - Tokens.space2
        x: root._clamp(flipX ? root.at.x - width : root.at.x, Tokens.space2, root.width - width - Tokens.space2)
        y: root._clamp(flipY ? root.at.y - height : root.at.y, Tokens.space2, root.height - height - Tokens.space2)
        transformOrigin: flipY ? (flipX ? Item.BottomRight : Item.BottomLeft) : (flipX ? Item.TopRight : Item.TopLeft)
        opacity: fade.value
        scale: pop.value
        enabled: root.open

        Accessible.role: Accessible.PopupMenu
        Accessible.name: root.widget ? (Home.labels[root.widget.kind] ?? "Widget") + " menu" : "Home menu"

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
            id: column
            x: Tokens.space2
            y: Tokens.space2
            width: parent.width - Tokens.space2 * 2
            spacing: Tokens.spaceHalf

            // A widget's header: its icon and name, then its size.
            Row {
                visible: !!root.widget
                x: Tokens.space2
                height: Tokens.appMenuRow + Tokens.space1
                spacing: Tokens.space3
                Rectangle {
                    anchors.verticalCenter: parent.verticalCenter
                    width: Tokens.appMenuIcon
                    height: Tokens.appMenuIcon
                    radius: width / 2
                    color: Colors.secondaryContainer
                    Icon {
                        anchors.centerIn: parent
                        name: root.widget ? (Home.icons[root.widget.kind] ?? "widgets") : ""
                        size: Tokens.iconSm
                        filled: true
                        color: Colors.on.secondaryContainer
                    }
                }
                StyledText {
                    anchors.verticalCenter: parent.verticalCenter
                    style: "tileLabel"
                    text: root.widget ? (Home.labels[root.widget.kind] ?? "Widget") : ""
                }
            }
            SegmentedButtons {
                id: sizes
                visible: !!root.widget
                width: parent.width
                label: "Widget size"
                options: Home.sizes.map(s => ({ value: s, label: Home.sizeLabels[s] }))
                current: root.widget?.size ?? "medium"
                onSelected: v => {
                    Home.setSize(root.screenName, root.widget.id, v);
                    root.widget = Object.assign({}, root.widget, { size: v });
                }
                Keys.onDownPressed: rows.itemAt(0)?.forceActiveFocus()
                Keys.onEscapePressed: root.hide()
            }
            Item {
                visible: !!root.widget
                width: 1
                height: Tokens.space1
            }

            Repeater {
                id: rows
                model: root.actions

                Item {
                    id: row
                    required property var modelData
                    required property int index
                    readonly property bool danger: modelData.danger ?? false
                    width: column.width
                    height: Tokens.appMenuRow

                    activeFocusOnTab: root.open
                    Accessible.role: Accessible.MenuItem
                    Accessible.name: modelData.text
                    function pick() {
                        const run = modelData.run;
                        root.hide();
                        run();
                    }
                    Keys.onReturnPressed: pick()
                    Keys.onEnterPressed: pick()
                    Keys.onSpacePressed: pick()
                    Keys.onUpPressed: index === 0 && root.widget ? sizes.forceActiveFocus() : rows.itemAt((index - 1 + rows.count) % rows.count)?.forceActiveFocus()
                    Keys.onDownPressed: rows.itemAt((index + 1) % rows.count)?.forceActiveFocus()
                    Keys.onEscapePressed: root.hide()

                    Rectangle {
                        anchors.fill: parent
                        radius: Tokens.radiusLg
                        color: Qt.alpha(row.danger ? Colors.error : Colors.on.surface, rowMouse.pressed ? Tokens.statePressedOpacity : rowMouse.containsMouse ? Tokens.stateHoverOpacity : 0)
                        border.width: row.activeFocus ? 2 : 0
                        border.color: Colors.primary
                    }
                    Row {
                        x: Tokens.space3
                        anchors.verticalCenter: parent.verticalCenter
                        spacing: Tokens.space3
                        Icon {
                            anchors.verticalCenter: parent.verticalCenter
                            name: row.modelData.icon
                            size: Tokens.iconSm
                            color: row.danger ? Colors.error : Colors.on.surfaceVariant
                        }
                        StyledText {
                            anchors.verticalCenter: parent.verticalCenter
                            width: row.width - Tokens.iconSm - Tokens.space3 * 3
                            style: "segmentLabel"
                            elide: Text.ElideRight
                            color: row.danger ? Colors.error : Colors.on.surface
                            text: row.modelData.text
                        }
                    }
                    MouseArea {
                        id: rowMouse
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: row.pick()
                    }
                }
            }
        }
    }
}
