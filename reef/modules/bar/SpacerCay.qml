import QtQuick
import QtQuick.Shapes
import qs.theme
import qs.components
import qs.modules
import qs.services

// Spacer cay (parts/Cays-New → Spacer): an empty bar-spacer gap that pushes the cays after it
// along its zone. Invisible, and the desktop shows through it; in edit mode's Bar section it
// shows as a dashed primary outline with a remove badge.
Cay {
    id: root

    required property string cayId
    // The bar it's on (BarLayout), so the badge takes this one off.
    property string compId: ""
    required property string screenName
    readonly property bool editing: PanelState.panel === "editMode" && PanelState.screenName === screenName && PanelState.editSection === "bar"

    shadow: false
    solid: true
    color: "transparent"
    leftPadding: 0
    rightPadding: 0
    targetWidth: vertical ? Tokens.cayHeight : Tokens.barSpacer
    targetHeight: vertical ? Tokens.barSpacer : Tokens.cayHeight
    targetRadius: Tokens.radiusMd

    Accessible.role: Accessible.Separator
    Accessible.name: I18n.tr("Space")

    Spring {
        id: outline
        spec: Motion.effectsDefault
        target: root.editing ? 1 : 0
    }

    // The dashed outline.
    Shape {
        parent: root
        anchors.fill: parent
        opacity: outline.value
        visible: opacity > 0.01
        preferredRendererType: Shape.CurveRenderer
        ShapePath {
            strokeColor: Colors.primary
            strokeWidth: 1.5
            strokeStyle: ShapePath.DashLine
            dashPattern: [3, 2]
            fillColor: "transparent"
            PathRectangle {
                x: 1
                y: 1
                width: root.width - 2
                height: root.height - 2
                radius: Tokens.radiusMd
            }
        }
    }
    // The remove badge, on its corner.
    Rectangle {
        parent: root
        x: root.width - width / 2 - Tokens.space1
        y: -height / 2 + Tokens.space1
        width: Tokens.iconSm
        height: width
        radius: Tokens.pill(width)
        color: Colors.surfaceContainerHighest
        opacity: outline.value
        visible: opacity > 0.01
        Accessible.role: Accessible.Button
        Accessible.name: I18n.tr("Remove the spacer")
        Icon {
            anchors.centerIn: parent
            name: "remove"
            size: Tokens.iconXs
            color: Colors.on.surface
        }
        MouseArea {
            anchors.fill: parent
            anchors.margins: -Tokens.spaceHalf
            enabled: root.editing
            cursorShape: Qt.PointingHandCursor
            onClicked: BarCays.remove(root.cayId, root.compId)
        }
    }
}
