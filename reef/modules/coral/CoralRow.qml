import QtQuick
import qs.theme
import qs.services
import qs.components

// A quiet row of the Coral app's sidebar (coral-side-row): a small icon, or a dot for a
// conversation, and a name; nothing behind it until it's hovered, and surface-container-high
// while it's the current one. Its children go at its end (a count, buttons on hover).
//
//   CoralRow { icon: "image"; text: I18n.tr("Images"); current: …; onClicked: … }
Item {
    id: root

    property string icon: ""
    property string text: ""
    property string label: text
    property bool current: false
    property bool folded: false            // the rail: only the icon
    property bool showLabel: true
    property bool faint: false
    property color ink: current ? Colors.on.surface : Colors.on.surfaceVariant
    property real indent: 0
    readonly property alias hovered: mouse.containsMouse
    default property alias trailing: trail.data
    signal clicked
    signal doubleClicked
    signal menuRequested(real x, real y)

    width: parent?.width ?? 0
    implicitHeight: Tokens.coralSideRow
    height: implicitHeight
    activeFocusOnTab: true
    Accessible.role: Accessible.PageTab
    Accessible.name: label
    Accessible.selected: current
    Keys.onReturnPressed: clicked()
    Keys.onSpacePressed: clicked()
    Keys.onUpPressed: nextItemInFocusChain(false)?.forceActiveFocus()
    Keys.onDownPressed: nextItemInFocusChain(true)?.forceActiveFocus()
    Keys.onMenuPressed: menuRequested(width / 2, height)

    ColorSpring {
        id: bg
        spec: Motion.effectsFast
        target: root.current ? Colors.surfaceContainerHigh : mouse.containsMouse ? Qt.alpha(Colors.on.surface, Tokens.stateHoverOpacity) : Qt.alpha(Colors.surfaceContainerHigh, 0)
    }
    Rectangle {
        anchors.fill: parent
        radius: Tokens.radiusSm
        color: bg.value
        border.width: root.activeFocus ? 2 : 0
        border.color: Colors.primary
    }
    MouseArea {
        id: mouse
        anchors.fill: parent
        hoverEnabled: true
        acceptedButtons: Qt.LeftButton | Qt.RightButton
        cursorShape: Qt.PointingHandCursor
        onClicked: event => {
            if (event.button === Qt.RightButton)
                return root.menuRequested(event.x, event.y);
            Sounds.click();
            root.clicked();
        }
        onDoubleClicked: root.doubleClicked()
    }
    Icon {
        id: glyph
        visible: root.icon !== ""
        x: root.folded ? (parent.width - width) / 2 : Tokens.space2 + root.indent
        anchors.verticalCenter: parent.verticalCenter
        name: root.icon
        size: Tokens.iconXs
        filled: root.current
        color: root.ink
    }
    StyledText {
        visible: root.showLabel && !root.folded
        x: Tokens.space2 + root.indent + (root.icon !== "" ? glyph.width + Tokens.space2 : 0)
        anchors.verticalCenter: parent.verticalCenter
        width: parent.width - x - (trail.width > 0 ? trail.width + Tokens.space2 : 0) - Tokens.space2
        elide: Text.ElideRight
        style: "rowLabel"
        color: root.current ? Colors.on.surface : root.faint ? Colors.on.surfaceVariant : Colors.on.surface
        text: root.text
    }
    Row {
        id: trail
        visible: !root.folded
        anchors.right: parent.right
        anchors.rightMargin: Tokens.space1
        anchors.verticalCenter: parent.verticalCenter
        spacing: Tokens.spaceHalf
    }
}
