pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Services.Mpris
import qs.theme
import "schemegen.js" as Gen

// The media player the shell shows (Spotlight cay, the Island, the music widgets).
// Prefers a playing player, then the last one that played.
Singleton {
    id: root

    readonly property var players: Mpris.players.values
    property var _lastPlaying: null
    // A player chosen in the Music app, until another one starts playing.
    property var chosen: null
    readonly property var player: (players.includes(chosen) ? chosen : null) ?? players.find(p => p.isPlaying) ?? (players.includes(_lastPlaying) ? _lastPlaying : players[0] ?? null)
    function choose(p) {
        chosen = p;
    }

    // The Music app (modules/music), built only while open.
    property bool appOpen: false
    property string page: "now"              // now | lyrics | songs | albums | artists | album | artist
    property var pageItem: null              // the album or artist an album / artist page shows
    function open(p) {
        if (["now", "lyrics", "songs", "albums", "artists"].includes(p))
            page = p;
        appOpen = true;
    }
    function close() {
        appOpen = false;
    }
    function toggle() {
        appOpen = !appOpen;
    }

    readonly property bool active: !!player
    readonly property bool playing: player?.isPlaying ?? false
    readonly property string title: player?.trackTitle || player?.identity || ""
    readonly property string artist: player?.trackArtist ?? ""
    readonly property string album: player?.trackAlbum ?? ""
    readonly property string artUrl: player?.trackArtUrl ?? ""
    // The track's own fields (title falls back to the player's name), its file when it's
    // local, and lyrics when the player sends them (xesam:asText); services/Lyrics.
    readonly property string trackTitle: player?.trackTitle ?? ""
    readonly property string trackUrl: player?.metadata?.["xesam:url"] ?? ""
    readonly property string trackLyrics: player?.metadata?.["xesam:asText"] ?? ""

    // The album art's color as a dark tint for the music widgets (white text on it is at
    // least 4.5:1, widget-art-tint-*); "" until it's read or with no art. Read only while
    // a widget wants it (artTintUsers, counted by the widgets). Remote and embedded (data:)
    // art goes to the cache first, since ColorQuantizer reads local files.
    property int artTintUsers: 0
    readonly property string artTint: _artSeed === "" ? "" : _tint(_artSeed)
    property string _artSeed: ""
    readonly property bool _remoteArt: /^(https?:\/\/|data:)/.test(artUrl)
    readonly property string _artDir: Config.cacheDir + "/art"
    property string _artFile: ""

    // The album art's color, bright enough for the visualizer (color: Artwork) in the current
    // theme; "" until it's read or with no art. Read while artTintUsers > 0, like artTint.
    readonly property string artAccent: _artSeed === "" ? "" : _accent(_artSeed)
    function _accent(hex) {
        const c = Qt.color(hex);
        const s = c.hslSaturation < 0.08 ? 0 : Math.max(Tokens.visualizerArtSaturation / 2, Math.min(c.hslSaturation, Tokens.visualizerArtSaturation));
        return Qt.hsla(Math.max(0, c.hslHue), s, Colors.dark ? Tokens.visualizerArtLightnessDark : Tokens.visualizerArtLightnessLight, 1).toString();
    }

    function _tint(hex) {
        const c = Qt.color(hex);
        const h = Math.max(0, c.hslHue);
        return Qt.hsla(h, Math.min(c.hslSaturation, Tokens.widgetArtTintSaturation), Tokens.widgetArtTintLightness, 1).toString();
    }

    // Seconds. MPRIS doesn't push position updates, so it's re-read while playing.
    readonly property real position: player?.position ?? 0
    readonly property real length: player?.lengthSupported ? player.length : 0
    readonly property real progress: length > 0 ? Math.max(0, Math.min(1, position / length)) : 0

    readonly property bool canSeek: player?.canSeek ?? false
    readonly property bool canGoNext: player?.canGoNext ?? false
    readonly property bool canGoPrevious: player?.canGoPrevious ?? false
    readonly property bool shuffle: player?.shuffle ?? false
    readonly property bool shuffleSupported: player?.shuffleSupported ?? false
    readonly property bool loopSupported: player?.loopSupported ?? false
    readonly property int loopState: player?.loopState ?? MprisLoopState.None
    readonly property bool volumeSupported: (player?.volumeSupported ?? false) && (player?.canControl ?? false)
    readonly property real volume: player?.volume ?? 0
    function setVolume(v) {
        if (volumeSupported)
            player.volume = Math.max(0, Math.min(1, v));
    }

    function togglePlaying() {
        if (player?.canTogglePlaying)
            player.togglePlaying();
    }
    function next() {
        if (canGoNext)
            player.next();
    }
    function previous() {
        if (canGoPrevious)
            player.previous();
    }
    function stop() {
        if (player?.canControl)
            player.stop();
    }
    function seekTo(fraction) {
        if (canSeek && length > 0)
            player.position = Math.max(0, Math.min(1, fraction)) * length;
    }
    function toggleShuffle() {
        if (shuffleSupported)
            player.shuffle = !player.shuffle;
    }
    function cycleLoop() {
        if (!loopSupported)
            return;
        player.loopState = loopState === MprisLoopState.None ? MprisLoopState.Playlist
            : loopState === MprisLoopState.Playlist ? MprisLoopState.Track : MprisLoopState.None;
    }

    // "1:24"
    function formatTime(seconds) {
        const s = Math.max(0, Math.floor(seconds));
        const h = Math.floor(s / 3600), m = Math.floor((s % 3600) / 60), r = s % 60;
        const pad = n => (n < 10 ? "0" : "") + n;
        return h > 0 ? `${h}:${pad(m)}:${pad(r)}` : `${m}:${pad(r)}`;
    }

    Timer {
        running: root.playing
        interval: 1000
        repeat: true
        onTriggered: root.player?.positionChanged()
    }

    Variants {
        model: root.players
        Connections {
            required property var modelData
            target: modelData
            function onIsPlayingChanged() {
                if (modelData.isPlaying) {
                    root._lastPlaying = modelData;
                    if (root.chosen && root.chosen !== modelData)
                        root.chosen = null;
                }
            }
        }
    }

    // ── album art tint ──────────────────────────────────────────
    readonly property string _artWanted: artTintUsers > 0 ? artUrl : ""
    on_ArtWantedChanged: {
        _artSeed = "";
        _artFile = "";
        artFetch.running = false;
        if (_artWanted === "")
            return;
        if (_remoteArt) {
            // One picture at a time in the cache, named after its URL.
            const file = _artDir + "/" + Qt.md5(_artWanted);
            artFetch.target = file;
            artFetch.command = ["sh", "-c", 'mkdir -p "$1" && find "$1" -type f ! -path "$2" -delete; [ -s "$2" ] || case "$3" in data:) base64 -d >"$2";; *) curl -sfL --max-time 15 -o "$2" "$3";; esac',
                "sh", _artDir, file, _artWanted.startsWith("data:") ? "data:" : _artWanted];
            artFetch.stdinEnabled = true;
            artFetch.running = true;
        } else {
            _artFile = _artWanted;
        }
    }
    Process {
        id: artFetch
        property string target: ""
        // Embedded pictures go in on stdin: they can be longer than an argument may be.
        onStarted: {
            if (root._artWanted.startsWith("data:"))
                write(root._artWanted.slice(root._artWanted.indexOf(",") + 1));
            stdinEnabled = false;
        }
        onExited: code => {
            if (code === 0 && root._artWanted !== "")
                root._artFile = "file://" + target;
        }
    }
    ColorQuantizer {
        source: root._artFile
        depth: 3
        rescaleSize: 48
        onColorsChanged: {
            if (root._artFile === "")
                return;
            const seeds = Gen.seeds(Array.from(colors ?? []));
            root._artSeed = seeds[0] ?? "";
        }
    }
}
