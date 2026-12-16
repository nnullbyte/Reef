pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io

// Dive's Library (SURFACES.md → Dive → Library): installed Steam and Heroic games
// (scripts/game-library.py reads their local files) and desktop entries in the Game
// category, recent first, with local cover art only. Read when the Library opens, never
// in the background. Play remembers when each was started (dive.played), which also orders
// the desktop entries that keep no play times of their own.
Singleton {
    id: root

    // [{ id, source, name, lastPlayed, cover, icon, launch, entry }]
    property var games: []
    property bool loading: false
    property string query: ""
    readonly property var shown: {
        const q = query.trim().toLowerCase();
        return q === "" ? games : games.filter(g => g.name.toLowerCase().includes(q) || g.source.toLowerCase().includes(q));
    }

    function refresh() {
        if (scan.running)
            return;
        loading = true;
        scan.running = true;
    }

    // Launchers and Steam's own shortcuts are left out of the desktop entries: their games
    // come from the launchers' files already.
    function _entries() {
        return DesktopEntries.applications.values.filter(e => !e.noDisplay && (e.categories ?? []).includes("Game")
            && !/^(steam|com\.valvesoftware\.Steam|com\.heroicgameslauncher\.hgl|heroic|lutris|net\.lutris\.Lutris)$/i.test(e.id)
            && !/steam:\/\/rungameid|heroic:\/\/launch/.test(e.execString ?? ""))
            .map(e => ({ id: "desktop:" + e.id, source: "App", name: e.name, lastPlayed: 0, cover: "",
                icon: Quickshell.iconPath(e.icon ?? "", true), launch: "", entry: e }));
    }

    Process {
        id: scan
        command: ["python3", Quickshell.shellPath("scripts/game-library.py")]
        stdout: StdioCollector {
            onStreamFinished: {
                let found = [];
                try {
                    found = JSON.parse(text);
                } catch (e) {
                    console.warn("GameLibrary: could not read the library:", e);
                }
                const played = Config.options.dive.played ?? {};
                root.games = found.map(g => Object.assign({ icon: "", entry: null }, g)).concat(root._entries())
                    .map(g => Object.assign({}, g, { lastPlayed: Math.max(g.lastPlayed ?? 0, played[g.id] ?? 0) }))
                    .sort((a, b) => (b.lastPlayed - a.lastPlayed) || a.name.localeCompare(b.name));
                root.loading = false;
            }
        }
        onExited: code => { if (code !== 0) root.loading = false; }
    }

    function play(game) {
        if (!game)
            return;
        const played = Object.assign({}, Config.options.dive.played ?? {});
        played[game.id] = Date.now();
        Config.options.dive.played = played;
        if (game.entry)
            game.entry.execute();
        else if (game.launch)
            Quickshell.execDetached(["xdg-open", game.launch]);
        Dive.hide();
    }

    // "Played 2 h ago", "Played yesterday", or where it's from when never played.
    function playedText(game) {
        if (!game?.lastPlayed)
            return I18n.tr("Not played yet");
        const min = Math.round((Date.now() - game.lastPlayed) / 60000);
        if (min < 60)
            return I18n.tr("Played %1 min ago", Math.max(1, min));
        if (min < 60 * 24)
            return I18n.tr("Played %1 h ago", Math.round(min / 60));
        const days = Math.round(min / 60 / 24);
        return days === 1 ? I18n.tr("Played yesterday") : days < 30 ? I18n.tr("Played %1 days ago", days) : I18n.tr("Played %1", I18n.date(new Date(game.lastPlayed), "d MMM yyyy"));
    }
}
