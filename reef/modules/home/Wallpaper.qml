import QtQuick
import QtMultimedia
import Quickshell
import Quickshell.Wayland
import Quickshell.Hyprland
import qs.theme
import qs.services
import qs.components

// The wallpaper, when Reef draws it (Settings → Look → "Draw the wallpaper"; on by
// default, off for another wallpaper program): Reef's own until one is chosen. A background-layer surface under everything,
// filling the whole screen; a new picture crossfades in with effects-slow.
// A moving wallpaper (Config.wallpaperMoving: a video, muted and looping, or a GIF) plays
// over its still frame (Config.wallpaperImage); it stops (and is unloaded, back to the still) while
// the lock is up, in Performance mode, and per look.motionPause: while windows are open on
// this monitor (windows), only under a fullscreen window (fullscreen), or never.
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

    readonly property string path: Config.wallpaperMoving ? Config.wallpaperImage : Config.wallpaper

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

    // ── a moving wallpaper ──
    readonly property var workspace: Hyprland.monitors.values.find(m => m.name === (modelData?.name ?? ""))?.activeWorkspace ?? null
    readonly property bool covered: {
        const pause = Config.options.look.motionPause;
        if (pause === "never")
            return false;
        if (pause === "fullscreen")
            return workspace?.hasFullscreen ?? false;
        return (workspace?.toplevels?.values?.length ?? 0) > 0;
    }
    readonly property bool moving: Config.wallpaperMoving && !Lock.locked && !Performance.active && !covered
    readonly property bool isGif: /\.gif$/i.test(Config.wallpaper)

    // Built only while it plays: a paused video's decoder holds ~150 MB, and the still is
    // already underneath (it fades back in from the still when it plays again).
    Loader {
        anchors.fill: parent
        active: Config.wallpaperMoving && !root.isGif && root.moving
        sourceComponent: Video {
            id: video
            source: "file://" + Config.wallpaper
            fillMode: VideoOutput.PreserveAspectCrop
            loops: MediaPlayer.Infinite
            muted: true
            opacity: fade.value
            Spring {
                id: fade
                spec: Motion.effectsSlow
                target: video.position > 0 ? 1 : 0
            }
            Component.onCompleted: play()
            onSourceChanged: play()     // another moving wallpaper: a new source stops the player
            onErrorOccurred: (error, message) => console.warn("Wallpaper: can't play", Config.wallpaper, message)
        }
    }
    Loader {
        anchors.fill: parent
        active: Config.wallpaperMoving && root.isGif
        sourceComponent: AnimatedImage {
            source: "file://" + Config.wallpaper
            fillMode: Image.PreserveAspectCrop
            asynchronous: true
            cache: false
            playing: root.moving
        }
    }
}
