import QtQuick
import Quickshell
import qs.theme
import qs.services
import qs.components

// Dock cay: pinned and running apps (SURFACES.md → Bar).
// Click launches or focuses (and cycles windows); middle-click opens a new window;
// right-click (or the Menu key, Shift+F10) asks the bar for the app menu (Menus.app).
// On a side edge (`vertical`) the tiles stack; the running dot always sits on the edge side.
// Magnify on hover (bar.dockMagnify; not with Reduce motion): the tile under the pointer grows
// to dock-magnify, its neighbours less the further they are (to 1 at dock-magnify-reach), each
// on spatial-fast; tiles grow away from the screen edge and spread the cay along the bar.
Cay {
    id: root

    leftPadding: vertical ? Tokens.cayPaddingTight : Tokens.space2
    rightPadding: vertical ? Tokens.cayPaddingTight : Tokens.space2
    visible: Apps.dock.length > 0
    // The magnified icons reach out of the cay.
    clipContent: !magnifyOn

    // On a Dock-style bar (Bar.dockLine): large tiles in a taller line.
    readonly property real line: QsWindow.window?.dockLine || Tokens.cayHeight
    readonly property bool large: line > Tokens.cayHeight
    readonly property real tile: large ? Tokens.dockTileLarge : Tokens.dockTile
    readonly property real icon: large ? Tokens.dockIconLarge : Tokens.dockAppIcon
    targetHeight: vertical ? contentHeight + leftPadding + rightPadding : line
    targetWidth: vertical ? line : contentWidth + leftPadding + rightPadding

    readonly property bool magnifyOn: Config.options.bar.dockMagnify && !Motion.reduceMotion
    // The pointer along the tiles (grid coordinates), while it's over them.
    readonly property bool magnifying: magnifyOn && gridHover.hovered
    readonly property real pointerAlong: vertical ? gridHover.point.position.y : gridHover.point.position.x
    // How far a magnified tile reaches out of the cay (the bar's input area takes it in while
    // magnifying, and a moment after, as the tiles settle).
    readonly property real reachOut: magnifyOn && (magnifying || settle.running) ? root.tile * (Tokens.dockMagnify - 1) : 0
    onMagnifyingChanged: if (!magnifying) settle.restart()
    Timer {
        id: settle
        interval: Tokens.menuCloseDelay
    }
    function factor(center) {
        if (!magnifying)
            return 1;
        const t = Math.max(0, 1 - Math.abs(center - pointerAlong) / Tokens.dockMagnifyReach);
        return 1 + (Tokens.dockMagnify - 1) * t * t * (3 - 2 * t);
    }

    // Right-click or the Menu key on a tile: { id, entry } and the tile.
    signal menuRequested(var app, Item tile)

    Accessible.role: Accessible.ToolBar
    Accessible.name: I18n.tr("Apps")

    Grid {
        id: grid
        // Across the cay by position, not anchors: an anchor released when the bar changes
        // sides would leave it where it was. The tiles keep their edge side where a resting
        // tile's is, so a magnified one grows away from the screen edge.
        x: !root.vertical ? 0 : root.edge === "right" ? (parent.width + root.tile) / 2 - width : (parent.width - root.tile) / 2
        y: root.vertical ? 0 : root.edge === "top" ? (parent.height - root.tile) / 2 : (parent.height + root.tile) / 2 - height
        columns: root.vertical ? 1 : 99   // one row, or one column on the left
        spacing: Tokens.space1
        verticalItemAlignment: root.edge === "top" ? Grid.AlignTop : Grid.AlignBottom
        horizontalItemAlignment: root.edge === "right" ? Grid.AlignRight : Grid.AlignLeft
        HoverHandler {
            id: gridHover
        }

        Repeater {
            model: ScriptModel {
                values: Apps.dock
                objectProp: "id"
            }

            Item {
                id: tile
                required property var modelData
                required property int index
                readonly property bool hovered: mouse.containsMouse
                // Its resting center along the tiles (the factor reads it, so the tiles moving
                // apart don't feed back into how big each one is).
                readonly property real restCenter: index * (root.tile + Tokens.space1) + root.tile / 2
                Spring {
                    id: grow
                    spec: Motion.spatialFast
                    target: root.factor(tile.restCenter)
                }
                readonly property real size: root.tile * grow.value

                width: size
                height: size

                activeFocusOnTab: true
                Accessible.role: Accessible.Button
                Accessible.name: Apps.nameFor(modelData) + (modelData.focused ? ", " + I18n.tr("focused") : modelData.running ? ", " + I18n.tr("running") : "")
                Keys.onReturnPressed: Apps.activate(modelData)
                Keys.onSpacePressed: Apps.activate(modelData)
                Keys.onPressed: event => {
                    if (event.key === Qt.Key_Menu || (event.key === Qt.Key_F10 && (event.modifiers & Qt.ShiftModifier))) {
                        root.menuRequested(tile.modelData, tile);
                        event.accepted = true;
                    }
                }

                ColorSpring {
                    id: tileBg
                    spec: Motion.effectsFast
                    target: tile.modelData.focused ? Colors.secondaryContainer : tile.hovered ? Colors.surfaceContainerHighest : Qt.alpha(Colors.surfaceContainerHighest, 0)
                }

                Spring {
                    id: corner
                    spec: Motion.spatialFast
                    target: mouse.pressed ? Tokens.radiusSm : Tokens.radiusTileSm
                }

                Rectangle {
                    anchors.fill: parent
                    radius: corner.value
                    color: tileBg.value
                    border.width: tile.activeFocus ? 2 : 0
                    border.color: Colors.primary
                }

                AppIcon {
                    anchors.centerIn: parent
                    implicitSize: root.icon * grow.value
                    source: Apps.iconFor(tile.modelData)
                    scale: mouse.pressed ? 0.92 : 1
                    Behavior on scale { MotionAnimation { spec: Motion.spatialFast } }
                }

                // Running indicator, centered in the cay padding on the screen-edge side
                // (under the tile along the bottom, over it on top, beside it on a side edge).
                Rectangle {
                    readonly property real offset: (root.line - root.tile) / 4 - width / 2
                    x: root.edge === "left" ? -offset - width : root.edge === "right" ? parent.width + offset : (parent.width - width) / 2
                    y: root.vertical ? (parent.height - height) / 2 : root.edge === "top" ? -offset - height : parent.height + offset
                    width: Tokens.runningDot
                    height: Tokens.runningDot
                    radius: Tokens.pill(width)
                    color: tile.modelData.focused ? Colors.on.surface : Colors.on.surfaceVariant
                    opacity: dotOpacity.value
                    Spring {
                        id: dotOpacity
                        spec: Motion.effectsDefault
                        target: tile.modelData.running ? 1 : 0
                    }
                }

                MouseArea {
                    id: mouse
                    anchors.fill: parent
                    hoverEnabled: true
                    acceptedButtons: Qt.LeftButton | Qt.MiddleButton | Qt.RightButton
                    cursorShape: Qt.PointingHandCursor
                    onClicked: event => {
                        if (event.button !== Qt.RightButton)
                            Sounds.click();
                        if (event.button === Qt.RightButton)
                            root.menuRequested(tile.modelData, tile);
                        else if (event.button === Qt.MiddleButton) {
                            if (tile.modelData.entry)
                                Apps.launch(tile.modelData.entry);
                        }
                        else
                            Apps.activate(tile.modelData);
                    }
                }
            }
        }
    }
}
