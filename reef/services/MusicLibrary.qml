pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io

// The Music app's local library (SURFACES.md → Music → Library): the audio files in the
// music folders (Settings → Apps → Music, music.folders), read by scripts/music.py (ffprobe
// tags, covers), and playback through mpv.
//
// Nothing runs until the library is first shown (load()). Playback starts one mpv, detached so
// music keeps playing across a shell reload, with --idle and a JSON IPC socket in
// $XDG_RUNTIME_DIR/reef/mpv.sock; mpv-mpris publishes it over MPRIS, so the Island, widgets,
// keys and Now playing control it like any player. When its playlist ends it quits, and its
// player goes away.
//
//   MusicLibrary.tracks   [{ path, title, artist, album, albumArtist, track, disc, year, genre, duration, cover }]
//   MusicLibrary.albums   [{ key, album, artist, year, cover, tracks: [...] }] A–Z
//   MusicLibrary.artists  [{ name, albums, tracks }] A–Z
//   MusicLibrary.play(list, index)   plays `list` (tracks) from `index`
Singleton {
    id: root

    readonly property var folders: Config.options.music.folders.map(f => f.replace(/^~(?=\/|$)/, Quickshell.env("HOME")))
    property var tracks: []
    property bool loaded: false
    readonly property bool loading: indexer.running
    property bool _wanted: false

    readonly property var albums: {
        const by = {};
        for (const t of tracks) {
            const key = t.album !== "" ? t.albumArtist + "\u0001" + t.album : "\u0002" + t.path.slice(0, t.path.lastIndexOf("/"));
            let a = by[key];
            if (!a) {
                a = by[key] = { key: key, album: t.album !== "" ? t.album : t.path.split("/").slice(-2, -1)[0], artist: t.albumArtist || t.artist, year: t.year, cover: t.cover, tracks: [] };
            }
            a.tracks.push(t);
            if (!a.cover && t.cover)
                a.cover = t.cover;
        }
        const list = Object.values(by);
        for (const a of list)
            a.tracks.sort((x, y) => (x.disc - y.disc) || (x.track - y.track) || x.title.localeCompare(y.title));
        return list.sort((x, y) => x.album.localeCompare(y.album, undefined, { sensitivity: "base" }));
    }
    readonly property var artists: {
        const by = {};
        for (const a of albums) {
            const name = a.artist || "Unknown artist";
            const r = by[name] ?? (by[name] = { name: name, albums: [], tracks: [] });
            r.albums.push(a);
            r.tracks = r.tracks.concat(a.tracks);
        }
        return Object.values(by).sort((x, y) => x.name.localeCompare(y.name, undefined, { sensitivity: "base" }));
    }
    // Every song A–Z by title.
    readonly property var songs: tracks.slice().sort((x, y) => x.title.localeCompare(y.title, undefined, { sensitivity: "base" }))

    function load() {
        _wanted = true;
        // A player left from before a reload is picked up again.
        if (!sock.connected)
            sock.connected = true;
        if (!loaded && !indexer.running)
            refresh();
    }
    function refresh() {
        if (folders.length === 0) {
            tracks = [];
            loaded = true;
            return;
        }
        indexer.command = ["python3", Quickshell.shellPath("scripts/music.py"), "index"].concat(folders);
        indexer.running = true;
    }
    onFoldersChanged: if (_wanted) refresh()

    Process {
        id: indexer
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    root.tracks = JSON.parse(text).tracks ?? [];
                } catch (e) {
                    console.warn("MusicLibrary: can't read the index:", e);
                }
                root.loaded = true;
            }
        }
    }

    // ── playback (mpv) ──
    readonly property string runDir: (Quickshell.env("XDG_RUNTIME_DIR") || "/tmp") + "/reef"
    readonly property string socketPath: runDir + "/mpv.sock"
    readonly property string listPath: runDir + "/music.m3u"
    // The path mpv is playing ("" when it isn't running), for marking the row.
    property string nowPath: ""
    property var _pending: []

    function play(list, index) {
        if (!list || list.length === 0)
            return;
        const m3u = "#EXTM3U\n" + list.map(t => t.path).join("\n") + "\n";
        const i = Math.max(0, Math.min(index ?? 0, list.length - 1));
        _send(["loadlist", listPath, "replace"], m3u, ["set_property", "playlist-pos", i], ["set_property", "pause", false]);
    }
    function shuffle(list) {
        const l = list.slice();
        for (let i = l.length - 1; i > 0; i--) {
            const j = Math.floor(Math.random() * (i + 1));
            [l[i], l[j]] = [l[j], l[i]];
        }
        play(l, 0);
    }

    // The playlist file is written first, then the commands go to mpv (started when needed).
    function _send(loadCmd, m3u, ...rest) {
        _pending = [loadCmd].concat(rest);
        // Written before going on. (An unchanged list writes nothing and reports no `saved`.)
        list.setText(m3u);
        _flush();
    }
    FileView {
        id: list
        path: root.listPath
        blockWrites: true
        printErrors: false      // only ever written; missing until the first play
        onSaveFailed: {
            root._pending = [];
            console.warn("MusicLibrary: can't write the playlist");
        }
    }
    function _flush() {
        if (_pending.length === 0)
            return;
        if (!sock.connected) {
            _startMpv();
            return;
        }
        for (const c of _pending)
            sock.write(JSON.stringify({ command: c }) + "\n");
        sock.flush();
        _pending = [];
    }
    function _startMpv() {
        if (starting.running)
            return;
        Quickshell.execDetached(["sh", "-c", 'mkdir -p "$1" && exec mpv --idle=once --no-video --no-terminal --force-window=no --title="Reef Music" --input-ipc-server="$2"', "sh", runDir, socketPath]);
        starting.tries = 0;
        starting.running = true;
    }
    // Waits for mpv's socket, then sends what's pending.
    Timer {
        id: starting
        property int tries: 0
        interval: 100
        repeat: true
        onTriggered: {
            if (sock.connected) {
                running = false;
                root._flush();
            } else if (++tries > 50) {
                running = false;
                root._pending = [];
                console.warn("MusicLibrary: mpv didn't start (is it installed?)");
            } else {
                sock.connected = false;
                sock.connected = true;
            }
        }
    }
    Socket {
        id: sock
        path: root.socketPath
        connected: false
        parser: SplitParser {
            onRead: line => {
                let msg;
                try {
                    msg = JSON.parse(line);
                } catch (e) {
                    return;
                }
                if (msg.event === "property-change" && msg.name === "path")
                    root.nowPath = msg.data ?? "";
            }
        }
        onConnectedChanged: {
            if (connected) {
                write(JSON.stringify({ command: ["observe_property", 1, "path"] }) + "\n");
                flush();
            } else {
                root.nowPath = "";
            }
        }
    }
}
