import QtQuick
import Quickshell
import qs.theme
import qs.components

// One search result (screens/Search): an app icon or a glyph, a title and a subtitle.
// The keyboard-selected row sits on secondary-container; hover tints it.
Item {
    id: root

    required property var result
    property bool selected: false
    signal activated
    // Right-click: the pointer in the row.
    signal menuRequested(point at)

    implicitHeight: Tokens.searchRowHeight
    // Apps carry an icon name (`iconName`), resolved only while the row exists.
    readonly property string iconSource: result.iconSource || (result.iconName !== undefined ? Quickshell.iconPath(result.iconName, "application-x-executable") : "")

    Accessible.role: Accessible.ListItem
    Accessible.name: result.title + (result.subtitle ? ", " + result.subtitle : "")
    Accessible.selected: selected

    ColorSpring {
        id: bg
        spec: Motion.effectsFast
        target: root.selected ? Colors.secondaryContainer
            : mouse.containsMouse ? Colors.surfaceContainerHigh : Qt.alpha(Colors.surfaceContainerHigh, 0)
    }

    Rectangle {
        anchors.fill: parent
        radius: Tokens.radiusLg
        color: bg.value
    }

    Row {
        anchors.fill: parent
        anchors.leftMargin: Tokens.space3
        anchors.rightMargin: Tokens.space3
        spacing: Tokens.space3

        Item {
            anchors.verticalCenter: parent.verticalCenter
            width: Tokens.searchRowIcon
            height: Tokens.searchRowIcon

            // Only the one this row needs is built: an app icon (looked up here, so only
            // rows in view ask the icon theme), a glyph, or Coral's mark.
            Loader {
                anchors.centerIn: parent
                active: root.iconSource !== ""
                sourceComponent: AppIcon {
                    implicitSize: Tokens.searchRowIcon
                    source: root.iconSource
                }
            }
            Loader {
                anchors.centerIn: parent
                active: root.iconSource === "" && root.result.icon !== ""
                sourceComponent: Icon {
                    name: root.result.icon
                    size: Tokens.iconLg
                    color: root.selected ? Colors.on.secondaryContainer : Colors.on.surfaceVariant
                }
            }
            Loader {
                anchors.centerIn: parent
                active: root.result.kind === "coral"
                sourceComponent: ShapeItem {
                    width: Tokens.iconLg
                    height: Tokens.iconLg
                    radii: Shapes.sample("clover4", width, height)
                    color: Colors.primary
                }
            }
        }

        Column {
            anchors.verticalCenter: parent.verticalCenter
            width: parent.width - Tokens.searchRowIcon - parent.spacing

            StyledText {
                width: parent.width
                style: "searchTitle"
                elide: Text.ElideRight
                color: Colors.on.surface
                text: root.result.title
            }
            StyledText {
                width: parent.width
                visible: text !== ""
                style: "bodySm"
                elide: Text.ElideRight
                color: Colors.on.surfaceVariant
                text: root.result.subtitle
            }
        }
    }

    MouseArea {
        id: mouse
        anchors.fill: parent
        hoverEnabled: true
        acceptedButtons: Qt.LeftButton | Qt.RightButton
        cursorShape: Qt.PointingHandCursor
        onClicked: event => event.button === Qt.RightButton ? root.menuRequested(Qt.point(event.x, event.y)) : root.activated()
    }
}
