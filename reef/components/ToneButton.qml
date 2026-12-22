import QtQuick
import qs.theme
import qs.services

// A tonal pill button (Dive's bar, cards and drawer; the apps' header tools and actions):
// a rounded fill with an icon and an optional label, side by side or, with `stacked`, the
// label under the icon. tone: neutral (surface-container-high), primary, secondary or error
// (their containers), or accent (filled primary). Icon-only buttons need `label`.
//
//   ToneButton { icon: "apps"; text: "Library"; onClicked: … }
Item {
    id: root

    property string icon: ""
    property string text: ""
    property string label: text
    property string tone: "neutral"
    property bool filled: tone !== "neutral"
    property bool stacked: false
    property real radius: Tokens.pill(height)
    property real iconSize: Tokens.iconMd
    property string textStyle: "labelMd"
    property color neutralColor: Colors.surfaceContainerHigh
    readonly property bool hovered: mouse.containsMouse
    signal clicked

    property color fill: tone === "primary" ? Colors.primaryContainer
        : tone === "secondary" ? Colors.secondaryContainer
        : tone === "error" ? Colors.errorContainer
        : tone === "accent" ? Colors.primary : neutralColor
    property color content: tone === "primary" ? Colors.on.primaryContainer
        : tone === "secondary" ? Colors.on.secondaryContainer
        : tone === "error" ? Colors.on.errorContainer
        : tone === "accent" ? Colors.on.primary : Colors.on.surface

    implicitHeight: Tokens.appTool
    implicitWidth: stacked || text === "" ? implicitHeight : row.implicitWidth + Tokens.space3_5 * 2

    activeFocusOnTab: true
    Accessible.role: Accessible.Button
    Accessible.name: label
    Keys.onReturnPressed: clicked()
    Keys.onSpacePressed: clicked()

    ColorSpring {
        id: bg
        spec: Motion.effectsFast
        target: root.fill
    }
    Spring {
        id: corner
        spec: Motion.spatialFast
        target: mouse.pressed ? Math.min(Tokens.radiusMd, root.radius) : root.radius
    }
    Rectangle {
        anchors.fill: parent
        radius: corner.value
        color: bg.value
        border.width: root.activeFocus ? 2 : 0
        border.color: Colors.primary
        Rectangle {
            anchors.fill: parent
            radius: parent.radius
            color: root.content
            opacity: mouse.pressed ? Tokens.statePressedOpacity : mouse.containsMouse ? Tokens.stateHoverOpacity : 0
        }
    }

    Grid {
        id: row
        anchors.centerIn: parent
        columns: root.stacked || root.text === "" || root.icon === "" ? 1 : 2     // (an empty column would still take its spacing)
        horizontalItemAlignment: Grid.AlignHCenter
        verticalItemAlignment: Grid.AlignVCenter
        spacing: root.stacked ? Tokens.space1 : Tokens.space2
        Icon {
            visible: root.icon !== ""
            name: root.icon
            size: root.iconSize
            filled: root.filled
            color: root.content
        }
        StyledText {
            visible: root.text !== ""
            style: root.textStyle
            color: root.content
            text: root.text
        }
    }

    MouseArea {
        id: mouse
        anchors.fill: parent
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        onClicked: {
            Sounds.click();
            root.clicked();
        }
    }
}
