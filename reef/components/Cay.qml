import QtQuick
import QtQuick.Effects
import Quickshell
import qs.theme
import qs.services

// One pill of the bar (DESIGN.md §1, SURFACES.md → Bar).
// cay-height tall, radius-full, surface-container, shadow-float (frosted: the color at
// `frosted` opacity with a frost-edge hairline and no shadow; the bar blurs behind it). Its width follows the
// content with a spatial spring, so a cay re-forms in place when its content changes.
// A cay can also grow upward (the Status cay becoming a quick menu): set `targetHeight`
// and `targetRadius`; both follow with the same spring. It grows from its bottom edge.
// On a side edge (left or right) a cay is `vertical`: cay-height wide, its height following
// the content, and leftPadding/rightPadding become the top and bottom padding.
//
//   Cay { leftPadding: Tokens.space2; rightPadding: Tokens.space2; Row { … } }
Item {
    id: root

    default property alias content: holder.data
    // The screen edge the bar is on (bottom | top | left | right); `vertical` on a side edge.
    property string edge: "bottom"
    property bool vertical: edge === "left" || edge === "right"
    // Nothing to show right now (a Flotsam with no background apps, a Helm with no window):
    // the bar folds the cay away and closes up the gap (Bar.qml).
    property bool empty: false
    property real leftPadding: Tokens.space2
    property real rightPadding: Tokens.space2
    // Size the content wants along the bar; override to drive the re-form yourself.
    // Whole pixels, so text that's a fraction of a pixel wider doesn't set the springs going.
    property real contentWidth: Math.ceil(holder.childrenRect.width)
    property real contentHeight: Math.ceil(holder.childrenRect.height)
    property real targetWidth: vertical ? Tokens.cayHeight : contentWidth + leftPadding + rightPadding
    property real targetHeight: vertical ? contentHeight + leftPadding + rightPadding : Tokens.cayHeight
    property real targetRadius: Tokens.pill(Tokens.cayHeight)
    // Clip the content to the area inside the paddings (off when items draw past it,
    // like the Status cay's hover circles).
    property bool clipContent: true
    // The whole cay acts as one button (a menu, an app, the control center): pointing at it
    // lays the M3 state layer over it (on-surface at state-hover, state-pressed while held),
    // the same on every cay, in every theme and frosted. Cays of several buttons (Apps,
    // Toggles, Tray, Workspaces, Home) light their own items instead. `highlight` decides
    // when (a cay grown into its menu doesn't).
    property bool hoverLayer: false
    readonly property bool hovered: cayHover.hovered
    readonly property bool pressed: cayPoint.active
    property bool highlight: hoverLayer && (hovered || activeFocus) && !grown
    property color color: Colors.surfaceContainer
    // shadow-float; off on the unified bar's backdrop.
    property bool shadow: true
    // Never frosted: on the unified bar the backdrop is the glass and the cays sit on it solid.
    property bool solid: false
    // The surface of the bar component it sits on (Bar.cayStyle; theme outside a bar): theme
    // follows Look → Transparency; solid; frosted; clear has no fill at rest (a grown cay is
    // solid, so its menu reads); bare, on a Dock-style bar, sits on its backdrop with no fill.
    readonly property string surface: QsWindow.window?.cayStyle ?? "theme"
    readonly property bool clear: (surface === "clear" && !solid || surface === "bare") && !grown
    readonly property bool frostedLook: !solid && surface !== "bare" && (surface === "frosted" ? Performance.blur : surface === "theme" ? Colors.frosted : false)
    // True while the cay is bigger than the bar (grown or still shrinking back).
    // Its corner radius as drawn (the bar's blur region follows it).
    readonly property real shapeRadius: bg.radius
    readonly property bool grown: vertical ? widthSpring.value > Tokens.cayHeight + 0.5 : heightSpring.value > Tokens.cayHeight + 0.5

    implicitWidth: widthSpring.value
    implicitHeight: heightSpring.value

    Spring {
        id: widthSpring
        spec: Motion.spatialDefault
        target: root.targetWidth
    }
    Spring {
        id: heightSpring
        spec: Motion.spatialDefault
        target: root.targetHeight
    }
    Spring {
        id: radiusSpring
        spec: Motion.spatialDefault
        target: root.targetRadius
    }

    RectangularShadow {
        anchors.fill: bg
        radius: bg.radius
        offset.x: Colors.shadowFloat.x
        offset.y: Colors.shadowFloat.y
        blur: Colors.shadowFloat.blur
        color: Colors.shadowFloat.color
        cached: true
        visible: root.shadow && !root.frostedLook && !root.clear
    }

    Rectangle {
        id: bg
        anchors.fill: parent
        radius: Math.min(radiusSpring.value, height / 2, width / 2)
        color: root.clear ? Qt.alpha(root.color, 0)
            : root.solid || root.surface === "solid" ? root.color
            : root.surface === "frosted" ? Qt.alpha(root.color, root.frostedLook ? Tokens.frostedOpacity : 1)
            : Colors.chrome(root.color)
        border.width: root.frostedLook ? 1 : 0
        border.color: Colors.frostEdge
    }

    // The state layer, over the fill and under the content.
    Rectangle {
        anchors.fill: bg
        radius: bg.radius
        color: Colors.on.surface
        opacity: stateLayer.value
        visible: opacity > 0.001
        Spring {
            id: stateLayer
            spec: Motion.effectsFast
            target: !root.highlight ? 0 : root.pressed ? Tokens.statePressedOpacity : Tokens.stateHoverOpacity
        }
    }
    HoverHandler {
        id: cayHover
    }
    // Only watches presses, passively (the cay's own MouseAreas still take the clicks).
    PointHandler {
        id: cayPoint
        enabled: root.hoverLayer
        acceptedButtons: Qt.LeftButton
        // A press let go over the cay clicks (its buttons' own clicks are the same press).
        onActiveChanged: if (!active && cayHover.hovered) Sounds.click()
    }

    Item {
        id: holder
        x: root.vertical ? 0 : root.leftPadding
        y: root.vertical ? root.leftPadding : 0
        width: root.vertical ? root.width : root.width - root.leftPadding - root.rightPadding
        height: root.vertical ? root.height - root.leftPadding - root.rightPadding : root.height
        clip: root.clipContent
    }
}
