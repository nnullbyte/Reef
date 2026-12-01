import QtQuick
import Quickshell
import Quickshell.Wayland
import qs.theme
import qs.services
import qs.components

// The wallpaper, when Reef draws it (Settings → Look → "Draw the wallpaper"; on by
// default, off for another wallpaper program): Reef's own until one is chosen. A background-layer surface under everything,
// filling the whole screen; a new picture crossfades in with effects-slow.
PanelWindow {
    id: root

    required property ShellScreen modelData
    screen: modelData

    anchors {
        top: true
        bottom: true
        left: true
        right: true
    }
    exclusionMode: ExclusionMode.Ignore
    color: Colors.surface
    WlrLayershell.layer: WlrLayer.Background
    WlrLayershell.namespace: "reef-wallpaper"
    mask: Region {}

    readonly property string path: Config.wallpaper

    // Two images: the new one fades in over the old. The old one lets go of its picture
    // once it has faded out, so only one wallpaper stays in memory.
    property bool showA: true
    onPathChanged: {
        if (showA)
            b.file = path;
        else
            a.file = path;
        showA = !showA;
    }

    component Picture: Image {
        id: picture
        property string file: ""
        property bool shown: false
        anchors.fill: parent
        fillMode: Image.PreserveAspectCrop
        asynchronous: true
        // Decoded at its own size, and not before it has one (a sourceSize of 0 decodes
        // the picture at full size; the window starts out at a placeholder size).
        sourceSize.width: width
        sourceSize.height: height
        source: file !== "" && width > 0 && height > 0 ? "file://" + file : ""
        opacity: fade.value
        Spring {
            id: fade
            spec: Motion.effectsSlow
            target: picture.shown && picture.status === Image.Ready ? 1 : 0
            onRunningChanged: if (!running && !picture.shown) picture.file = ""
        }
    }

    Picture {
        id: a
        shown: root.showA
        Component.onCompleted: file = root.path
    }
    Picture {
        id: b
        shown: !root.showA
    }
}
