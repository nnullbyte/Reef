import QtQuick
import QtQuick.Effects
import qs.theme
import qs.services
import qs.components

// The Dive bar (SURFACES.md → Dive; apps/Dive): a surface-container pill at the top center
// with the game's icon and name, how long it's been played and the clock (a click opens the
// game's profile menu), then Game mode, Library, Cards (the drawer), Settings and Close.
// In the Library it holds Back, the search field and Close.
Item {
    id: root

    property bool drawerOpen: false
    signal toggleDrawer
    readonly property alias firstButton: cards

    implicitWidth: (Dive.libraryOpen ? libraryRow.implicitWidth : row.implicitWidth) + Tokens.space2 * 2
    readonly property alias searchField: search
    signal searchDone
    implicitHeight: Tokens.diveBarHeight

    Accessible.role: Accessible.ToolBar
    Accessible.name: I18n.tr("Dive")

    RectangularShadow {
        anchors.fill: pill
        radius: pill.radius
        offset.x: Colors.shadowMenu.x
        offset.y: Colors.shadowMenu.y
        blur: Colors.shadowMenu.blur
        color: Colors.shadowMenu.color
        cached: true
    }
    Rectangle {
        id: pill
        anchors.fill: parent
        radius: Tokens.pill(height)
        color: Colors.surfaceContainer
    }

    // Library: Back, the search field and Close.
    Row {
        id: libraryRow
        visible: Dive.libraryOpen
        x: Tokens.space2
        anchors.verticalCenter: parent.verticalCenter
        spacing: Tokens.space2
        ToneButton {
            anchors.verticalCenter: parent.verticalCenter
            icon: "arrow_back"
            label: I18n.tr("Back to the cards")
            onClicked: Dive.closeLibrary()
        }
        Rectangle {
            anchors.verticalCenter: parent.verticalCenter
            width: Tokens.diveSearchWidth
            height: Tokens.appTool
            radius: Tokens.pill(height)
            color: Colors.surfaceContainerHigh
            border.width: search.activeFocus ? 2 : 0
            border.color: Colors.primary
            Icon {
                id: searchIcon
                x: Tokens.space3
                anchors.verticalCenter: parent.verticalCenter
                name: "search"
                size: Tokens.iconSm
                color: Colors.on.surfaceVariant
            }
            TextInput {
                TypingSounds {}
                id: search
                anchors.left: searchIcon.right
                anchors.leftMargin: Tokens.space2
                anchors.right: parent.right
                anchors.rightMargin: Tokens.space3
                anchors.verticalCenter: parent.verticalCenter
                clip: true
                color: Colors.on.surface
                selectionColor: Colors.primaryContainer
                selectedTextColor: Colors.on.primaryContainer
                font: Type.font("bodyMd")
                activeFocusOnTab: true
                text: GameLibrary.query
                onTextEdited: GameLibrary.query = text
                Accessible.role: Accessible.EditableText
                Accessible.name: I18n.tr("Search games")
                Keys.onDownPressed: root.searchDone()
                Keys.onReturnPressed: root.searchDone()
                StyledText {
                    anchors.verticalCenter: parent.verticalCenter
                    visible: search.text === ""
                    style: "bodyMd"
                    color: Colors.on.surfaceVariant
                    text: I18n.tr("Search games")
                }
            }
        }
        ToneButton {
            anchors.verticalCenter: parent.verticalCenter
            icon: "close"
            label: I18n.tr("Close Dive")
            onClicked: Dive.hide()
        }
    }

    Row {
        id: row
        visible: !Dive.libraryOpen
        x: Tokens.space2
        anchors.verticalCenter: parent.verticalCenter
        spacing: Tokens.space2

        // The game: its profile menu.
        Item {
            id: gameButton
            anchors.verticalCenter: parent.verticalCenter
            width: gameRow.implicitWidth + Tokens.space2
            height: Tokens.appTool
            activeFocusOnTab: true
            Accessible.role: Accessible.Button
            Accessible.name: game.text + ". " + sub.text + ". " + I18n.tr("Game profile")
            Keys.onReturnPressed: Dive.profileMenuOpen = !Dive.profileMenuOpen
            Keys.onSpacePressed: Dive.profileMenuOpen = !Dive.profileMenuOpen
            Rectangle {
                anchors.fill: parent
                radius: Tokens.radiusMd
                color: Qt.alpha(Colors.on.surface, gameMouse.pressed ? Tokens.statePressedOpacity : gameMouse.containsMouse || Dive.profileMenuOpen ? Tokens.stateHoverOpacity : 0)
                border.width: gameButton.activeFocus ? 2 : 0
                border.color: Colors.primary
            }
            MouseArea {
                id: gameMouse
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: Dive.profileMenuOpen = !Dive.profileMenuOpen
            }
            Row {
                id: gameRow
                anchors.verticalCenter: parent.verticalCenter
                spacing: Tokens.space2
                AppIcon {
                    anchors.verticalCenter: parent.verticalCenter
                    visible: Dive.gameIcon !== ""
                    implicitSize: Tokens.appTool
                    source: Dive.gameIcon
                }
                Column {
                    anchors.verticalCenter: parent.verticalCenter
                    leftPadding: Tokens.space1
                    StyledText {
                        id: game
                        style: "labelLg"
                        width: Math.min(implicitWidth, Tokens.diveCardWidth)
                        elide: Text.ElideRight
                        text: Dive.gameName || "Dive"
                    }
                    StyledText {
                        id: sub
                        style: "labelSm"
                        color: Colors.on.surfaceVariant
                        text: (Dive.playStart > 0 ? I18n.tr("Played ") + Dive.formatPlayed(Dive.now - Dive.playStart) + " · " : "") + Time.time + (Dive.profile ? " · Profile" : "")
                    }
                }
            }
        }
        Rectangle {
            anchors.verticalCenter: parent.verticalCenter
            width: 1
            height: Tokens.space6
            color: Colors.outlineVariant
        }
        ToneButton {
            anchors.verticalCenter: parent.verticalCenter
            icon: "sports_esports"
            text: GameMode.busy ? I18n.tr("Game mode…") : I18n.tr("Game mode")
            label: GameMode.active ? I18n.tr("Turn game mode off") : I18n.tr("Turn game mode on")
            tone: GameMode.active ? "primary" : "neutral"
            Accessible.checkable: true
            Accessible.checked: GameMode.active
            onClicked: GameMode.toggle()
        }
        ToneButton {
            anchors.verticalCenter: parent.verticalCenter
            icon: "apps"
            text: I18n.tr("Library")
            label: I18n.tr("Game library")
            onClicked: Dive.openLibrary()
        }
        ToneButton {
            id: cards
            anchors.verticalCenter: parent.verticalCenter
            icon: "dashboard_customize"
            text: I18n.tr("Cards")
            label: root.drawerOpen ? I18n.tr("Close the card drawer") : I18n.tr("Choose cards")
            tone: root.drawerOpen ? "secondary" : "neutral"
            onClicked: root.toggleDrawer()
        }
        ToneButton {
            anchors.verticalCenter: parent.verticalCenter
            icon: "settings"
            label: I18n.tr("Dive settings")
            onClicked: {
                Dive.hide();
                Actions.openSettings("reefapps");
            }
        }
        ToneButton {
            anchors.verticalCenter: parent.verticalCenter
            icon: "close"
            label: I18n.tr("Close Dive")
            onClicked: Dive.hide()
        }
    }
}
