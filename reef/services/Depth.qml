pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io

// The wallpaper's subject, cut out (scripts/depth.py: ISNet on the CPU, a few seconds once
// per wallpaper), so a clock widget with "Behind the subject" sits between the wallpaper and
// it (SURFACES.md → Home → Clock). Nothing runs until a clock asks (users > 0); the cutout
// is cached per picture in Config.cacheDir/depth/ and made again only when the picture is
// newer. `available` is false until the model is installed (reef depth install).
//
//   Depth.users++ / --     a clock that wants it
//   Depth.cutout           the PNG with only the subject ("" until ready)
Singleton {
    id: root

    property int users: 0
    property bool available: false
    property bool _checked: false
    readonly property string image: Config.wallpaperImage
    readonly property string file: image === "" ? "" : Config.cacheDir + "/depth/" + Qt.md5(image) + ".png"
    property string cutout: ""
    readonly property bool working: maker.running

    function _make() {
        if (users <= 0 || file === "")
            return;
        if (!_checked) {
            check.running = true;
            return;
        }
        if (!available || cutout === file)
            return;
        maker.running = false;
        maker.forFile = file;
        maker.command = ["sh", "-c", '[ "$3" -nt "$2" ] || python3 "$1" cutout "$2" "$3"', "reef-depth", Quickshell.shellPath("scripts/depth.py"), image, file];
        maker.running = true;
    }
    onUsersChanged: _make()
    onFileChanged: {
        cutout = "";
        _make();
    }

    Process {
        id: check
        command: ["python3", Quickshell.shellPath("scripts/depth.py"), "status"]
        stdout: StdioCollector {
            onStreamFinished: {
                root.available = text.trim() === "ready";
                root._checked = true;
                if (!root.available)
                    console.info("Depth: the subject model isn't installed (reef depth install)");
                root._make();
            }
        }
    }
    Process {
        id: maker
        property string forFile: ""
        stderr: StdioCollector {
            onStreamFinished: if (text.trim() !== "") console.warn("Depth:", text.trim())
        }
        onExited: code => {
            if (code === 0 && forFile === root.file)
                root.cutout = forFile;
        }
    }
}
