import QtQuick
import QtQuick.Effects
import qs.theme

// One pill of the bar (DESIGN.md §1, SURFACES.md → Bar).
// cay-height tall, radius-full, surface-container, shadow-float (frosted: the color at
// `frosted` opacity with a frost-edge hairline and no shadow; the bar blurs behind it). Its width follows the
// content with a spatial spring, so a cay re-forms in place when its content changes.
// A cay can also grow upward (the Status cay becoming a quick menu): set `targetHeight`
// and `targetRadius`; both follow with the same spring. It grows from its bottom edge.
// With the bar on the left a cay is `vertical`: cay-height wide, its height following the
// content, and leftPadding/rightPadding become the top and bottom padding.
//
//   Cay { leftPadding: Tokens.space2; rightPadding: Tokens.space2; Row { … } }
Item {
    id: root

    default property alias content: holder.data
    property bool vertical: false
    // The screen edge the bar is on (bottom | top | left | right): a cay grows away from it.
    property string edge: vertical ? "left" : "bottom"
    // Bare: no pill of its own, an item on a style's shared surface (Sandbar, Shoreline,
    // Jetty). The bar still places it and it still re-forms; only the pill isn't drawn.
    property bool bare: false
    // Nothing to show: the bar folds it away (width to 0, its gap with it).
    property bool folded: false
    property real leftPadding: Tokens.space2
    property real rightPadding: Tokens.space2
    // Size the content wants along the bar; override to drive the re-form yourself.
    // Whole pixels, so text that's a fraction of a pixel wider doesn't set the springs going.
    property real contentWidth: Math.ceil(holder.childrenRect.width)
    property real contentHeight: Math.ceil(holder.childrenRect.height)
    property real targetWidth: vertical ? Tokens.cayHeight : contentWidth + leftPadding + rightPadding
    property real targetHeight: vertical ? contentHeight + leftPadding + rightPadding : Tokens.cayHeight
    property real targetRadius: Tokens.cayHeight / 2
    // Clip the content to the area inside the paddings (off when items draw past it,
    // like the Status cay's hover circles).
    property bool clipContent: true
    property color color: Colors.surfaceContainer
    // shadow-float; off on the unified bar's backdrop.
    property bool shadow: true
    // Never frosted: on the unified bar the backdrop is the glass and the cays sit on it solid.
    property bool solid: false
    readonly property bool frostedLook: Colors.frosted && !solid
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
        visible: root.shadow && !root.frostedLook && !root.bare
    }

    Rectangle {
        id: bg
        anchors.fill: parent
        radius: Math.min(radiusSpring.value, height / 2, width / 2)
        color: root.bare ? "transparent" : root.solid ? root.color : Colors.chrome(root.color)
        border.width: root.frostedLook && !root.bare ? 1 : 0
        border.color: Colors.frostEdge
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
