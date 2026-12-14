pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io

// A small copy of the wallpaper (Config.cacheDir/wallpaper-preview/), for the places that
// show it small: the overview's workspace cards and Settings' previews. A camera-sized
// wallpaper takes a few hundred milliseconds to decode, every time one of those opens; the
// copy takes a few. It's written once per wallpaper (again only when the picture is newer),
// and until it's ready `url` is the wallpaper itself.
Singleton {
    id: root

    readonly property string wallpaper: Config.wallpaper
    readonly property bool moving: Config.wallpaperMoving
    readonly property string file: wallpaper === "" ? "" : Config.cacheDir + "/wallpaper-preview/" + Qt.md5(wallpaper) + ".jpg"
    // A moving wallpaper's still frame, at full size (Config.wallpaperStill once it's written).
    readonly property string still: moving ? Config.cacheDir + "/wallpaper-still/" + Qt.md5(wallpaper) + ".png" : ""
    property string _ready: ""
    readonly property string url: wallpaper === "" ? "" : _ready === file ? "file://" + file : moving ? "" : "file://" + wallpaper

    // Everything from Config itself: inside this handler other bindings may still hold the
    // previous wallpaper's values.
    function _make() {
        const w = Config.wallpaper;
        if (w === "")
            return;
        const moving = Config.wallpaperMoving;
        const preview = Config.cacheDir + "/wallpaper-preview/" + Qt.md5(w) + ".jpg";
        const still = moving ? Config.cacheDir + "/wallpaper-still/" + Qt.md5(w) + ".png" : "";
        maker.running = false;
        maker.forFile = preview;
        maker.forStill = still;
        Config.wallpaperStill = "";
        // A moving one: its frame at one second (or its first), then the small copy from that.
        maker.command = ["sh", "-c", 'src="$1"; if [ -n "$3" ]; then mkdir -p "${3%/*}"; { [ "$3" -nt "$1" ] || ffmpeg -nostdin -v error -y -ss 1 -i "$1" -frames:v 1 "$3" || ffmpeg -nostdin -v error -y -i "$1" -frames:v 1 "$3"; } || exit 1; src="$3"; fi; mkdir -p "${2%/*}" && { [ "$2" -nt "$src" ] || ffmpeg -nostdin -v error -y -i "$src" -frames:v 1 -vf "scale=min(1280\\,iw):-2" -q:v 3 "$2"; }',
            "reef-wallpaper-preview", w, preview, still];
        maker.running = true;
    }
    onWallpaperChanged: _make()
    Component.onCompleted: _make()

    Process {
        id: maker
        property string forFile: ""
        property string forStill: ""
        onExited: code => {
            if (code === 0 && forFile === root.file) {
                root._ready = forFile;
                if (forStill !== "")
                    Config.wallpaperStill = forStill;
            }
        }
    }
}
