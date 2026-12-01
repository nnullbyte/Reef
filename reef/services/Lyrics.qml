pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import qs.theme

// Lyrics for the track Media shows (the large music widget, the lyrics widget).
// Looked up only while a widget wants them (users, counted by the widgets), in order:
//   1. an .lrc file beside a local track (xesam:url)
//   2. lyrics the player sends itself (xesam:asText)
//   3. lrclib.net through curl, when Settings → Widgets → "Find lyrics online" is on
// Synced (LRC) lyrics follow the playback position; MPRIS only reports it once a second,
// so between reports it's estimated from the clock (lyrics-tick).
//
//   Lyrics.lines     [{ time, text }] (time in seconds; -1 for plain lyrics)
//   Lyrics.synced    whether the lines have times
//   Lyrics.current   index of the line being sung (-1 before the first)
//   Lyrics.status    idle | loading | ready | none | instrumental
Singleton {
    id: root

    property int users: 0
    readonly property bool wanted: users > 0 && Media.active

    property var lines: []
    property bool synced: false
    property string status: "idle"
    readonly property int current: synced ? _indexAt(position) : -1

    // The position, smoothed between the player's once-a-second reports.
    property real position: 0
    property real _reported: 0
    property real _reportedAt: 0

    // Track identity: changing any of these starts a new lookup.
    readonly property string _key: wanted ? [Media.artist, Media.trackTitle, Media.album, Math.round(Media.length), Media.trackUrl].join("\u0001") : ""
    property var _cache: ({})        // key → { lines, synced, status }; the last few tracks
    property var _cacheOrder: []

    on_KeyChanged: lookup.restart()
    Timer {
        id: lookup
        interval: 300                    // metadata arrives a field at a time
        onTriggered: root._start()
    }

    function _start() {
        local.path = "";
        fetcher.running = false;
        const key = _key;
        if (key === "" || Media.trackTitle === "") {
            _set([], false, wanted ? "none" : "idle");
            return;
        }
        if (_cache[key]) {
            _set(_cache[key].lines, _cache[key].synced, _cache[key].status);
            return;
        }
        status = "loading";
        lines = [];
        const url = Media.trackUrl;
        if (url.startsWith("file://")) {
            const path = decodeURIComponent(url.slice(7));
            local.path = path.replace(/\.[^./]+$/, "") + ".lrc";
            return;                      // local.onLoaded / onLoadFailed go on
        }
        _afterLocal();
    }

    function _afterLocal() {
        if (Media.trackLyrics.trim() !== "") {
            _finish(Media.trackLyrics, "");
            return;
        }
        _online();
    }

    function _online() {
        if (!Config.options.home.lyricsOnline) {
            _finish("", "");
            return;
        }
        const args = ["curl", "-sfG", "--max-time", "10", "-H", "User-Agent: Reef",
            "--data-urlencode", "track_name=" + Media.trackTitle,
            "--data-urlencode", "artist_name=" + Media.artist];
        fetcher.base = args;
        // /get matches exactly (it needs the album and duration); /search is looser.
        if (Media.album !== "" && Media.length > 0) {
            fetcher.step = "get";
            fetcher.command = args.concat(["--data-urlencode", "album_name=" + Media.album,
                "--data-urlencode", "duration=" + Math.round(Media.length), "https://lrclib.net/api/get"]);
        } else {
            fetcher.step = "search";
            fetcher.command = args.concat(["https://lrclib.net/api/search"]);
        }
        fetcher.forKey = _key;
        fetcher.running = true;
    }

    // From lrclib: { syncedLyrics, plainLyrics, instrumental } (or a list of them from /search).
    function _fromLrclib(text) {
        let r;
        try {
            r = JSON.parse(text);
        } catch (e) {
            return false;
        }
        if (Array.isArray(r)) {
            const len = Media.length;
            r = r.filter(x => x && (x.syncedLyrics || x.plainLyrics || x.instrumental))
                .sort((a, b) => (!!b.syncedLyrics - !!a.syncedLyrics) || (len > 0 ? Math.abs(a.duration - len) - Math.abs(b.duration - len) : 0))[0];
        }
        if (!r)
            return false;
        if (r.instrumental && !r.syncedLyrics && !r.plainLyrics) {
            _remember([], false, "instrumental");
            return true;
        }
        _finish(r.syncedLyrics || "", r.plainLyrics || "");
        return true;
    }

    // LRC text (timed or plain) → lines.
    function _finish(lrc, plain) {
        const out = [];
        let offset = 0;
        for (const raw of (lrc || "").split(/\r?\n/)) {
            const off = raw.match(/^\[offset:\s*([+-]?\d+)\]/i);
            if (off) {
                offset = parseInt(off[1]) / 1000;
                continue;
            }
            const stamps = [];
            let rest = raw;
            let m;
            while ((m = rest.match(/^\[(\d+):(\d+(?:[.:]\d+)?)\]/))) {
                stamps.push(parseInt(m[1]) * 60 + parseFloat(m[2].replace(":", ".")));
                rest = rest.slice(m[0].length);
            }
            for (const t of stamps)
                out.push({ time: Math.max(0, t - offset), text: rest.trim() });
        }
        if (out.length > 0) {
            out.sort((a, b) => a.time - b.time);
            // Blank timed lines are pauses: keep them (they end the line before) but empty.
            _remember(out, true, "ready");
            return;
        }
        // Plain lyrics: LRC without times, or the plain text.
        const text = (lrc || plain || "").split(/\r?\n/).map(l => l.replace(/^\[[a-z]+:.*\]$/i, "").trim());
        while (text.length > 0 && text[0] === "")
            text.shift();
        while (text.length > 0 && text[text.length - 1] === "")
            text.pop();
        if (text.length === 0) {
            _remember([], false, "none");
            return;
        }
        _remember(text.map(t => ({ time: -1, text: t })), false, "ready");
    }

    function _remember(l, s, st) {
        const key = _key;
        if (key !== "") {
            const c = Object.assign({}, _cache);
            c[key] = { lines: l, synced: s, status: st };
            const order = _cacheOrder.filter(k => k !== key).concat([key]);
            while (order.length > 20)
                delete c[order.shift()];
            _cache = c;
            _cacheOrder = order;
        }
        _set(l, s, st);
    }

    function _set(l, s, st) {
        lines = l;
        synced = s;
        status = st;
    }

    function _indexAt(t) {
        // The last line that has started (binary search).
        let lo = 0, hi = lines.length - 1, at = -1;
        while (lo <= hi) {
            const mid = (lo + hi) >> 1;
            if (lines[mid].time <= t) {
                at = mid;
                lo = mid + 1;
            } else {
                hi = mid - 1;
            }
        }
        return at;
    }

    function _sync() {
        _reported = Media.position;
        _reportedAt = Date.now();
        position = _reported;
    }

    Connections {
        target: Media
        enabled: root.wanted && root.synced
        function onPositionChanged() { root._sync(); }
        function onPlayingChanged() { root._sync(); }
    }
    Timer {
        running: root.wanted && root.synced && Media.playing
        interval: Tokens.lyricsTick
        repeat: true
        triggeredOnStart: true
        onTriggered: root.position = root._reported + (Date.now() - root._reportedAt) / 1000
    }
    onSyncedChanged: _sync()

    FileView {
        id: local
        printErrors: false
        blockLoading: false
        onLoaded: {
            const t = text();
            if (t.trim() !== "")
                root._finish(t, "");
            else
                root._afterLocal();
        }
        onLoadFailed: if (path !== "") root._afterLocal()
    }

    // Nothing from lrclib for this step: /get falls back to /search, then gives up.
    function _notFound(offline) {
        if (fetcher.step === "get") {
            fetcher.step = "search";
            fetcher.command = fetcher.base.concat(["https://lrclib.net/api/search"]);
            fetcher.running = true;
            return;
        }
        // Remembered only when lrclib answered, so going online later tries again.
        if (offline)
            _set([], false, "none");
        else
            _remember([], false, "none");
    }

    Process {
        id: fetcher
        property string step: ""
        property string forKey: ""
        property var base: []
        stdout: StdioCollector {
            onStreamFinished: {
                if (fetcher.forKey !== root._key || text.trim() === "")
                    return;              // the track changed meanwhile, or curl failed (onExited)
                if (!root._fromLrclib(text))
                    root._notFound(false);
            }
        }
        // -f: an HTTP error (404: no match) exits 22 with nothing on stdout.
        onExited: code => {
            if (code !== 0 && forKey === root._key)
                root._notFound(code !== 22);
        }
    }
}
