pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import qs.theme

// Notes (SURFACES.md → Notes): plain Markdown files in the folder you choose
// (notes.folder; it may be an Obsidian vault). Reef adds no files and no metadata to it:
// pins and the last note opened live in $XDG_STATE_HOME/reef/notes.json, per folder, keyed
// by the note's path inside it.
//
// The list comes from scripts/notes.py (index; search for the text), and while the app is
// open the same script watches the folder (inotify) so outside changes show up. Nothing
// runs while it's closed. Each open note is a NoteFile (components/), which saves
// atomically and notices outside changes.
//
//   Notes.open("")  /  Notes.open("new")  /  Notes.open("Projects/Plan.md")
Singleton {
    id: root

    readonly property var options: Config.options.notes
    readonly property string home: Quickshell.env("HOME")
    // The folder, with ~ expanded and no trailing slash ("" when none is chosen).
    readonly property string folder: {
        let f = (options.folder ?? "").trim();
        if (f.startsWith("~"))
            f = home + f.slice(1);
        return f.replace(/\/+$/, "");
    }
    readonly property bool hasFolder: folder !== ""
    readonly property string suggestedFolder: home + "/Documents/Notes"
    readonly property string script: Quickshell.shellPath("scripts/notes.py")

    function abs(rel) {
        return rel ? folder + "/" + rel : "";
    }
    function nameOf(rel) {
        return (rel ?? "").split("/").pop().replace(/\.md$/i, "");
    }
    function dirOf(rel) {
        const i = (rel ?? "").lastIndexOf("/");
        return i < 0 ? "" : rel.slice(0, i);
    }

    // ── the app ──
    property bool appOpen: false
    property string _pendingOpen: ""
    function open(target) {
        appOpen = true;
        target = (target ?? "").trim();
        if (target === "new")
            newNote();
        else if (target !== "")
            select(target.startsWith("/") && target.startsWith(folder + "/") ? target.slice(folder.length + 1) : target);
        else if (current === "" && last !== "")
            select(last);
    }
    function close() {
        appOpen = false;
    }
    onAppOpenChanged: if (appOpen) refresh()
    onFolderChanged: {
        notes = [];
        folders = [];
        current = "";
        // Each folder keeps its own pins and last note.
        const mine = _byFolder[folder] ?? {};
        pins = mine.pins ?? [];
        last = mine.last ?? "";
        if (appOpen)
            refresh();
        if (hasFolder)
            Qt.callLater(migrateWidgets);
    }

    // ── the list ──
    // [{ path, name, folder, mtime, line }], newest change first.
    property var notes: []
    property var folders: []
    property bool loading: false
    function refresh() {
        if (!hasFolder)
            return;
        if (indexer.running) {
            _again = true;
            return;
        }
        loading = true;
        indexer.command = ["python3", script, "index", folder];
        indexer.running = true;
    }
    property bool _again: false
    Process {
        id: indexer
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    const r = JSON.parse(text);
                    root.notes = r.notes.sort((a, b) => b.mtime - a.mtime);
                    root.folders = r.folders;
                } catch (e) {
                    root.notes = [];
                    root.folders = [];
                }
            }
        }
        onExited: {
            root.loading = false;
            if (root._again) {
                root._again = false;
                root.refresh();
            }
        }
    }
    // Outside changes while the app is open.
    Process {
        running: root.appOpen && root.hasFolder
        command: ["python3", root.script, "watch", root.folder]
        stdinEnabled: true
        stdout: SplitParser {
            onRead: line => {
                if (line === "changed")
                    root.refresh();
            }
        }
    }

    function note(rel) {
        return notes.find(n => n.path === rel) ?? null;
    }
    function count(folderName) {
        return notes.filter(n => n.folder === folderName).length;
    }

    // all | pinned | folder/<name>
    property string view: "all"
    readonly property string viewTitle: view === "pinned" ? "Pinned" : view.startsWith("folder/") ? view.slice(7) : "All notes"
    property string query: ""
    onQueryChanged: searchDelay.restart()
    property var hits: ({})            // { path: matching line }, from the text
    Timer {
        id: searchDelay
        interval: Tokens.searchFileDelay
        onTriggered: {
            if (root.query.trim().length < 2 || !root.hasFolder) {
                root.hits = {};
                return;
            }
            searcher.running = false;
            searcher.command = ["python3", root.script, "search", root.folder, root.query.trim()];
            searcher.running = true;
        }
    }
    Process {
        id: searcher
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    root.hits = JSON.parse(text);
                } catch (e) {
                    root.hits = {};
                }
            }
        }
    }
    // What the list shows: the view's notes, or the search's (titles and text) across all.
    readonly property var shown: {
        const q = query.trim().toLowerCase();
        if (q !== "")
            return notes.filter(n => n.name.toLowerCase().includes(q) || hits[n.path] !== undefined);
        if (view === "pinned")
            return pins.map(p => note(p)).filter(n => n);
        if (view.startsWith("folder/"))
            return notes.filter(n => n.folder === view.slice(7));
        return notes;
    }

    // ── the open note ──
    property string current: ""
    function select(rel) {
        if (rel === current)
            return;
        current = rel;
        if (rel !== "") {
            last = rel;
            _saveState();
        }
    }

    // A new note: Untitled.md, Untitled 2.md… in the folder being shown (never over a file).
    function newNote() {
        if (!hasFolder)
            return;
        const dir = view.startsWith("folder/") ? view.slice(7) : "";
        creator.command = ["sh", "-c", 'set -C; d=$1; n=1; while :; do f="Untitled.md"; [ $n -gt 1 ] && f="Untitled $n.md"; if ( : > "$d/$f" ) 2>/dev/null; then echo "$f"; exit 0; fi; n=$((n + 1)); [ $n -gt 999 ] && exit 1; done',
            "sh", dir ? folder + "/" + dir : folder];
        creator._dir = dir;
        creator.running = true;
    }
    Process {
        id: creator
        property string _dir: ""
        stdout: StdioCollector {
            onStreamFinished: {
                const f = text.trim();
                if (f === "")
                    return;
                const rel = creator._dir ? creator._dir + "/" + f : f;
                root.notes = [{ path: rel, name: root.nameOf(rel), folder: creator._dir.split("/")[0], mtime: Date.now(), line: "" }].concat(root.notes);
                root.query = "";
                root.select(rel);
                root.created(rel);
            }
        }
    }
    signal created(string path)
    function isUntitled(rel) {
        return /^Untitled( \d+)?$/.test(nameOf(rel));
    }

    // Rename (never over another file); done(newPath) or done("") when it couldn't.
    function rename(rel, name, done) {
        name = String(name).replace(/[\/\\:*?"<>|#^\[\]]/g, " ").replace(/\s+/g, " ").trim().slice(0, 80);
        if (name === "" || name === nameOf(rel)) {
            done?.("");
            return;
        }
        const dir = dirOf(rel);
        renamer._from = rel;
        renamer._done = done ?? null;
        renamer.command = ["sh", "-c", 'from=$1; dir=$2; base=$3; n=1; while :; do f="$base.md"; [ $n -gt 1 ] && f="$base $n.md"; if [ ! -e "$dir/$f" ]; then mv -n -- "$from" "$dir/$f" && [ ! -e "$from" ] && echo "$f"; exit; fi; n=$((n + 1)); [ $n -gt 99 ] && exit 1; done',
            "sh", abs(rel), dir ? folder + "/" + dir : folder, name];
        renamer.running = true;
    }
    Process {
        id: renamer
        property string _from: ""
        property var _done: null
        stdout: StdioCollector {
            onStreamFinished: {
                const f = text.trim();
                const from = renamer._from;
                const to = f === "" ? "" : (root.dirOf(from) ? root.dirOf(from) + "/" + f : f);
                if (to !== "") {
                    root.pins = root.pins.map(p => p === from ? to : p);
                    if (root.last === from)
                        root.last = to;
                    if (root.current === from)
                        root.current = to;
                    root.notes = root.notes.map(n => n.path === from ? Object.assign({}, n, { path: to, name: root.nameOf(to) }) : n);
                    root._saveState();
                }
                renamer._done?.(to);
            }
        }
    }
    // An untitled note takes its first line as its name once typing pauses.
    function autoName(rel, text) {
        if (!isUntitled(rel) || renamer.running)
            return;
        const first = String(text).split("\n").map(l => l.replace(/^#+\s*/, "").trim()).find(l => l !== "") ?? "";
        if (first !== "")
            rename(rel, first);
    }

    // Move to the trash (never deleted).
    function trash(rel) {
        if (!rel)
            return;
        Quickshell.execDetached(["gio", "trash", abs(rel)]);
        pins = pins.filter(p => p !== rel);
        if (last === rel)
            last = "";
        if (current === rel)
            current = "";
        notes = notes.filter(n => n.path !== rel);
        _saveState();
        Toasts.show({ text: I18n.tr("\"%1\" moved to the trash", nameOf(rel)), icon: "delete" });
    }
    // An untitled note left empty: to the trash quietly (New note made it).
    function discard(rel) {
        Quickshell.execDetached(["sh", "-c", '[ -s "$1" ] || gio trash "$1"', "sh", abs(rel)]);
        pins = pins.filter(p => p !== rel);
        if (current === rel)
            current = "";
        notes = notes.filter(n => n.path !== rel);
        _saveState();
    }
    // A [[wikilink]]: the note with that name (or path), anywhere in the folder.
    function openNamed(name) {
        const k = String(name).toLowerCase().replace(/\.md$/, "");
        const n = notes.find(x => x.path.toLowerCase().replace(/\.md$/, "") === k) ?? notes.find(x => x.name.toLowerCase() === k);
        if (n)
            select(n.path);
        else
            Toasts.show({ text: I18n.tr("No note named \"%1\"", name), icon: "search_off" });
    }
    // "just now", "2 min ago", "3 h ago", "Yesterday", "Thu", "28 Nov", "28 Nov 2025".
    function ago(ms) {
        const now = Date.now(), d = now - ms;
        if (d < 60000)
            return I18n.tr("just now");
        if (d < 3600000)
            return I18n.tr("%1 min ago", Math.floor(d / 60000));
        const t = new Date(ms), today = new Date(now);
        const days = Math.round((new Date(today.getFullYear(), today.getMonth(), today.getDate()) - new Date(t.getFullYear(), t.getMonth(), t.getDate())) / 86400000);
        if (days === 0)
            return I18n.tr("%1 h ago", Math.floor(d / 3600000));
        if (days === 1)
            return I18n.tr("Yesterday");
        if (days < 7)
            return Qt.formatDate(t, "ddd");
        return Qt.formatDate(t, t.getFullYear() === today.getFullYear() ? "d MMM" : "d MMM yyyy");
    }
    function showInFiles(rel) {
        const uri = "file://" + abs(rel).split("/").map(encodeURIComponent).join("/");
        Quickshell.execDetached(["sh", "-c", 'gdbus call --session --dest org.freedesktop.FileManager1 --object-path /org/freedesktop/FileManager1 --method org.freedesktop.FileManager1.ShowItems "[\'$1\']" "" >/dev/null 2>&1 || xdg-open "$2"',
            "sh", uri, root.folder + "/" + root.dirOf(rel)]);
    }
    function copyText(text) {
        Quickshell.execDetached(["wl-copy", "--", text]);
        Toasts.show({ text: I18n.tr("Copied"), icon: "content_copy" });
    }

    // ── pins and the last note (notes.json) ──
    property var pins: []
    property string last: ""
    function isPinned(rel) {
        return pins.includes(rel);
    }
    function togglePin(rel) {
        pins = isPinned(rel) ? pins.filter(p => p !== rel) : pins.concat([rel]);
        _saveState();
    }
    readonly property string stateHome: Quickshell.env("XDG_STATE_HOME") || (home + "/.local/state")
    property bool _loaded: false
    // { "<folder>": { pins, last } }: every folder used, so switching back finds its pins.
    property var _byFolder: ({})
    function _saveState() {
        if (!_loaded || !hasFolder)
            return;
        const all = Object.assign({}, _byFolder);
        all[folder] = { pins: pins, last: last };
        _byFolder = all;
        stateFile.setText(JSON.stringify({ version: 2, folders: all }, null, 1));
    }
    FileView {
        id: stateFile
        path: root.stateHome + "/reef/notes.json"
        atomicWrites: true
        blockLoading: true
        printErrors: false
        onLoaded: {
            try {
                const s = JSON.parse(text());
                root._byFolder = s.folders ?? (s.folder ? { [s.folder]: { pins: s.pins ?? [], last: s.last ?? "" } } : {});
                const mine = root._byFolder[root.folder] ?? {};
                root.pins = mine.pins ?? [];
                root.last = mine.last ?? "";
            } catch (e) {}
            root._loaded = true;
        }
        onLoadFailed: root._loaded = true
    }

    // ── the home widget ──
    // Existing note widgets with their own text: written to "Widget note.md", "Widget note
    // 2.md"… in the folder when one is first chosen, pinned, and the widget shows that note.
    function migrateWidgets() {
        if (!hasFolder || migrator.running)
            return;
        const layouts = Config.options.home.layouts ?? {};
        const todo = [];
        for (const screen of Object.keys(layouts))
            for (const w of layouts[screen] ?? [])
                if (w.kind === "notes" && (w.options?.source ?? "own") === "own" && (w.options?.text ?? "").trim() !== "")
                    todo.push({ screen: screen, id: w.id, text: w.options.text });
        if (todo.length === 0)
            return;
        migrator._todo = todo;
        migrator.command = ["sh", "-c", 'set -C; d=$1; shift; for t; do n=1; while :; do f="Widget note.md"; [ $n -gt 1 ] && f="Widget note $n.md"; if ( printf "%s\\n" "$t" > "$d/$f" ) 2>/dev/null; then echo "$f"; break; fi; n=$((n + 1)); [ $n -gt 999 ] && { echo; break; }; done; done',
            "sh", folder].concat(todo.map(t => t.text));
        migrator.running = true;
    }
    Process {
        id: migrator
        property var _todo: []
        stdout: StdioCollector {
            onStreamFinished: {
                const names = text.split("\n");
                migrator._todo.forEach((t, i) => {
                    const f = (names[i] ?? "").trim();
                    if (f === "")
                        return;
                    Home.setOption(t.screen, t.id, "source", "notes");
                    Home.setOption(t.screen, t.id, "note", f);
                    if (!root.isPinned(f))
                        root.pins = root.pins.concat([f]);
                });
                root._saveState();
                root.refresh();
            }
        }
    }

    // ── Summarize with Coral ──
    // { path, text, busy, error }: streamed into a card above the note; nothing is written
    // to the file unless Insert is pressed.
    property var summary: null
    function summarize(rel, text) {
        stopSummary();
        const model = Coral.chatModel || (Coral.target?.model ?? "") || Coral.model;
        if (model === "") {
            summary = { path: rel, text: "", busy: false, error: "Choose a model in Settings → Coral" };
            return;
        }
        summary = { path: rel, text: "", busy: true, error: "" };
        summarizer._raw = "";
        summarizer._junk = "";
        summarizer.body = JSON.stringify({
            model: model,
            stream: true,
            messages: [{ role: "system", content: "Summarize the user's note in two to four plain sentences, in the note's language. No preamble, no headings, no lists." },
                { role: "user", content: String(text).slice(0, 24000) }]
        });
        summarizer.command = Coral.curl(Coral.cloudChat, Coral.target.endpoint, "chat/completions", ["-m", "120", "-X", "POST", "-H", "Content-Type: application/json", "--data-binary", "@-"]);
        summarizer.running = true;
    }
    function stopSummary() {
        summarizer.running = false;
    }
    function closeSummary() {
        stopSummary();
        summary = null;
    }
    Process {
        id: summarizer
        property string body: ""
        property string _raw: ""
        property string _junk: ""
        stdinEnabled: true
        onStarted: {
            write(body);
            stdinEnabled = false;
        }
        stdout: SplitParser {
            onRead: line => {
                line = line.trim();
                if (!line.startsWith("data:")) {
                    if (line !== "")
                        summarizer._junk += line;
                    return;
                }
                const data = line.slice(5).trim();
                if (data === "" || data === "[DONE]")
                    return;
                try {
                    const piece = JSON.parse(data).choices?.[0]?.delta?.content ?? "";
                    if (piece === "" || !root.summary)
                        return;
                    summarizer._raw += piece;
                    const clean = summarizer._raw.replace(/<think>[\s\S]*?(<\/think>|$)/g, "").trim();
                    root.summary = Object.assign({}, root.summary, { text: clean });
                } catch (e) {}
            }
        }
        onExited: code => {
            stdinEnabled = true;
            if (!root.summary)
                return;
            const failed = root.summary.text === "";
            root.summary = Object.assign({}, root.summary, { busy: false, error: failed ? (code !== 0 && code !== 15 ? I18n.tr("Coral couldn't be reached") : _junk !== "" ? I18n.tr("Coral couldn't summarize this note") : "") : "" });
        }
    }
}
