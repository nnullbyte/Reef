import QtQuick
import Quickshell.Widgets
import qs.theme
import qs.services
import qs.components

// Dive's Library (SURFACES.md → Dive → Library; apps/Dive): a grid of covers
// (dive-cover × dive-cover-height, radius-lg), recent first, local art only (else the
// icon on a tinted card with the name), and under it the chosen game with Play.
// Arrows (or the controller's d-pad) move between covers, Return plays.
Item {
    id: root

    property alias grid: grid
    // A letter typed on the covers goes to the search field.
    signal typed(string text)
    readonly property var game: GameLibrary.shown[grid.currentIndex] ?? null

    StyledText {
        id: heading
        x: Tokens.space12
        style: "titleMdEmphasized"
        color: Colors.on.surfaceVariant
        text: GameLibrary.loading ? I18n.tr("Looking for games…") : GameLibrary.query !== "" ? I18n.tr("Results") : I18n.tr("Recently played")
    }

    StyledText {
        anchors.centerIn: grid
        visible: !GameLibrary.loading && GameLibrary.shown.length === 0
        style: "bodyLg"
        color: Colors.on.surfaceVariant
        text: GameLibrary.query !== "" ? I18n.tr("No games match") : I18n.tr("No installed games")
    }

    // Each cover sits in the middle of its cell, so the chosen one's lift and ring stay
    // inside the grid (which clips); the grid sits half a gap out so the covers line up
    // with the heading.
    GridView {
        id: grid
        x: Tokens.space12 - Tokens.space5 / 2
        anchors.top: heading.bottom
        anchors.topMargin: Tokens.space3 - Tokens.space5 / 2
        anchors.bottom: detail.top
        anchors.bottomMargin: Tokens.space6
        width: Math.floor((parent.width - Tokens.space12 * 2 + Tokens.space5) / cellWidth) * cellWidth
        cellWidth: Tokens.diveCover + Tokens.space5
        cellHeight: Tokens.diveCoverHeight + Tokens.space5
        clip: true
        focus: true
        keyNavigationEnabled: true
        boundsBehavior: Flickable.StopAtBounds
        model: GameLibrary.shown
        activeFocusOnTab: true
        Accessible.role: Accessible.List
        Accessible.name: I18n.tr("Games")
        Keys.onReturnPressed: GameLibrary.play(root.game)
        Keys.onSpacePressed: GameLibrary.play(root.game)
        Keys.onPressed: event => {
            if (event.text.length === 1 && event.text.trim() !== "" && !(event.modifiers & (Qt.ControlModifier | Qt.AltModifier))) {
                root.typed(event.text);
                event.accepted = true;
            }
        }
        highlightMoveDuration: Motion.duration(Motion.spatialFast)

        delegate: Item {
            id: cell
            required property var modelData
            required property int index
            readonly property bool current: GridView.isCurrentItem
            width: grid.cellWidth
            height: grid.cellHeight
            Accessible.role: Accessible.ListItem
            Accessible.name: modelData.name + ", " + modelData.source
            Accessible.selected: current

            Spring {
                id: lift
                spec: Motion.spatialFast
                target: cell.current && grid.activeFocus ? 1.04 : 1
            }
            // The chosen cover's ring, just outside it, over the art.
            Rectangle {
                anchors.fill: cover
                anchors.margins: -Tokens.diveCoverRing
                scale: lift.value
                radius: Tokens.radiusLg + Tokens.diveCoverRing
                color: "transparent"
                visible: cell.current
                border.width: Tokens.diveCoverRing
                border.color: Colors.primary
                z: 1
            }
            ClippingRectangle {
                id: cover
                anchors.centerIn: parent
                width: Tokens.diveCover
                height: Tokens.diveCoverHeight
                radius: Tokens.radiusLg
                scale: lift.value
                color: Colors.surfaceContainerHigh

                Image {
                    id: art
                    anchors.fill: parent
                    source: cell.modelData.cover ? "file://" + cell.modelData.cover : ""
                    fillMode: Image.PreserveAspectCrop
                    sourceSize.width: width * 2
                    asynchronous: true
                }
                // No art: the icon on the tinted card, and the name.
                Column {
                    visible: art.status !== Image.Ready
                    anchors.centerIn: parent
                    width: parent.width - Tokens.space4 * 2
                    spacing: Tokens.space3
                    Rectangle {
                        anchors.horizontalCenter: parent.horizontalCenter
                        width: Tokens.tileHeight
                        height: Tokens.tileHeight
                        radius: Tokens.radiusTile
                        color: Colors.secondaryContainer
                        AppIcon {
                            anchors.centerIn: parent
                            visible: cell.modelData.icon !== ""
                            implicitSize: Tokens.appTool
                            source: cell.modelData.icon
                        }
                        Icon {
                            anchors.centerIn: parent
                            visible: cell.modelData.icon === ""
                            name: "sports_esports"
                            size: Tokens.iconLg
                            color: Colors.on.secondaryContainer
                        }
                    }
                    StyledText {
                        width: parent.width
                        horizontalAlignment: Text.AlignHCenter
                        wrapMode: Text.Wrap
                        maximumLineCount: 3
                        elide: Text.ElideRight
                        style: "titleMdEmphasized"
                        text: cell.modelData.name
                    }
                }
                MouseArea {
                    anchors.fill: parent
                    cursorShape: Qt.PointingHandCursor
                    onClicked: {
                        grid.currentIndex = cell.index;
                        grid.forceActiveFocus();
                    }
                    onDoubleClicked: GameLibrary.play(cell.modelData)
                }
            }
        }
    }

    // The chosen game.
    Rectangle {
        id: detail
        visible: !!root.game
        x: Tokens.space12
        anchors.bottom: parent.bottom
        anchors.bottomMargin: Tokens.space12
        width: parent.width - Tokens.space12 * 2
        height: Tokens.diveBarHeight + Tokens.space4 * 2
        radius: Tokens.radiusXl
        color: Colors.surfaceContainer
        Column {
            x: Tokens.space6
            anchors.verticalCenter: parent.verticalCenter
            width: parent.width - play.width - Tokens.space6 * 2
            StyledText {
                width: parent.width
                elide: Text.ElideRight
                style: "headlineSm"
                text: root.game?.name ?? ""
            }
            StyledText {
                width: parent.width
                elide: Text.ElideRight
                style: "bodyMd"
                color: Colors.on.surfaceVariant
                text: root.game ? root.game.source + " · " + GameLibrary.playedText(root.game) : ""
            }
        }
        ToneButton {
            id: play
            anchors.right: parent.right
            anchors.rightMargin: Tokens.space4
            anchors.verticalCenter: parent.verticalCenter
            height: Tokens.settingsButtonHeight
            icon: "play_arrow"
            text: I18n.tr("Play")
            label: I18n.tr("Play %1", root.game?.name ?? "")
            tone: "accent"
            textStyle: "labelLg"
            onClicked: GameLibrary.play(root.game)
        }
    }
}
