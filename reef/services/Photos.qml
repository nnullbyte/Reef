pragma Singleton
import QtQuick
import Quickshell
import qs.theme
import Quickshell.Io

// Photos (SURFACES.md → Photos): your pictures and recordings, by date. The library is
// the root folders you choose (photos.roots; ~/Pictures and ~/Videos by default) plus
// Reef's screenshot and recording folders, nothing else: no database beyond a metadata
// cache and the freedesktop thumbnail cache (~/.cache/thumbnails, shared with other apps).
// Albums are the folders themselves: making, renaming and moving into one changes the
// real files (never over an existing one; " (2)" on a clash), and every move and rename
// can be undone (a toast, or Ctrl+Z in the app). Trash is `gio trash`.
//
// Nothing runs while the app is closed: scripts/photos.py indexes when it opens (and
// again when a folder changes, watched with inotify while it's open), and makes
// thumbnails only for what the grid asks for (what's near the screen).
Singleton {
    id: root

    readonly property var options: Config.options.photos
    readonly property string home: Quickshell.env("HOME")
    readonly property string script: Quickshell.shellPath("scripts/photos.py")
    readonly property var roots: Array.from(options.roots).map(r => r.replace(/^~(?=\/|$)/, home))
    readonly property string screenshots: Screenshot.folder
    readonly property string recordings: Recording.folder
    // Everything indexed: the roots, and the screenshot and recording folders unless
    // they're already inside one.
    readonly property var folders: {
        const extra = [screenshots, recordings].filter(f => !roots.some(r => f === r || f.startsWith(r + "/")));
        return roots.concat(extra);
    }

    // ── the app ──
    property bool appOpen: false
    property string view: "all"                 // all | screenshots | recordings | album
    property string album: ""                   // the album's folder, in the album view
    property string query: ""
    property string openPath: ""                // a file to show in the viewer once indexed
    signal viewRequested(string path)           // the app opens the viewer on it
    function open(target) {
        const t = (target ?? "").replace(/^~(?=\/|$)/, home).replace(/\/+$/, "");
        if (t !== "" && /\.[A-Za-z0-9]+$/.test(t) && !folders.includes(t)) {
            album = t.slice(0, t.lastIndexOf("/"));
            view = "album";
            openPath = t;
        } else if (t !== "") {
            album = t;
            view = folders.includes(t) && t === screenshots ? "screenshots" : t === recordings ? "recordings" : "album";
        }
        appOpen = true;
        refresh();
        if (openPath !== "" && files.length > 0)
            Qt.callLater(_showPending);
    }
    function close() {
        appOpen = false;
        selecting = false;
        selected = [];
        openPath = "";
        release.restart();
    }
    // The library is let go a while after the app closes (the index script's cache makes
    // the next open quick), so a closed Photos holds no list of every picture.
    Timer {
        id: release
        interval: Tokens.appReleaseDelay
        onTriggered: {
            if (root.appOpen)
                return;
            indexer.running = false;
            root.files = [];
            root.tree = [];
            root.loaded = false;
            gc();
        }
    }
    function _showPending() {
        if (openPath !== "" && files.some(f => f.path === openPath)) {
            viewRequested(openPath);
            openPath = "";
        }
    }

    // ── the library ──
    property var files: []                      // [{ path, dir, name, kind, size, mtime, date, w, h, camera, duration, thumb, hasThumb }]
    property var tree: []                       // [{ path, name, count, cover, coverThumb, children }]
    property bool loading: false
    property bool loaded: false
    function refresh() {
        if (!appOpen)
            return;
        loading = true;
        indexer.running = false;
        indexer.command = ["python3", script, "index"].concat(options.videos ? ["--videos"] : []).concat(folders);
        indexer.running = true;
    }
    Process {
        id: indexer
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    const j = JSON.parse(text);
                    root.files = j.files.sort((a, b) => b.date - a.date);
                    root.tree = j.folders;
                    root.loaded = true;
                    root._showPending();
                } catch (e) {
                    console.warn("Photos: couldn't read the library:", e);
                }
                root.loading = false;
            }
        }
    }
    onFoldersChanged: refresh()
    Connections {
        target: root.options
        function onVideosChanged() { root.refresh(); }
    }
    // Outside changes while open.
    Process {
        running: root.appOpen
        command: ["python3", root.script, "watch"].concat(root.folders)
        stdinEnabled: true
        stdout: SplitParser {
            onRead: line => {
                if (line === "changed")
                    root.refresh();
            }
        }
    }

    function inFolder(f, dir) {
        return f.path.startsWith(dir + "/");
    }
    readonly property var shown: {
        let list = files;
        if (view === "screenshots")
            list = list.filter(f => inFolder(f, screenshots));
        else if (view === "recordings")
            list = list.filter(f => inFolder(f, recordings));
        else if (view === "album")
            list = list.filter(f => f.dir === album);
        const q = query.trim().toLowerCase();
        if (q !== "")
            list = list.filter(f => (f.name + " " + I18n.date(new Date(f.date), "dddd d MMMM yyyy MMM")).toLowerCase().includes(q));
        return list;
    }
    function count(dir) {
        return files.filter(f => inFolder(f, dir)).length;
    }
    // The albums for the sidebar: the roots' subfolders (a root itself when it holds files
    // directly), depth-first, with the open ones' children after them.
    property var expanded: []
    function toggleExpanded(path) {
        expanded = expanded.includes(path) ? expanded.filter(p => p !== path) : expanded.concat([path]);
    }
    readonly property var albums: {
        const out = [];
        const row = (n, depth) => ({ path: n.path, name: n.name, count: n.count, cover: n.coverThumb ?? "", coverPath: n.cover ?? "",
            depth: depth, hasChildren: n.children.length > 0, open: expanded.includes(n.path) });
        const walk = (n, depth) => {
            if (n.path === screenshots || n.path === recordings)
                return;             // they have their own rows
            out.push(row(n, depth));
            if (expanded.includes(n.path))
                for (const c of n.children)
                    walk(c, depth + 1);
        };
        for (const r of tree) {
            if (!roots.includes(r.path))
                continue;           // a screenshot or recording folder outside the roots
            if (r.count > 0)
                out.push(Object.assign(row(r, 0), { hasChildren: false }));   // pictures loose in a root
            for (const c of r.children)
                walk(c, 0);
        }
        return out;
    }
    // Every album, flat (Move to album…).
    readonly property var allAlbums: {
        const out = [];
        const walk = n => {
            out.push({ path: n.path, name: n.path.replace(home, "~") });
            n.children.forEach(walk);
        };
        tree.forEach(walk);
        return out;
    }
    readonly property string title: view === "screenshots" ? I18n.tr("Screenshots") : view === "recordings" ? I18n.tr("Recordings")
        : view === "album" ? album.split("/").pop() : I18n.tr("All photos")

    // ── thumbnails ──
    // The grid asks for each thumbnail it shows; the worker makes them in the background.
    signal thumbReady(string path, string thumb)
    // No thumbnail could be made (a format ffmpeg doesn't read: SVG, PSD, XCF…): the grid then
    // draws the picture itself, small, through Qt's readers.
    signal thumbFailed(string path)
    property var coversReady: []                // album covers whose thumbnail was just made
    property var _asked: ({})
    function requestThumb(path) {
        if (_asked[path] || !thumbs.running)
            return;
        _asked[path] = true;
        thumbs.write(path + "\n");
    }
    Process {
        id: thumbs
        running: root.appOpen
        command: ["python3", root.script, "thumbs", "large"]
        stdinEnabled: true
        stdout: SplitParser {
            onRead: line => {
                const p = line.split("\t");
                if (p[0] === "done") {
                    root.thumbReady(p[1], p[2]);
                    if (root.albums.some(a => a.coverPath === p[1]))
                        root.coversReady = root.coversReady.concat([p[1]]);
                    const f = root.files.find(x => x.path === p[1]);
                    if (f)
                        f.hasThumb = true;
                } else if (p[0] === "fail") {
                    root.thumbFailed(p[1]);
                }
            }
        }
        onRunningChanged: if (!running) root._asked = {}
    }

    // ── selecting ──
    property bool selecting: false
    property var selected: []
    function toggle(path) {
        selecting = true;
        selected = selected.includes(path) ? selected.filter(p => p !== path) : selected.concat([path]);
    }
    function clearSelection() {
        selecting = false;
        selected = [];
    }

    // ── changes ──
    // One helper at a time: { args, done(stdout, code) }.
    property var _jobs: []
    function _run(args, done) {
        _jobs = _jobs.concat([{ args: args, done: done }]);
        if (!job.running)
            _next();
    }
    function _next() {
        if (_jobs.length === 0)
            return;
        const j = _jobs[0];
        _jobs = _jobs.slice(1);
        job.current = j;
        job.command = ["python3", script].concat(j.args);
        job.running = true;
    }
    Process {
        id: job
        property var current: null
        stdout: StdioCollector {
            id: jobOut
        }
        stderr: StdioCollector {
            id: jobErr
        }
        onExited: code => {
            if (jobErr.text.trim() !== "")
                console.warn("Photos:", jobErr.text.trim());
            const done = current?.done;
            current = null;
            if (done)
                done(jobOut.text, code);
            root._next();
        }
    }

    property var undoStack: []                  // [{ text, pairs }]: moves and renames, newest last
    function _moved(pairs, text) {
        if (pairs.length === 0)
            return;
        undoStack = undoStack.concat([{ text: text, pairs: pairs }]).slice(-20);
        Toasts.show({ text: text, icon: "drive_file_move", action: I18n.tr("Undo"), onAction: () => root.undo() });
        if (view === "album" && pairs.some(p => p[0] === album))
            album = pairs.find(p => p[0] === album)[1];
        refresh();
    }
    function move(paths, dest) {
        if (paths.length === 0)
            return;
        _run(["move", dest].concat(paths), out => {
            let pairs = [];
            try {
                pairs = JSON.parse(out);
            } catch (e) {}
            clearSelection();
            _moved(pairs, `${pairs.length} moved to ${dest.split("/").pop()}`);
        });
    }
    function undo() {
        const last = undoStack[undoStack.length - 1];
        if (!last)
            return;
        undoStack = undoStack.slice(0, -1);
        _run(["unmove", JSON.stringify(last.pairs)], () => {
            if (view === "album" && last.pairs.some(p => p[1] === album))
                album = last.pairs.find(p => p[1] === album)[0];
            Toasts.show({ text: I18n.tr("Undone"), icon: "undo" });
            refresh();
        });
    }
    // In the album open now (or the first root).
    function newAlbum(name) {
        const parent = view === "album" && album !== "" ? album : roots[0] ?? (home + "/Pictures");
        _run(["mkdir", parent, name], (out, code) => {
            if (code !== 0)
                return;
            const p = out.trim();
            if (!expanded.includes(parent))
                expanded = expanded.concat([parent]);
            view = "album";
            album = p;
            refresh();
        });
    }
    function renameAlbum(path, name) {
        _run(["rename", path, name], (out, code) => {
            let pairs = [];
            try {
                pairs = JSON.parse(out);
            } catch (e) {}
            _moved(pairs, I18n.tr("Renamed to %1", name));
        });
    }
    function trash(paths) {
        if (paths.length === 0)
            return;
        Quickshell.execDetached(["gio", "trash", "--"].concat(paths));
        files = files.filter(f => !paths.includes(f.path));
        clearSelection();
        Toasts.show({ text: paths.length === 1 ? I18n.tr("Moved to the trash") : I18n.tr("%1 moved to the trash", paths.length), icon: "delete" });
    }
    // One picture as an image, several as files.
    function copy(paths) {
        if (paths.length === 1 && files.find(f => f.path === paths[0])?.kind === "image")
            Quickshell.execDetached(["sh", "-c", 'wl-copy --type "$(file -b --mime-type "$1")" < "$1" >/dev/null 2>&1', "sh", paths[0]]);
        else
            Quickshell.execDetached(["sh", "-c", 'printf "%s\\r\\n" "$@" | wl-copy --type text/uri-list >/dev/null 2>&1', "sh"].concat(paths.map(p => "file://" + encodeURI(p))));
        Toasts.show({ text: paths.length === 1 ? I18n.tr("Copied") : I18n.tr("%1 copied", paths.length), icon: "content_copy" });
    }
    function toShelf(paths) {
        Shelf.addPaths(paths);
        Toasts.show({ text: paths.length === 1 ? I18n.tr("Added to the Shelf") : I18n.tr("%1 added to the Shelf", paths.length), icon: "shelves" });
    }
    function setWallpaper(path) {
        Config.options.look.wallpaper = path;
        Toasts.show({ text: I18n.tr("Wallpaper set"), icon: "wallpaper" });
    }
    function openExternal(path) {
        Quickshell.execDetached(["xdg-open", path]);
    }
    // ops: { turns, flip, angle, crop: [x, y, w, h] }. A copy is "<name> (edited).png" beside it.
    function edit(path, ops, over, done) {
        const dot = path.lastIndexOf(".");
        const out = over ? path : (dot > path.lastIndexOf("/") ? path.slice(0, dot) : path) + " (edited).png";  // i18n: keep (a file name)
        _run(["edit", path, out, JSON.stringify(ops)], (text, code) => {
            if (code !== 0) {
                Toasts.show({ text: I18n.tr("Couldn't save the picture"), icon: "error" });
                done?.("");
                return;
            }
            const saved = text.trim();
            Toasts.show({ text: over ? I18n.tr("Saved (the original is in the trash)") : I18n.tr("Saved a copy"), icon: "check" });
            delete _asked[saved];
            refresh();
            done?.(saved);
        });
    }

    // ── words ──
    // "Today", "Yesterday", "Saturday 28 November" (this week), else the month.
    function groupOf(ms) {
        const d = new Date(ms), t = new Date();
        const day = new Date(d.getFullYear(), d.getMonth(), d.getDate()), today = new Date(t.getFullYear(), t.getMonth(), t.getDate());
        const n = Math.round((today - day) / 86400000);
        if (n === 0)
            return { key: "d" + day.getTime(), title: I18n.tr("Today"), sub: I18n.date(d, "ddd d MMM") };
        if (n === 1)
            return { key: "d" + day.getTime(), title: I18n.tr("Yesterday"), sub: I18n.date(d, "ddd d MMM") };
        if (n > 1 && n < 7)
            return { key: "d" + day.getTime(), title: I18n.date(d, "dddd d MMMM"), sub: "" };
        return { key: "m" + d.getFullYear() + "-" + d.getMonth(), title: I18n.date(d, "MMMM yyyy"), sub: "" };
    }
    function length(s) {
        const m = Math.floor(s / 60), r = s % 60;
        return m >= 60 ? `${Math.floor(m / 60)}:${("0" + (m % 60)).slice(-2)}:${("0" + r).slice(-2)}` : `${m}:${("0" + r).slice(-2)}`;
    }
    function sizeText(b) {
        return b >= 1e9 ? (b / 1e9).toFixed(1) + " GB" : b >= 1e6 ? (b / 1e6).toFixed(1) + " MB" : Math.max(1, Math.round(b / 1e3)) + " KB";
    }
}
