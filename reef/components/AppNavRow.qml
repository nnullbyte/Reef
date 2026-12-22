import QtQuick
import Quickshell
import Quickshell.Widgets
import qs.theme
import qs.services

// A row of an app's sidebar (SURFACES.md → Apps (shared window)): Pixel-style groups are
// columns of these, the first and last rows of a group taking the card's radius-xl corners
// and the others radius-xs. The icon sits on a settings-nav-icon circle in the group's tint
// (primary, secondary or tertiary container). The current row springs into a
// secondary-container pill. In the folded rail (AppWindow.compact) only the icon shows,
// and the text becomes its accessible name.
//
//   AppNavRow { icon: "palette"; text: "Look"; tint: "primary"; first: true; current: … ; onClicked: … }
//
// Children go at the row's end (a count, a switch, a button that shows on hover).
Item {
    id: row

    property string icon: ""
    property string text: ""
    property string tint: "primary"
    // The icon circle's colors: the tint's container, or a color of the app's own (a calendar's).
    property color tintFill: tint === "tertiary" ? Colors.tertiaryContainer
        : tint === "secondary" ? Colors.secondaryContainer : Colors.primaryContainer
    property color tintInk: tint === "tertiary" ? Colors.on.tertiaryContainer
        : tint === "secondary" ? Colors.on.secondaryContainer : Colors.on.primaryContainer
    property bool current: false
    property bool first: false
    property bool last: false
    property bool dimmed: false
    // A picture instead of the icon circle (Photos' album covers), and nesting (an album's subfolders).
    property string image: ""
    property int depth: 0
    // Hide the label (the rail, or an app showing its own field in its place).
    property bool showLabel: !(appWindow?.compact ?? false)
    readonly property bool hovered: mouse.containsMouse
    readonly property alias label: labelText
    default property alias trailing: trailingRow.data
    signal clicked
    signal doubleClicked

    width: parent?.width ?? implicitWidth
    implicitHeight: appWindow?.navRow ?? Tokens.settingsNavRow
    height: implicitHeight
    opacity: dimmed ? Tokens.disabledOpacity : 1

    function _reveal() {
        if (current || activeFocus)
            appWindow?.revealNav?.(row);
    }
    readonly property var appWindow: QsWindow.window
    onAppWindowChanged: Qt.callLater(_reveal)
    onCurrentChanged: Qt.callLater(_reveal)
    onActiveFocusChanged: Qt.callLater(_reveal)

    activeFocusOnTab: true
    Accessible.role: Accessible.PageTab
    Accessible.name: text
    Accessible.selected: current
    Keys.onReturnPressed: clicked()
    Keys.onSpacePressed: clicked()
    Keys.onUpPressed: nextItemInFocusChain(false)?.forceActiveFocus()
    Keys.onDownPressed: nextItemInFocusChain(true)?.forceActiveFocus()

    ColorSpring {
        id: bg
        spec: Motion.effectsFast
        target: row.current ? Colors.secondaryContainer : Colors.surfaceContainerLow
    }
    // The current row becomes a pill; the others keep the card's corners.
    Spring {
        id: outer
        spec: Motion.spatialFast
        target: row.current ? Tokens.pill(row.height) : Tokens.radiusXl
    }
    Spring {
        id: inner
        spec: Motion.spatialFast
        target: row.current ? Tokens.pill(row.height) : Tokens.radiusXs
    }
    Rectangle {
        anchors.fill: parent
        topLeftRadius: row.first ? outer.value : inner.value
        topRightRadius: row.first ? outer.value : inner.value
        bottomLeftRadius: row.last ? outer.value : inner.value
        bottomRightRadius: row.last ? outer.value : inner.value
        color: bg.value
        border.width: row.activeFocus ? 2 : 0
        border.color: Colors.primary

        Rectangle {
            anchors.fill: parent
            topLeftRadius: parent.topLeftRadius
            topRightRadius: parent.topRightRadius
            bottomLeftRadius: parent.bottomLeftRadius
            bottomRightRadius: parent.bottomRightRadius
            color: Colors.on.surface
            opacity: mouse.pressed ? Tokens.statePressedOpacity : mouse.containsMouse && !row.current ? Tokens.stateHoverOpacity : 0
        }
    }

    MouseArea {
        id: mouse
        anchors.fill: parent
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        onClicked: {
            Sounds.click();
            row.clicked();
        }
        onDoubleClicked: row.doubleClicked()
    }

    Row {
        id: lead
        x: (row.height - Tokens.settingsNavIcon) / 2 + (row.showLabel ? row.depth * Tokens.space4 : 0)
        anchors.verticalCenter: parent.verticalCenter
        spacing: Tokens.space3
        ClippingRectangle {
            visible: row.image !== ""
            anchors.verticalCenter: parent.verticalCenter
            width: Tokens.settingsNavIcon
            height: Tokens.settingsNavIcon
            radius: Tokens.radiusSm
            color: row.tintFill
            Image {
                anchors.fill: parent
                source: row.image !== "" ? "file://" + row.image : ""
                sourceSize: Qt.size(width * 2, height * 2)
                fillMode: Image.PreserveAspectCrop
                asynchronous: true
                cache: false
            }
        }
        // The icon on a circle in the group's tint.
        Rectangle {
            visible: row.image === ""
            anchors.verticalCenter: parent.verticalCenter
            width: Tokens.settingsNavIcon
            height: Tokens.settingsNavIcon
            radius: Tokens.pill(width)
            color: row.tintFill
            Icon {
                anchors.centerIn: parent
                name: row.icon
                filled: row.current
                size: Tokens.iconMd
                color: row.tintInk
            }
        }
        StyledText {
            id: labelText
            anchors.verticalCenter: parent.verticalCenter
            visible: row.showLabel
            width: Math.min(implicitWidth, row.width - lead.x - Tokens.settingsNavIcon - Tokens.space3 - trailingRow.width - Tokens.space3_5 - (trailingRow.width > 0 ? Tokens.space2 : 0))
            elide: Text.ElideRight
            style: row.current ? "tileLabel" : "segmentLabel"
            color: row.current ? Colors.on.secondaryContainer : Colors.on.surface
            text: row.text
        }
    }

    Row {
        id: trailingRow
        visible: row.showLabel
        anchors.right: parent.right
        anchors.rightMargin: Tokens.space2
        anchors.verticalCenter: parent.verticalCenter
        spacing: Tokens.space1
    }
}
