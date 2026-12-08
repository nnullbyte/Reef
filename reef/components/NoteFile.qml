import QtQuick
import Quickshell
import Quickshell.Io

// One note on disk (SURFACES.md → Notes → Autosave), for the Notes editor and the note
// home widget: it loads the file, saves it atomically (a temporary file beside it, renamed
// over it) and watches it. A change from outside that differs from what Reef last read or
// wrote comes as outsideChange(text); the owner decides (load it, or ask).
//
//   NoteFile { id: file; path: Notes.abs(rel); onOpened: edit.text = text; onOutsideChange: t => … }
//   file.write(newText)
QtObject {
    id: root

    property string path: ""
    // What's on disk, as Reef last read or wrote it.
    property string text: ""
    property bool ready: false
    property bool saving: false
    property bool failed: false
    property real savedAt: 0

    signal opened
    signal outsideChange(string text)
    // A write finished (safe to rename or move the file now).
    signal written

    function write(t) {
        if (path === "")
            return;
        text = t;
        saving = true;
        failed = false;
        view.setText(t);
    }
    // Written before going on (the editor closing): waits for the write to finish.
    function flush(t) {
        write(t);
        view.waitForJob();
    }
    // Keep mine: the other version goes to the trash (from Reef's cache, so nothing is added
    // to the notes folder and nothing is lost), then mine is written.
    function keepMine(mine, theirs) {
        const cache = (Quickshell.env("XDG_CACHE_HOME") || Quickshell.env("HOME") + "/.cache") + "/reef/notes";
        const name = path.split("/").pop().replace(/\.md$/i, "") + " (changed outside Reef).md";
        Quickshell.execDetached(["sh", "-c", 'mkdir -p "$1" && printf "%s" "$3" > "$1/$2" && gio trash "$1/$2"', "sh", cache, name, theirs]);
        write(mine);
    }

    onPathChanged: {
        ready = false;
        text = "";
        failed = false;
    }

    property FileView _view: FileView {
        id: view
        path: root.path
        watchChanges: true
        atomicWrites: true
        printErrors: false
        onFileChanged: reload()
        onLoaded: {
            const t = text();
            if (!root.ready) {
                root.text = t;
                root.ready = true;
                root.opened();
            } else if (t !== root.text) {
                root.outsideChange(t);
            }
        }
        // A note that isn't there yet (or was removed): empty.
        onLoadFailed: {
            if (!root.ready) {
                root.text = "";
                root.ready = true;
                root.opened();
            }
        }
        onSaved: {
            root.saving = false;
            root.savedAt = Date.now();
            root.written();
        }
        onSaveFailed: {
            root.saving = false;
            root.failed = true;
        }
    }
}
