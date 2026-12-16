import QtQuick
import Quickshell.Widgets
import qs.theme
import qs.services
import qs.components

// Dive's Clips card: the latest screenshots and recordings as a strip; the chosen one can be
// copied, trimmed (videos: a range, saved as a copy) or moved to the trash.
Column {
    id: root
    property bool live: false
    width: parent?.width ?? 0
    spacing: Tokens.space3

    onLiveChanged: live ? Clips.hold() : Clips.release()
    Component.onDestruction: if (live) Clips.release()

    property int current: 0
    readonly property var item: Clips.items[current] ?? null
    property bool trimming: false
    property real from: 0
    property real to: 1
    onItemChanged: {
        trimming = false;
        from = 0;
        to = 1;
    }

    StyledText {
        visible: Clips.items.length === 0
        style: "bodySm"
        color: Colors.on.surfaceVariant
        text: I18n.tr("No screenshots or recordings yet")
    }

    ListView {
        visible: Clips.items.length > 0
        width: parent.width
        height: Tokens.diveClipHeight
        orientation: ListView.Horizontal
        spacing: Tokens.space2
        clip: true
        boundsBehavior: Flickable.StopAtBounds
        model: Clips.items
        delegate: ClippingRectangle {
            id: clip
            required property var modelData
            required property int index
            readonly property bool chosen: index === root.current
            width: Tokens.diveClipWidth
            height: Tokens.diveClipHeight
            radius: Tokens.radiusMd
            color: Colors.surfaceContainerHigh
            border.width: chosen || activeFocus ? 2 : 0
            border.color: Colors.primary
            activeFocusOnTab: true
            Accessible.role: Accessible.Button
            Accessible.name: (modelData.video ? I18n.tr("Recording ") : I18n.tr("Screenshot ")) + modelData.name
            Accessible.selected: chosen
            Keys.onReturnPressed: root.current = index
            Keys.onSpacePressed: root.current = index
            Image {
                anchors.fill: parent
                source: clip.modelData.thumb ? "file://" + clip.modelData.thumb : ""
                fillMode: Image.PreserveAspectCrop
                sourceSize.width: width * 2
                asynchronous: true
            }
            Icon {
                anchors.left: parent.left
                anchors.bottom: parent.bottom
                anchors.margins: Tokens.space1
                visible: clip.modelData.video
                name: "movie"
                size: Tokens.iconSm
                filled: true
                color: Colors.crosshairWhite
            }
            MouseArea {
                anchors.fill: parent
                cursorShape: Qt.PointingHandCursor
                onClicked: root.current = clip.index
            }
        }
    }

    StyledText {
        visible: !!root.item
        width: parent.width
        elide: Text.ElideMiddle
        style: "bodySm"
        color: Colors.on.surfaceVariant
        text: root.item?.name ?? ""
    }

    // Trim: the range to keep, then Save.
    Column {
        visible: root.trimming
        width: parent.width
        spacing: Tokens.space2
        RangeBar {
            width: parent.width
            label: I18n.tr("Keep")
            from: root.from
            to: root.to
            onMoved: (a, b) => {
                root.from = a;
                root.to = b;
            }
        }
        StyledText {
            style: "monoSm"
            color: Colors.on.surfaceVariant
            text: Clips.duration > 0 ? Countdown.format(root.from * Clips.duration) + " – " + Countdown.format(root.to * Clips.duration) : I18n.tr("Reading the clip…")
        }
    }

    Row {
        visible: !!root.item
        spacing: Tokens.space2
        ToneButton {
            visible: !root.trimming
            icon: "content_copy"
            text: I18n.tr("Copy")
            onClicked: Clips.copy(root.item)
        }
        ToneButton {
            visible: !root.trimming && (root.item?.video ?? false)
            icon: "content_cut"
            text: I18n.tr("Trim")
            onClicked: {
                Clips.probe(root.item);
                root.trimming = true;
            }
        }
        ToneButton {
            visible: root.trimming
            icon: "check"
            text: Clips.trimming ? I18n.tr("Saving…") : I18n.tr("Save a copy")
            tone: "primary"
            enabled: Clips.duration > 0 && !Clips.trimming
            onClicked: {
                Clips.trim(root.item, root.from * Clips.duration, root.to * Clips.duration);
                root.trimming = false;
            }
        }
        ToneButton {
            visible: root.trimming
            text: I18n.tr("Cancel")
            onClicked: root.trimming = false
        }
        ToneButton {
            visible: !root.trimming
            icon: "delete"
            label: I18n.tr("Move %1 to the trash", root.item?.name ?? "")
            onClicked: Clips.trash(root.item)
        }
    }
}
