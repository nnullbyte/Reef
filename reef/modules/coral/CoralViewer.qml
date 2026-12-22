import QtQuick
import Quickshell
import Quickshell.Wayland
import qs.theme
import qs.services
import qs.components

// Pictures fullscreen (the Coral app's Images page, and the ones made in a chat): over everything on
// the app's monitor, on black, the picture as large as it fits. The wheel or a pinch zooms where the
// pointer is, and a zoomed picture is dragged; Left and Right (or the round buttons at the sides) go
// through them; at the bottom, Set as wallpaper, Open in Photos and Move to trash. Escape, a click
// beside the picture or the close button leaves.
PanelWindow {
    id: root

    property var paths: []
    property int at: 0
    signal leave

    readonly property string path: paths[at] ?? ""
    function go(by) {
        if (paths.length < 2)
            return;
        at = (at + by + paths.length) % paths.length;
    }
    onPathChanged: {
        zoom = 1;
        picture.x = 0;
        picture.y = 0;
        enter.restartFrom(0);
    }
    property real zoom: 1
    function zoomAt(factor, px, py) {
        const next = Math.max(1, Math.min(8, zoom * factor));
        // What's under the pointer stays there.
        picture.x = next === 1 ? 0 : px - (px - picture.x) * next / zoom;
        picture.y = next === 1 ? 0 : py - (py - picture.y) * next / zoom;
        zoom = next;
    }

    anchors {
        top: true
        bottom: true
        left: true
        right: true
    }
    exclusionMode: ExclusionMode.Ignore
    WlrLayershell.layer: WlrLayer.Overlay
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.Exclusive
    WlrLayershell.namespace: "reef-coral-viewer"
    color: "transparent"

    Spring {
        id: fade
        spec: Motion.effectsDefault
        target: 1
        Component.onCompleted: restartFrom(0)
    }
    Spring {
        id: enter
        spec: Motion.spatialDefault
        target: 1
    }

    component RoundButton: CoralToolButton {
        size: Tokens.coralViewerButton
        iconSize: Tokens.iconMd
        color: Colors.on.island
        fill: Colors.islandContainer
    }

    Rectangle {
        id: back
        anchors.fill: parent
        color: Colors.island
        opacity: fade.value
        focus: true
        Accessible.role: Accessible.Dialog
        Accessible.name: I18n.tr("Picture %1 of %2: %3", root.at + 1, root.paths.length, root.path.split("/").pop())
        Keys.onPressed: event => {
            event.accepted = true;
            switch (event.key) {
            case Qt.Key_Escape: root.leave(); break;
            case Qt.Key_Left: root.go(-1); break;
            case Qt.Key_Right: root.go(1); break;
            case Qt.Key_Plus: case Qt.Key_Equal: root.zoomAt(1.25, width / 2, height / 2); break;
            case Qt.Key_Minus: root.zoomAt(0.8, width / 2, height / 2); break;
            case Qt.Key_0: root.zoomAt(0, 0, 0); break;
            default: event.accepted = false;
            }
        }
        MouseArea {
            anchors.fill: parent
            onClicked: root.leave()
            onWheel: wheel => root.zoomAt(wheel.angleDelta.y > 0 ? 1.15 : 1 / 1.15, wheel.x, wheel.y)
        }

        Item {
            id: picture
            width: parent.width
            height: parent.height
            transformOrigin: Item.TopLeft
            scale: root.zoom
            Image {
                id: image
                anchors.fill: parent
                anchors.margins: Tokens.space8
                source: root.path !== "" ? "file://" + root.path : ""
                fillMode: Image.PreserveAspectFit
                asynchronous: true
                opacity: Math.min(1, enter.value)
                scale: 0.96 + 0.04 * enter.value
            }
            // Only the picture itself: beside it, a click leaves.
            MouseArea {
                anchors.centerIn: image
                width: image.paintedWidth
                height: image.paintedHeight
                cursorShape: root.zoom > 1 ? (pressed ? Qt.ClosedHandCursor : Qt.OpenHandCursor) : Qt.ArrowCursor
                drag.target: root.zoom > 1 ? picture : null
                onDoubleClicked: mouse => {
                    const p = mapToItem(back, mouse.x, mouse.y);
                    root.zoomAt(root.zoom > 1 ? 0 : 2.5, p.x, p.y);
                }
                onWheel: wheel => {
                    const p = mapToItem(back, wheel.x, wheel.y);
                    root.zoomAt(wheel.angleDelta.y > 0 ? 1.15 : 1 / 1.15, p.x, p.y);
                }
            }
        }
        PinchHandler {
            target: null
            property real was: 1
            onActiveChanged: was = 1
            onActiveScaleChanged: {
                root.zoomAt(activeScale / was, centroid.position.x, centroid.position.y);
                was = activeScale;
            }
        }

        RoundButton {
            anchors.left: parent.left
            anchors.leftMargin: Tokens.space6
            anchors.verticalCenter: parent.verticalCenter
            visible: root.paths.length > 1
            icon: "chevron_left"
            label: I18n.tr("The picture before")
            onClicked: root.go(-1)
        }
        RoundButton {
            anchors.right: parent.right
            anchors.rightMargin: Tokens.space6
            anchors.verticalCenter: parent.verticalCenter
            visible: root.paths.length > 1
            icon: "chevron_right"
            label: I18n.tr("The next picture")
            onClicked: root.go(1)
        }
        RoundButton {
            anchors.right: parent.right
            anchors.top: parent.top
            anchors.margins: Tokens.space6
            icon: "close"
            label: I18n.tr("Close")
            onClicked: root.leave()
        }
        Row {
            anchors.horizontalCenter: parent.horizontalCenter
            anchors.bottom: parent.bottom
            anchors.bottomMargin: Tokens.space6
            spacing: Tokens.space2
            RoundButton {
                icon: "wallpaper"
                label: I18n.tr("Set as wallpaper")
                onClicked: Photos.setWallpaper(root.path)
            }
            RoundButton {
                icon: "photo_library"
                label: I18n.tr("Open in Photos")
                onClicked: {
                    Photos.open(root.path);
                    root.leave();
                }
            }
            RoundButton {
                icon: "delete"
                label: I18n.tr("Move to trash")
                onClicked: {
                    const gone = root.path;
                    CoralImages.trash(gone);
                    const left = root.paths.filter(p => p !== gone);
                    if (left.length === 0)
                        return root.leave();
                    root.paths = left;
                    root.at = Math.min(root.at, left.length - 1);
                }
            }
        }
    }
}
