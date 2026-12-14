import QtQuick
import Quickshell
import Quickshell.Widgets
import qs.theme
import qs.services
import qs.components

// Apps home widget: up to eight app icons in a 4 × 2 grid on a surface-container-high
// radius-xl card, from the Dock's pins or the most recently opened apps (its option).
// A click opens the app.
Rectangle {
    id: root

    property var options: ({})
    property string size: "medium"
    property bool interactive: true
    readonly property real outlineRadius: radius
    readonly property int columns: 4

    readonly property var entries: {
        let ids;
        if (options.source === "recent") {
            const last = Apps.lastOpened;
            ids = Object.keys(last).sort((a, b) => last[b] - last[a]);
        } else {
            ids = Apps.pinnedIds;
        }
        return ids.map(id => DesktopEntries.byId(id)).filter(e => e && !e.noDisplay).slice(0, columns * 2);
    }

    implicitWidth: Tokens.widgetAppsWidth
    implicitHeight: grid.implicitHeight + Tokens.tilePadding * 2
    radius: Tokens.radiusXl
    color: Colors.surfaceContainerHigh

    Accessible.role: Accessible.Grouping
    Accessible.name: I18n.tr("Apps")

    Grid {
        id: grid
        x: Tokens.tilePadding
        y: Math.max(Tokens.tilePadding, (root.height - height) / 2)
        columns: root.columns
        readonly property real cell: (root.width - Tokens.tilePadding * 2 - spacing * (columns - 1)) / columns
        spacing: Tokens.space2

        Repeater {
            model: root.entries

            Item {
                id: app
                required property var modelData
                width: grid.cell
                height: grid.cell

                activeFocusOnTab: root.interactive
                Accessible.role: Accessible.Button
                Accessible.name: modelData.name
                Keys.onReturnPressed: Apps.launch(modelData)
                Keys.onSpacePressed: Apps.launch(modelData)

                Rectangle {
                    anchors.fill: parent
                    radius: Tokens.radiusTile
                    color: Colors.on.surface
                    opacity: appMouse.pressed ? Tokens.statePressedOpacity : appMouse.containsMouse ? Tokens.stateHoverOpacity : 0
                    border.width: app.activeFocus ? 2 : 0
                    border.color: Colors.primary
                }
                AppIcon {
                    anchors.centerIn: parent
                    implicitSize: Tokens.widgetAppsIcon
                    source: Quickshell.iconPath(app.modelData.icon, "application-x-executable")
                    scale: appMouse.pressed ? 0.92 : 1
                    Behavior on scale { MotionAnimation { spec: Motion.spatialFast } }
                }
                MouseArea {
                    id: appMouse
                    anchors.fill: parent
                    enabled: root.interactive
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: Apps.launch(app.modelData)
                }
            }
        }
    }

    StyledText {
        anchors.centerIn: parent
        visible: root.entries.length === 0
        style: "bodyMd"
        color: Colors.on.surfaceVariant
        text: I18n.tr("No apps yet")
    }
}
