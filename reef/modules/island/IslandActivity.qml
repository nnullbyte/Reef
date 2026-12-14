import QtQuick
import qs.theme
import qs.services
import qs.components

// A collapsed live activity (parts/Island-Rest): a leading glyph on the left
// (icon, red dot, or media artwork) and a readout on the right (text or waveform).
// Used by the Island; `compact` shows only the glyph, centered (the secondary
// activity's circle beside the Island).
Item {
    id: root

    property Activity activity: null
    property bool compact: false
    readonly property bool hasActivity: activity !== null

    // Paddings from the mockup: artwork sits closer to the edge, a dot a little further.
    readonly property real startPadding: !hasActivity ? 0
        : activity.leading === "art" ? Tokens.cayPaddingTight
        : activity.leading === "dot" ? Tokens.space3 : Tokens.space2_5
    readonly property real endPadding: Tokens.space3_5

    Item {
        id: lead
        x: root.compact ? (root.width - width) / 2 : root.startPadding
        anchors.verticalCenter: parent.verticalCenter
        width: childrenRect.width
        height: childrenRect.height

        Icon {
            visible: root.hasActivity && root.activity.leading === "icon"
            name: root.activity?.icon ?? ""
            filled: true
            size: Tokens.iconSm
            color: root.activity?.iconColor ?? Colors.islandAccent
        }
        Rectangle {
            visible: root.hasActivity && root.activity.leading === "dot"
            width: Tokens.recordingDot
            height: Tokens.recordingDot
            radius: Tokens.pill(width)
            color: root.activity?.dotColor ?? Colors.error
        }
        ShapeImage {
            visible: root.hasActivity && root.activity.leading === "art"
            width: Tokens.islandArtSm
            height: Tokens.islandArtSm
            shape: "cookie6"
            source: visible ? Media.artUrl : ""
            color: Colors.tertiaryContainer
        }
    }

    // The other timers' count ("+1"), before the readout.
    Rectangle {
        id: badge
        readonly property bool shown: root.hasActivity && !root.compact && (root.activity.badge ?? "") !== "" && root.activity.trailing === "text"
        visible: shown
        anchors.right: readout.left
        anchors.rightMargin: Tokens.space1
        anchors.verticalCenter: parent.verticalCenter
        width: shown ? badgeText.implicitWidth + Tokens.space2 * 2 : 0
        height: badgeText.implicitHeight + Tokens.spaceHalf * 2
        radius: Tokens.pill(height)
        color: Colors.islandContainerHigh
        StyledText {
            id: badgeText
            anchors.centerIn: parent
            style: "labelSm"
            text: root.activity?.badge ?? ""
            color: Colors.on.island
        }
    }

    StyledText {
        id: readout
        anchors.right: parent.right
        anchors.rightMargin: root.endPadding
        anchors.verticalCenter: parent.verticalCenter
        // Leave room for the glyph on the left (and the badge).
        width: Math.min(implicitWidth, root.width - root.startPadding - lead.width - Tokens.space3 - root.endPadding - (badge.shown ? badge.width + Tokens.space1 : 0))
        horizontalAlignment: Text.AlignRight
        elide: Text.ElideRight
        visible: root.hasActivity && !root.compact && root.activity.trailing === "text"
        style: root.activity?.textMono ? "monoMd" : "labelMd"
        text: root.activity?.text ?? ""
        color: root.activity?.textColor ?? Colors.on.island
    }

    Loader {
        anchors.right: parent.right
        anchors.rightMargin: root.endPadding
        anchors.verticalCenter: parent.verticalCenter
        // Only run the visualizer while a waveform is showing.
        active: root.hasActivity && !root.compact && root.activity.trailing === "waveform" && root.visible
        sourceComponent: MiniWaveform {}
    }
}
