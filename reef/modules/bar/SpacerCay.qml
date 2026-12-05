import QtQuick
import QtQuick.Shapes
import qs.theme
import qs.components

// A Spacer (SURFACES.md → Bar → Spacer): nothing, a cay-height gap that pushes the cays
// around it apart within its zone. Only edit mode shows it, as a dashed primary outline.
Item {
    id: root

    property bool vertical: false
    property string edge: "bottom"
    property bool bare: true
    property bool editing: false
    property bool folded: false
    readonly property real targetWidth: Tokens.cayHeight
    readonly property real targetHeight: Tokens.cayHeight
    readonly property real shapeRadius: Tokens.cayHeight / 2
    implicitWidth: Tokens.cayHeight
    implicitHeight: Tokens.cayHeight

    Spring {
        id: fade
        spec: Motion.effectsDefault
        target: root.editing ? 1 : 0
    }
    // The dashed outline.
    Shape {
        anchors.fill: parent
        opacity: fade.value
        visible: opacity > 0.01
        preferredRendererType: Shape.CurveRenderer
        ShapePath {
            fillColor: "transparent"
            strokeColor: Colors.primary
            strokeWidth: Tokens.editOutline
            strokeStyle: ShapePath.DashLine
            dashPattern: [Tokens.editDash / Tokens.editOutline, Tokens.editDash / Tokens.editOutline]
            PathRectangle {
                x: Tokens.editOutline / 2
                y: Tokens.editOutline / 2
                width: root.width - Tokens.editOutline
                height: root.height - Tokens.editOutline
                radius: Math.min(width, height) / 2
            }
        }
    }
}
