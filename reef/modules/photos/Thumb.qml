import QtQuick
import Quickshell
import Quickshell.Widgets
import qs.theme
import qs.services
import qs.components

// A thumbnail in the Photos grid (apps/Photos): radius-md, the picture cropped to its cell.
// The thumbnail is asked for when the cell is made (the grid only makes what's near the
// screen) and shows when it's ready. A recording has its length on a dark pill. While
// selecting, a circle at the top left (filled primary with a check when picked; the
// picked cell shrinks a little inside a primary ring). Click opens it (or picks it while
// selecting); Ctrl+click or a long press picks it; dragging it (with the others picked)
// onto an album moves them there.
Item {
    id: root

    required property var file
    signal opened(Item from)

    readonly property bool picked: Photos.selected.includes(file.path)
    property bool ready: file.hasThumb
    property bool failed: false
    property int version: 0

    activeFocusOnTab: true
    Accessible.role: Accessible.Button
    Accessible.name: file.name + ", " + Qt.formatDateTime(new Date(file.date), "d MMMM yyyy, hh:mm")
        + (file.kind === "video" ? ", " + I18n.tr("recording, %1", Photos.length(file.duration)) : "") + (picked ? ", " + I18n.tr("selected") : "")
    Accessible.selected: picked
    Keys.onReturnPressed: Photos.selecting ? Photos.toggle(file.path) : opened(root)
    Keys.onSpacePressed: Photos.toggle(file.path)

    Component.onCompleted: if (!ready) Photos.requestThumb(file.path)
    Connections {
        target: Photos
        function onThumbFailed(path) {
            if (path === root.file.path)
                root.failed = true;
        }
        function onThumbReady(path, thumb) {
            if (path === root.file.path) {
                root.ready = true;
                root.version++;
            }
        }
    }

    Spring {
        id: inset
        spec: Motion.spatialFast
        target: root.picked ? Tokens.space1 + Tokens.spaceHalf : 0
    }

    ClippingRectangle {
        id: frame
        anchors.fill: parent
        anchors.margins: inset.value
        radius: Tokens.radiusMd
        color: Colors.surfaceContainerHigh
        border.width: root.picked || root.activeFocus ? 2 : 0
        border.color: Colors.primary

        Image {
            anchors.fill: parent
            source: root.ready ? "file://" + root.file.thumb + "?" + root.version
                : root.failed && root.file.kind === "image" ? "file://" + root.file.path : ""
            sourceSize: Qt.size(256, 256)
            fillMode: Image.PreserveAspectCrop
            asynchronous: true
            cache: false
            opacity: status === Image.Ready ? 1 : 0
            Behavior on opacity {
                MotionAnimation {
                    spec: Motion.effectsDefault
                }
            }
        }
        Rectangle {
            anchors.fill: parent
            color: Colors.on.surface
            opacity: mouse.pressed ? Tokens.statePressedOpacity : mouse.containsMouse ? Tokens.stateHoverOpacity : 0
        }

        // A recording's length
        Rectangle {
            visible: root.file.kind === "video"
            anchors.right: parent.right
            anchors.bottom: parent.bottom
            anchors.margins: Tokens.space2
            height: Tokens.photosBadge
            width: lenRow.implicitWidth + Tokens.space2 * 2
            radius: Tokens.pill(height)
            color: Qt.alpha(Colors.island, 0.7)
            Row {
                id: lenRow
                anchors.centerIn: parent
                spacing: Tokens.spaceHalf
                Icon {
                    anchors.verticalCenter: parent.verticalCenter
                    name: "play_arrow"
                    filled: true
                    size: Tokens.iconXs
                    color: Colors.on.island
                }
                StyledText {
                    anchors.verticalCenter: parent.verticalCenter
                    style: "labelMd"
                    weight: 600
                    color: Colors.on.island
                    text: Photos.length(root.file.duration)
                }
            }
        }
    }

    // The selection circle
    Rectangle {
        visible: Photos.selecting || mouse.containsMouse
        x: Tokens.space2 + inset.value
        y: Tokens.space2 + inset.value
        width: Tokens.photosPick
        height: width
        radius: Tokens.pill(width)
        color: root.picked ? Colors.primary : Qt.alpha(Colors.island, 0.25)
        border.width: root.picked ? 0 : 2
        border.color: Colors.on.island
        Icon {
            anchors.centerIn: parent
            visible: root.picked
            name: "check"
            size: Tokens.iconXs
            color: Colors.on.primary
        }
        MouseArea {
            anchors.fill: parent
            cursorShape: Qt.PointingHandCursor
            Accessible.role: Accessible.CheckBox
            Accessible.name: I18n.tr("Select %1", root.file.name)
            Accessible.checked: root.picked
            onClicked: Photos.toggle(root.file.path)
        }
    }

    // Dragged onto an album: a real drag (text/uri-list), so other apps take it too.
    Item {
        id: dragProxy
        readonly property var paths: root.picked ? Photos.selected : [root.file.path]
        Drag.active: mouse.drag.active
        Drag.dragType: Drag.Automatic
        Drag.supportedActions: Qt.MoveAction | Qt.CopyAction
        Drag.proposedAction: Qt.MoveAction
        Drag.mimeData: ({ "text/uri-list": paths.map(p => "file://" + encodeURI(p)).join("\r\n"), "application/x-reef-photos": "1" })
        Drag.imageSource: root.ready ? "file://" + root.file.thumb : ""
        Drag.keys: ["application/x-reef-photos"]
        Drag.source: root
    }

    MouseArea {
        id: mouse
        anchors.fill: parent
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        pressAndHoldInterval: 500
        drag.target: dragProxy
        drag.threshold: Tokens.space2
        property bool held: false
        onPressed: held = false
        onPressAndHold: {
            held = true;
            Photos.toggle(root.file.path);
        }
        onClicked: mouse => {
            if (held)
                return;
            if (Photos.selecting || (mouse.modifiers & Qt.ControlModifier))
                Photos.toggle(root.file.path);
            else
                root.opened(root);
        }
        onReleased: dragProxy.x = dragProxy.y = 0
    }
}
