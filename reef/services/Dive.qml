pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Hyprland
import qs.theme

// Dive, the game overlay (SURFACES.md → Dive (game overlay); apps/Dive): whether it's open
// and where, the game it opened over and how long it's been played, the cards (on, pinned,
// where), the replay buffer and the break reminder. The overlay (modules/dive) only binds
// to this.
//
// Cards are kept in Config.options.dive.cards as { "<id>": { on, pinned, x, y } }, x and y
// being fractions of the screen, so a card keeps its place on any monitor size.
// Nothing here runs while Dive is closed with no pinned cards, apart from noticing which
// fullscreen app has the focus (a signal, not a poll) for the play time.
Singleton {
    id: root

    readonly property var options: Config.options.dive

    // ── open / close ──
    property bool open: false
    // The monitor Dive opens on; pinned cards stay on it after Dive closes.
    property string screenName: ""
    // The overlay is still drawing (closing); ScreenScope keeps it loaded until it's done.
    property bool drawing: false
    readonly property string pinScreen: screenName !== "" ? screenName : Monitors.focused

    function show() {
        if (open)
            return;
        captureGame();
        screenName = Monitors.focused;
        open = true;
    }
    function hide() {
        open = false;
        drawerOpen = false;
        profileMenuOpen = false;
        libraryOpen = false;
    }
    // The card drawer under the bar, and the game's profile menu.
    property bool drawerOpen: false
    property bool profileMenuOpen: false
    // The Library (the launcher) in place of the cards; read each time it opens.
    property bool libraryOpen: false
    function openLibrary() {
        if (!open)
            show();
        drawerOpen = false;
        profileMenuOpen = false;
        GameLibrary.query = "";
        GameLibrary.refresh();
        libraryOpen = true;
    }
    function closeLibrary() {
        libraryOpen = false;
    }

    // ── controller ──
    // A button of the controller (the helper, or `reef dive pad <button>`): up, down, left,
    // right, a, b, y, lb, rb, or open (the configured open button). The overlay moves its
    // focus with them.
    signal padPressed(string button)
    // Connected gamepads (services/Gamepad; reading it also starts the helper).
    readonly property int pads: Gamepad.pads
    function pad(button) {
        if (button === "open") {
            toggle();
            return;
        }
        if (!open)
            return;
        padPressed(button);
    }
    function toggle() {
        open ? hide() : show();
    }

    // ── the game ──
    // The focused window when Dive opens (a game, or whatever was in front).
    property string gameId: ""
    property string gameName: ""
    property string gameIcon: ""
    function captureGame() {
        if (!ActiveWindow.present)
            return;
        gameId = ActiveWindow.appId;
        gameName = ActiveWindow.entry?.name || ActiveWindow.title || ActiveWindow.appId;
        gameIcon = ActiveWindow.entry ? Quickshell.iconPath(ActiveWindow.entry.icon || ActiveWindow.appId, true) : Quickshell.iconPath(ActiveWindow.appId, true);
    }

    // Play time: since the current game (the last app focused fullscreen) took the focus
    // fullscreen for the first time; another game starts it over.
    property string _playing: ""
    property real playStart: 0
    property real now: Date.now()
    readonly property real playedMs: playStart > 0 ? Math.max(0, now - playStart) : 0
    readonly property string playedText: playStart > 0 ? formatPlayed(playedMs) : ""
    function formatPlayed(ms) {
        const min = Math.floor(ms / 60000);
        if (min < 1)
            return I18n.tr("Just started");
        const h = Math.floor(min / 60), m = min % 60;
        return h > 0 ? (m > 0 ? I18n.tr("%1 h %2 min", h, m) : I18n.tr("%1 h", h)) : I18n.tr("%1 min", m);
    }
    function _notePlaying() {
        if (!ActiveWindow.fullscreen || ActiveWindow.appId === "" || ActiveWindow.appId === _playing)
            return;
        _playing = ActiveWindow.appId;
        playStart = Date.now();
        if (gameId === "")
            _applyProfile();
        now = playStart;
        breakTimer.restart();
    }
    Connections {
        target: ActiveWindow
        function onFullscreenChanged() { root._notePlaying(); }
        function onAppIdChanged() { root._notePlaying(); }
    }
    Component.onCompleted: _notePlaying()

    // The clock in the bar and the Status card: ticks only while something shows them.
    readonly property bool ticking: open || pinnedCards.length > 0
    Timer {
        running: root.ticking
        interval: Tokens.statsRefresh
        repeat: true
        triggeredOnStart: true
        onTriggered: root.now = Date.now()
    }

    // Break reminder: "Played 2 h" every dive-break-interval of one game (off by default).
    Timer {
        id: breakTimer
        running: root.options.breakReminder && root.playStart > 0
        interval: Math.max(1, root.options.breakMinutes) * 60000
        repeat: true
        onTriggered: Toasts.show({ text: I18n.tr("Played %1. Time for a break?", root.formatPlayed(Date.now() - root.playStart)), icon: "self_improvement" })
    }

    // ── cards ──
    // The cards of Phase 2a, in drawer order, with their default places (fractions of the
    // screen; the mockup's at 1280 × 800) and whether they start on.
    readonly property var cardIds: ["capture", "audio", "performance", "music", "note", "timer", "coral", "status", "clips", "crosshair", "window", "tasks"]
    readonly property var defaults: ({
        capture: { on: true, x: 0.031, y: 0.25 },
        audio: { on: true, x: 0.031, y: 0.425 },
        performance: { on: true, x: 0.719, y: 0.25 },
        music: { on: true, x: 0.719, y: 0.49 },
        note: { on: false, x: 0.375, y: 0.3 },
        timer: { on: true, x: 0.719, y: 0.675 },
        coral: { on: false, x: 0.375, y: 0.5 },
        status: { on: true, x: 0.031, y: 0.735 },
        clips: { on: false, x: 0.36, y: 0.25 },
        crosshair: { on: false, x: 0.36, y: 0.62 },
        window: { on: false, x: 0.36, y: 0.45 },
        tasks: { on: false, x: 0.36, y: 0.3 }
    })
    // The cards and crosshair in use: the game's profile's, else the default ones.
    readonly property var cards: profile?.cards ?? options.cards ?? {}
    function card(id) {
        return Object.assign({ on: false, pinned: false, x: 0.4, y: 0.4 }, defaults[id] ?? {}, cards[id] ?? {});
    }
    function _setCards(all) {
        if (profile)
            _setProfile(profileId, Object.assign({}, profile, { cards: all }));
        else
            options.cards = all;
    }
    function setCard(id, fields) {
        if (!cardIds.includes(id))
            return;
        const all = Object.assign({}, cards);
        all[id] = Object.assign(card(id), fields);
        _setCards(all);
    }
    function toggleCard(id) {
        const c = card(id);
        setCard(id, { on: !c.on, pinned: c.on ? false : c.pinned });
    }
    function togglePin(id) {
        setCard(id, { pinned: !card(id).pinned });
    }
    function resetPlaces() {
        const all = {};
        for (const id of cardIds) {
            const c = card(id);
            all[id] = Object.assign(c, { x: defaults[id].x, y: defaults[id].y });
        }
        _setCards(all);
    }
    readonly property var shownCards: cardIds.filter(id => { cards; return card(id).on; })
    readonly property var pinnedCards: cardIds.filter(id => { cards; return card(id).on && card(id).pinned; })

    // ── crosshair ──
    // Drawn at the screen's center while its card is on (and pinned, once Dive closes).
    readonly property var crosshair: Object.assign({ shape: "cross", color: "primary", scale: 1 }, options.crosshair ?? {}, profile?.crosshair ?? {})
    readonly property bool crosshairShown: { cards; const c = card("crosshair"); return c.on && (open || c.pinned); }
    function setCrosshair(fields) {
        const c = Object.assign({}, crosshair, fields);
        if (profile)
            _setProfile(profileId, Object.assign({}, profile, { crosshair: c }));
        else
            options.crosshair = c;
    }

    // ── profiles ──
    // Per game, by the window's class: the cards and their places, the crosshair, app
    // volumes and game mode. Used whenever that game is the one Dive is about.
    readonly property string profileId: gameId !== "" ? gameId : _playing
    readonly property var profile: profileId !== "" ? ((options.profiles ?? {})[profileId] ?? null) : null
    function _setProfile(id, p) {
        const all = Object.assign({}, options.profiles ?? {});
        if (p)
            all[id] = p;
        else
            delete all[id];
        options.profiles = all;
    }
    // Save what's in use now to this game.
    function saveProfile() {
        if (profileId === "")
            return;
        const volumes = {};
        for (const n of Audio.streams)
            if (n.audio)
                volumes[Audio.streamName(n)] = n.audio.volume;
        _setProfile(profileId, {
            name: gameName || profileId,
            cards: JSON.parse(JSON.stringify(cards)),
            crosshair: Object.assign({}, crosshair),
            gameMode: GameMode.active,
            volumes: volumes
        });
        Toasts.show({ text: I18n.tr("Saved to %1", gameName || profileId), icon: "sports_esports" });
    }
    // Forget this game's profile: the default cards and crosshair again.
    function useDefault() {
        if (profile)
            _setProfile(profileId, null);
    }
    // A game with a profile came in front: game mode, and its app volumes (once).
    function _applyProfile() {
        const p = profile;
        if (!p)
            return;
        if (p.gameMode && !GameMode.active)
            GameMode.enable();
        _volumesLeft = Object.assign({}, p.volumes ?? {});
        _applyVolumes();
    }
    property var _volumesLeft: ({})
    function _applyVolumes() {
        if (Object.keys(_volumesLeft).length === 0)
            return;
        const left = Object.assign({}, _volumesLeft);
        for (const n of Audio.streams) {
            const name = Audio.streamName(n);
            if (n.audio && left[name] !== undefined && n.ready) {
                n.audio.volume = left[name];
                delete left[name];
            }
        }
        _volumesLeft = left;
    }
    // Streams that show up later (the game starts its sound after a moment).
    Connections {
        target: Audio
        enabled: Object.keys(root._volumesLeft).length > 0
        function onStreamsChanged() { Qt.callLater(root._applyVolumes); }
    }
    onProfileIdChanged: _applyProfile()

    // ── pin a window ──
    // A window floated, pinned over every workspace and the game, at an opacity.
    function pinWindow(address, opacity) {
        const w = "address:" + address;
        if (Hyprland.usingLua) {
            Hyprland.dispatch(`hl.dsp.window.float({ action = "enable", window = "${w}" })`);
            Hyprland.dispatch(`hl.dsp.window.pin({ action = "enable", window = "${w}" })`);
        } else {
            Hyprland.dispatch(`setfloating ${w}`);
            Hyprland.dispatch(`pin ${w}`);
        }
        setWindowOpacity(address, opacity);
        Hyprland.refreshToplevels();
    }
    function unpinWindow(address) {
        const w = "address:" + address;
        if (Hyprland.usingLua)
            Hyprland.dispatch(`hl.dsp.window.pin({ action = "disable", window = "${w}" })`);
        else
            Hyprland.dispatch(`pin ${w}`);
        setWindowOpacity(address, 1);
        Hyprland.refreshToplevels();
    }
    // The opacity chosen for each pinned window (by address), while the shell runs.
    property var windowOpacity: ({})
    function setWindowOpacity(address, opacity) {
        const o2 = Object.assign({}, windowOpacity);
        o2[address] = opacity;
        windowOpacity = o2;
        const w = "address:" + address, o = Math.max(0.2, Math.min(1, opacity)).toFixed(2);
        Hyprland.dispatch(Hyprland.usingLua ? `hl.dsp.window.set_prop({ prop = "opacity", value = "${o}", window = "${w}" })`
            : `setprop ${w} alpha ${o}`);  // i18n: keep
    }

    // ── capture ──
    function screenshot() {
        hide();
        Screenshot.take("screen");
    }
    function record() {
        if (!Recording.active)
            hide();
        Recording.toggle(options.recordSound ? "sound" : "screen");
    }

    // The replay buffer: gpu-screen-recorder keeps the last replaySeconds in memory while
    // Dive's replay is on, and SIGUSR1 saves them to the recordings folder.
    // Checked once, when the shell starts.
    property bool hasReplay: false
    Process {
        running: true
        command: ["sh", "-c", "command -v gpu-screen-recorder >/dev/null"]
        onExited: code => root.hasReplay = code === 0
    }
    Component.onDestruction: if (replay.running) replay.signal(2)
    readonly property bool replayOn: options.replay && hasReplay
    Process {
        id: replay
        running: root.replayOn && root.screenName !== ""
        command: ["sh", "-c", 'mkdir -p "$1" && exec gpu-screen-recorder -w "$2" -f "$3" -r "$4" -c mp4 -a default_output -o "$1"',
            "reef-replay", Recording.folder, root.screenName, String(Config.options.recordings.fps), String(Math.max(5, root.options.replaySeconds))]
        stderr: StdioCollector {}
    }
    function saveReplay() {
        if (!replay.running)
            return;
        replay.signal(10);       // SIGUSR1: write the buffer out
        Toasts.show({ text: I18n.tr("Saved the last %1 s", options.replaySeconds), icon: "history" });
    }

    // ── note ──
    function setNote(text) {
        options.note = text;
    }
}
