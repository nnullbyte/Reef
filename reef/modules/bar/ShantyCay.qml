import QtQuick
import QtQuick.Effects
import qs.theme
import qs.services
import qs.components
import qs.modules
import qs.modules.island

// Shanty cay (parts/Cays-New → Shanty): the synced lyric line being sung over the next one,
// beside the lyrics glyph on a primary-container tile. The lines are at most
// bar-shanty-text-max long and fade out at their end; a new line rolls up into place
// (spatial-default; Reduce motion: it just changes). On a side edge it's the glyph alone.
// Clicking opens the Island's Now tab. It folds away with nothing playing or no synced
// lyrics. It counts as a Lyrics user while built, so lyrics are looked up only when shown.
Cay {
    id: root

    required property string screenName

    readonly property bool hasLines: Media.active && Lyrics.synced && Lyrics.lines.length > 0
    readonly property int index: Lyrics.current
    readonly property string line: index >= 0 ? (Lyrics.lines[index]?.text || "♪") : "♪"
    readonly property string next: Lyrics.lines[index + 1]?.text ?? ""

    empty: !hasLines
    leftPadding: vertical ? Tokens.cayPaddingTight : Tokens.cayPaddingTight
    rightPadding: vertical ? Tokens.cayPaddingTight : Tokens.cayPadding
    color: bg.value

    Component.onCompleted: Lyrics.users++
    Component.onDestruction: Lyrics.users--

    ColorSpring {
        id: bg
        spec: Motion.effectsFast
        target: mouse.containsMouse || root.activeFocus ? Colors.surfaceContainerHigh : Colors.surfaceContainer
    }

    // A new line rolls up from where the next one was.
    readonly property real lineStep: Tokens.cayHeight / 2 - Tokens.spaceHalf
    Spring {
        id: roll
        spec: Motion.spatialDefault
        target: 0
    }
    onIndexChanged: if (!Motion.reduceMotion) roll.restartFrom(lineStep)

    Row {
        x: root.vertical ? (parent.width - width) / 2 : 0
        y: root.vertical ? 0 : (parent.height - height) / 2
        spacing: Tokens.space2

        Rectangle {
            id: glyph
            width: Tokens.cayItemSm
            height: Tokens.cayItemSm
            radius: Tokens.radiusSm
            color: Colors.primaryContainer
            anchors.verticalCenter: parent.verticalCenter
            Icon {
                anchors.centerIn: parent
                name: "lyrics"
                size: Tokens.iconXs
                filled: true
                color: Colors.on.primaryContainer
            }
        }

        // The two lines, faded out at their end.
        Item {
            id: lines
            visible: !root.vertical
            anchors.verticalCenter: parent.verticalCenter
            width: Math.min(Tokens.barShantyTextMax, Math.max(current.implicitWidth, upcoming.implicitWidth))
            height: Tokens.cayHeight - Tokens.space1 * 2
            clip: true
            layer.enabled: visible
            layer.effect: MultiEffect {
                maskEnabled: true
                maskSource: fadeMask
            }

            Column {
                y: (lines.height - height) / 2 + roll.value
                StyledText {
                    id: current
                    style: "barTitle"
                    text: root.line
                }
                StyledText {
                    id: upcoming
                    style: "barSubtitle"
                    color: Colors.on.surfaceVariant
                    text: root.next
                }
            }
        }
    }
    // Opaque, then clear over the last stretch (only where the text is too long).
    Item {
        id: fadeMask
        visible: false
        layer.enabled: true
        width: lines.width
        height: lines.height
        Rectangle {
            anchors.fill: parent
            gradient: Gradient {
                orientation: Gradient.Horizontal
                GradientStop { position: 0; color: "white" }
                GradientStop { position: Math.max(0, 1 - Tokens.space6 / Math.max(1, fadeMask.width)); color: "white" }
                GradientStop { position: 1; color: current.implicitWidth > Tokens.barShantyTextMax || upcoming.implicitWidth > Tokens.barShantyTextMax ? "transparent" : "white" }
            }
        }
    }

    activeFocusOnTab: true
    Accessible.role: Accessible.Button
    Accessible.name: `Lyrics: ${root.line}. Open Now playing`
    Keys.onReturnPressed: IslandState.open("now", screenName)
    Keys.onSpacePressed: IslandState.open("now", screenName)

    MouseArea {
        id: mouse
        parent: root
        anchors.fill: parent
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        onClicked: IslandState.open("now", root.screenName)
    }
}
