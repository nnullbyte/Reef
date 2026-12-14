import QtQuick
import qs.theme
import qs.services
import qs.components
import qs.modules.island

// The Island's main activity as one lock-screen pill (SURFACES.md → Lock screen; the clock
// face's, where the Pearl doesn't carry it): its art or icon, its title and subtitle, and
// its first action as a round button (play / pause for media).
//
//   LockActivity { key: "media" }
Item {
    id: root

    property string key: ""
    readonly property var act: key !== "" ? IslandState.byKey(key) : null
    readonly property bool media: key === "media"
    readonly property var action: act?.actions?.[0] ?? null
    // Off-screen pills don't load art.
    property bool live: true

    // The art or icon and the button sit as far from the ends as from the top and bottom;
    // without a button, the text ends space-4 from the end.
    readonly property real inset: (Tokens.lockIslandHeight - Tokens.lockIslandButton) / 2
    implicitWidth: Math.min(Tokens.lockActivityWidth, row.implicitWidth + inset + (action ? inset : Tokens.space4))
    implicitHeight: Tokens.lockIslandHeight

    Accessible.role: Accessible.Grouping
    Accessible.name: act ? act.spoken ?? act.title : ""

    Row {
        id: row
        x: root.inset
        anchors.verticalCenter: parent.verticalCenter
        spacing: Tokens.space3

        ShapeImage {
            anchors.verticalCenter: parent.verticalCenter
            visible: root.media
            width: Tokens.lockIslandButton
            height: Tokens.lockIslandButton
            shape: "cookie12"
            source: root.media && root.live ? Media.artUrl : ""
            icon: "music_note"
            iconSize: Tokens.iconSm
            color: Colors.surfaceContainerHigh
        }
        Rectangle {
            anchors.verticalCenter: parent.verticalCenter
            visible: !root.media
            width: Tokens.lockIslandButton
            height: Tokens.lockIslandButton
            radius: Tokens.pill(width)
            color: Colors.secondaryContainer
            Icon {
                anchors.centerIn: parent
                name: root.act?.icon ?? ""
                size: Tokens.iconMd
                filled: true
                color: Colors.on.secondaryContainer
            }
        }
        Column {
            anchors.verticalCenter: parent.verticalCenter
            readonly property real room: Tokens.lockActivityWidth - root.inset * 2 - Tokens.lockIslandButton * (root.action ? 2 : 1) - Tokens.space3 * 2
            StyledText {
                width: Math.min(implicitWidth, parent.room)
                elide: Text.ElideRight
                style: "labelLg"
                text: root.act?.title ?? ""
            }
            StyledText {
                visible: text !== ""
                width: Math.min(implicitWidth, parent.room)
                elide: Text.ElideRight
                style: "bodySm"
                color: Colors.on.surfaceVariant
                text: root.act?.subtitle ?? ""
            }
        }
        CayButton {
            anchors.verticalCenter: parent.verticalCenter
            visible: !!root.action
            size: Tokens.lockIslandButton
            iconSize: Tokens.iconMd
            icon: root.action?.icon ?? ""
            label: root.action?.label ?? ""
            selected: true
            selectedColor: Colors.primary
            selectedContentColor: Colors.on.primary
            onClicked: root.action?.run()
        }
    }
}
