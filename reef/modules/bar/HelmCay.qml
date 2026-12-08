import QtQuick
import qs.theme
import qs.services
import qs.components

// Helm cay (parts/Cays-New → Helm): the focused window. Its app's icon on a tile, the app's
// name and (bar.helmSecondary) the window's title, together at most bar-helm-text-max.
// Hovering (or focusing) it reveals Pin, Float, Fullscreen and Close: the cay grows to fit
// them (spatial-default) and they fade in. On a side edge it's the icon alone, and the
// actions stack under it. It shows the window focused on its own monitor and folds away
// when there's none.
Cay {
    id: root

    required property string screenName

    readonly property bool here: ActiveWindow.present && (ActiveWindow.monitor === "" || ActiveWindow.monitor === screenName)
    readonly property bool open: here && (hover.hovered || root.activeFocus || actions.activeFocus)

    empty: !here
    leftPadding: Tokens.cayPaddingTight
    rightPadding: vertical ? Tokens.cayPaddingTight : open ? Tokens.cayPaddingTight : Tokens.cayPadding
    color: bg.value

    ColorSpring {
        id: bg
        spec: Motion.effectsFast
        target: root.open ? Colors.surfaceContainerHigh : Colors.surfaceContainer
    }
    Spring {
        id: reveal
        spec: Motion.effectsFast
        target: root.open ? 1 : 0
    }

    readonly property var buttons: [
        { icon: "keep", label: ActiveWindow.pinned ? "Unpin" : "Pin", on: ActiveWindow.pinned, run: () => ActiveWindow.togglePin() },
        { icon: "picture_in_picture_alt", label: ActiveWindow.floating ? "Tile" : "Float", on: ActiveWindow.floating, run: () => ActiveWindow.toggleFloating() },
        { icon: ActiveWindow.fullscreen ? "close_fullscreen" : "open_in_full", label: ActiveWindow.fullscreen ? "Exit fullscreen" : "Fullscreen", on: ActiveWindow.fullscreen, run: () => ActiveWindow.toggleFullscreen() },
        { icon: "close", label: "Close window", on: false, run: () => ActiveWindow.close() }
    ]

    Grid {
        x: root.vertical ? (parent.width - width) / 2 : 0
        y: root.vertical ? 0 : (parent.height - height) / 2
        columns: root.vertical ? 1 : 99
        spacing: Tokens.space2
        horizontalItemAlignment: Grid.AlignHCenter
        verticalItemAlignment: Grid.AlignVCenter

        // The app's icon on its tile.
        Rectangle {
            width: Tokens.cayItemSm
            height: Tokens.cayItemSm
            radius: Tokens.radiusSm
            color: Colors.surfaceContainerHighest
            AppIcon {
                anchors.centerIn: parent
                implicitSize: Tokens.iconMd
                source: ActiveWindow.icon
            }
        }

        // Name and title.
        Row {
            visible: !root.vertical
            spacing: Tokens.space1
            width: Math.min(implicitWidth, Tokens.barHelmTextMax)
            clip: true
            StyledText {
                id: appName
                anchors.verticalCenter: parent.verticalCenter
                style: "barTitle"
                text: ActiveWindow.appName
                width: Math.min(implicitWidth, Tokens.barHelmTextMax)
                elide: Text.ElideRight
            }
            StyledText {
                visible: Config.options.bar.helmSecondary && ActiveWindow.title !== "" && ActiveWindow.title !== ActiveWindow.appName
                anchors.verticalCenter: parent.verticalCenter
                style: "barSubtitle"
                color: Colors.on.surfaceVariant
                text: ActiveWindow.title
                width: Math.max(0, Math.min(implicitWidth, Tokens.barHelmTextMax - appName.width - parent.spacing))
                elide: Text.ElideRight
            }
        }

        // The window's actions, revealed on hover: the cay grows by their size.
        Grid {
            id: actions
            columns: root.vertical ? 1 : 99
            spacing: Tokens.spaceHalf
            visible: reveal.value > 0.01 || root.open
            opacity: reveal.value
            // While hidden they take no room, so the cay is just the icon and the text.
            width: root.open || root.vertical ? implicitWidth : 0
            height: root.open || !root.vertical ? implicitHeight : 0
            enabled: root.open
            Repeater {
                model: root.buttons
                CayButton {
                    required property var modelData
                    size: Tokens.cayItemSm
                    iconSize: Tokens.iconSm
                    icon: modelData.icon
                    label: modelData.label
                    filled: false
                    selected: modelData.on
                    onClicked: modelData.run()
                }
            }
        }
    }

    activeFocusOnTab: here
    Accessible.role: Accessible.ToolBar
    Accessible.name: `${ActiveWindow.appName}${ActiveWindow.title ? ": " + ActiveWindow.title : ""}`

    Item {
        parent: root
        anchors.fill: parent
        HoverHandler {
            id: hover
        }
    }
}
