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
    readonly property string file: wallpaper === "" ? "" : Config.cacheDir + "/wallpaper-preview/" + Qt.md5(wallpaper) + ".jpg"
    property string _ready: ""
    readonly property string url: wallpaper === "" ? "" : _ready === file ? "file://" + file : "file://" + wallpaper

    onFileChanged: {
        if (file === "")
            return;
        maker.running = false;
        maker.forFile = file;
        maker.command = ["sh", "-c", 'mkdir -p "${2%/*}" && { [ "$2" -nt "$1" ] || ffmpeg -nostdin -v error -y -i "$1" -vf "scale=min(1280\\,iw):-2" -q:v 3 "$2"; }',
            "reef-wallpaper-preview", wallpaper, file];
        maker.running = true;
    }
    Component.onCompleted: fileChanged()

    Process {
        id: maker
        property string forFile: ""
        onExited: code => {
            if (code === 0 && forFile === root.file)
                root._ready = forFile;
        }
    }
}
