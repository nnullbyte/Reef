pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io

// Choosing files (Settings → Look's wallpaper and logo, the photo widget, Coral's
// attachments): the desktop portal's file chooser, which is Nautilus's picker with
// xdg-desktop-portal-gnome (Reef's portals config prefers it; GTK's otherwise). It's a
// small floating window, centered by hypr/reef.lua, themed like every libadwaita app
// (AppTheme). scripts/pick-file.py asks the portal and prints the chosen paths.
//
//   FilePicker.open({ title: "Choose a wallpaper", images: true }, paths => …)
//   options: title, images (only pictures), multiple, directory, folder (where it starts)
//
// One at a time: asking again while one is open closes that one (it may be hidden behind a
// window) and opens a new one.
Singleton {
    id: root

    readonly property bool busy: picker.running

    function open(options, done) {
        const o = options ?? {};
        const cmd = ["python3", Quickshell.shellPath("scripts/pick-file.py"), "--title", o.title ?? I18n.tr("Choose a file")];
        if (o.images)
            cmd.push("--images");
        else if (o.wallpapers)
            cmd.push("--wallpapers");
        if (o.multiple)
            cmd.push("--multiple");
        if (o.directory)
            cmd.push("--directory");
        if (o.folder)
            cmd.push("--folder", o.folder);
        if (picker.running) {
            _pending = { cmd: cmd, done: done ?? null };
            picker.running = false;
            return;
        }
        _start(cmd, done ?? null);
    }
    property var _pending: null
    function _start(cmd, done) {
        picker.done = done;
        picker.command = cmd;
        picker.running = true;
    }

    Process {
        id: picker
        property var done: null
        // Cancelling prints nothing, so only a choice reaches `done`.
        stdout: StdioCollector {
            onStreamFinished: {
                const fn = picker.done;
                picker.done = null;
                const paths = text.split("\n").filter(p => p !== "");
                if (paths.length > 0 && fn)
                    fn(paths);
            }
        }
        stderr: StdioCollector {
            onStreamFinished: if (text.trim() !== "") console.warn("FilePicker:", text.trim())
        }
        onExited: {
            if (!root._pending)
                return;
            const next = root._pending;
            root._pending = null;
            root._start(next.cmd, next.done);
        }
    }
}
