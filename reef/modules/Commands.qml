import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Hyprland
import qs.services
import qs.modules.island
import qs.settings

// Entry points for keybinds and scripts; the actions themselves live in services/Actions.
//
//   Hyprland:  hl.bind("SUPER + V", hl.dsp.global("reef:clipboard"))   (see hypr/reef.lua)
//   Shell:     reef clipboard            (bin/reef: the CLI wraps these targets)
//              qs -c reef ipc call reef run clipboard
//              qs -c reef ipc call reef dev
Scope {
    id: root

    // Coral's wake word runs on its own once on (singletons start when first used).
    readonly property bool coralWake: CoralWake.on
    // Idle (lock, screens off, sleep) and apps following the scheme (kitty, GTK).
    readonly property bool idle: Idle.enabled
    readonly property bool appTheme: AppTheme.options.kitty || AppTheme.options.gtk
    // The keyboard layouts from Settings are applied to Hyprland from the start.
    readonly property bool keyboard: Keyboard.multiple
    // The login screen (SDDM) keeps a copy of the lock screen's look.
    readonly property bool greeterExport: GreeterExport.ready

    // A Config value by dotted path ("bar.unified"), for `reef config`.
    function _walk(path) {
        const parts = String(path).split(".").filter(p => p !== "");
        let obj = Config.options;
        for (let i = 0; i < parts.length - 1; i++) {
            obj = obj?.[parts[i]];
            if (obj === undefined || obj === null)
                return null;
        }
        return { obj: obj, key: parts[parts.length - 1] };
    }
    function _plain(v) {
        if (v === null || v === undefined || typeof v !== "object")
            return v;
        if (Array.isArray(v) || typeof v.length === "number")
            return Array.from(v).map(_plain);
        const out = {};
        for (const k of Object.keys(v))
            if (typeof v[k] !== "function" && !k.startsWith("objectName") && !k.endsWith("Changed"))
                out[k] = _plain(v[k]);
        return out;
    }

    IpcHandler {
        target: "reef"

        function run(name: string): string {
            if (!Actions.actions[name])
                return "unknown action; `reef actions` lists them";
            Actions.run(name);
            return "ok";
        }

        // Every action, one per line: "name<TAB>description".
        function actions(): string {
            return Object.keys(Actions.actions).sort().map(n => n + "\t" + Actions.actions[n][0]).join("\n");
        }

        // A setting, as JSON ("" for everything).
        function get(path: string): string {
            if (path === "")
                return JSON.stringify(root._plain(Config.options), null, 1);
            const w = root._walk(path);
            if (!w || !(w.key in w.obj))
                return "unknown setting";
            return JSON.stringify(root._plain(w.obj[w.key]), null, 1);
        }

        // Change a setting; the value is JSON (true, 3, "text", […]) or else plain text.
        function set(path: string, value: string): string {
            const w = root._walk(path);
            if (!w || !(w.key in w.obj) || typeof w.obj[w.key] === "function")
                return "unknown setting";
            let v;
            try {
                v = JSON.parse(value);
            } catch (e) {
                v = value;
            }
            const old = w.obj[w.key];
            if (old !== null && typeof old === "object" && !Array.isArray(old) && typeof old.length !== "number" && (typeof v !== "object" || v === null))
                return "that's a group of settings; set one of its keys";
            // A list setting given one value (qs ipc turns a one-item JSON list into its item):
            // a list of that one, not the value split into characters.
            if (old !== null && typeof old === "object" && typeof old.length === "number" && !Array.isArray(v))
                v = v === "" || v === null ? [] : [v];
            w.obj[w.key] = v;
            return "ok";
        }

        // Settings back to their defaults (Settings → About → Reset), then the shell reloads:
        // "all" (everything but you and your accounts) or top-level groups ("lock", "bar home").
        function reset(groups: string): string {
            const list = groups.split(/[\s,]+/).filter(g => g !== "");
            if (list.length === 0)
                return "say which: all, or groups like look, bar, home, lock, island";
            if (!(list.length === 1 && list[0] === "all")) {
                const bad = list.filter(g => g === "all" || !(g in Config.options) || typeof Config.options[g] === "function");
                if (bad.length > 0)
                    return "unknown group: " + bad.join(", ");
            }
            Config.reset(list);
            return "ok";
        }

        // A context menu at the focused screen's center: system, island, home, bar:<id>,
        // cay:<id> (the cay on its bar there, e.g. cay:clock).
        function menu(name: string): string {
            const sc = Quickshell.screens.find(x => x.name === Monitors.focused);
            if (!sc)
                return "no screen";
            const [kind, arg] = name.split(":");
            let model = null, opts = {};
            if (kind === "system")
                model = Menus.system();
            else if (kind === "island")
                model = Menus.island(sc.name);
            else if (kind === "bar" && arg)
                model = Menus.bar(arg, sc.name);
            else if (kind === "cay" && arg) {
                model = Menus.cay(arg, BarLayout.holder(sc.name, arg), sc.name);
                opts = { header: Menus.cayHeader(arg) };
            } else if (kind === "home") {
                Home.menuRequested(sc.name, arg ?? "");
                return "ok";
            }
            if (!model)
                return "unknown menu; try system, island, home, bar:<id> or cay:<id>";
            ContextMenus.showOn(sc.name, sc.width / 2, sc.height / 2, model, opts);
            return "ok";
        }

        // Open the Settings app, optionally on a page (look, displays, bar, sound, network,
        // bluetooth, coral, keyboard, power, accessibility, about).
        function settings(page: string): string {
            if (page !== "" && !SettingsState.pageById(page))
                return "unknown page; try " + SettingsState.pages.map(p => p.id).join(", ");
            Actions.openSettings(page);
            return "ok";
        }
        function closeSettings(): void {
            SettingsState.close();
        }

        // Toggle the M0 dev window.
        function dev(): void {
            Config.options.debug.devWindow = !Config.options.debug.devWindow;
        }

        // Service state as JSON, for debugging.
        function status(): string {
            return JSON.stringify({
                audio: { ready: Audio.ready, volume: Audio.volume, muted: Audio.muted, sink: Audio.sink?.description ?? null },
                mic: { source: Audio.source?.description ?? null, id: Audio.source?.id ?? null, ready: Audio.source?.ready ?? false, muted: Audio.micMuted, inputs: Audio.inputs.map(n => n.description) },
                network: { icon: Network.icon, label: Network.label },
                battery: { present: Battery.present, level: Battery.level, icon: Battery.icon, unplugged: Battery.unplugged, powerSaver: Battery.powerSaver },
                wallpaper: { path: Config.wallpaper, moving: Config.wallpaperMoving, image: Config.wallpaperImage, seed: Scheme.seed },
                monitors: { all: Monitors.names, focused: Monitors.focused, bar: Monitors.showing("bar"), island: Monitors.showing("island") },
                performance: { mode: Performance.options.mode, active: Performance.active, blur: Performance.blur, shapeMorphs: Performance.shapeMorphs, visualizer: Performance.visualizer, liveThumbnails: Performance.liveThumbnails },
                panels: { panel: PanelState.panel, menu: PanelState.menu, screen: PanelState.screenName },
                sounds: { player: Sounds.player, enabled: Config.options.sounds.enabled },
                media: { active: Media.active, title: Media.title, playing: Media.playing },
                workspaces: { focused: Workspaces.focusedId, all: Workspaces.all.map(w => w.id) },
                dock: Apps.dock.map(i => ({ id: i.id, entry: i.entry?.id ?? null, icon: i.entry?.icon ?? null, running: i.running, focused: i.focused })),
                pinned: Apps.pinnedIds,
                calendar: { sources: Calendar.sources, events: Calendar.events.length, next: Calendar.next?.title ?? null, soon: Calendar.soon?.title ?? null },
                notifications: { count: Notifications.count, dnd: Notifications.dnd, popup: Notifications.popup?.summary ?? null },
                activities: IslandState.activities,
                island: { places: IslandState.places, notchSides: IslandState.notchSides, topSpans: IslandState.topSpans, occupied: ScreenOccupancy.rects }
            }, null, 1);
        }

        // Start a countdown: "5m", "90s", "1h30m", "4:12".
        function timer(duration: string): string {
            const s = Countdown.parse(duration);
            if (s <= 0)
                return "couldn't read that duration";
            Countdown.start(s, "Timer");
            return "ok";
        }

        function timerCancel(): void {
            Countdown.cancel();
        }

        function toast(text: string): void {
            Toasts.show({ text: text, icon: "info" });
        }

        // Play one of Reef's sounds (lock, unlock, power, island, shelf, listen, reply,
        // notification), as its own settings allow.
        function sound(name: string): string {
            if (!Sounds.categories[name])
                return "unknown sound";
            Sounds.play(name);
            return Sounds._checked && Sounds.player === "" ? "no player (pw-play or paplay)" : "ok";
        }

        // Regenerate the color scheme from the current wallpaper/static color.
        function scheme(): string {
            Scheme.regenerate();
            return Scheme.lastError || "ok";
        }
    }

    IpcHandler {
        target: "island"

        function open(tab: string): void {
            IslandState.open(tab || "now");
        }
        function close(): void {
            IslandState.close();
        }
        function toggle(): void {
            IslandState.toggle();
        }
        // Put the secondary live activity on the main Island.
        function swap(): void {
            IslandState.swap();
        }

        // Dev aid: toggle an activity on to see how it looks (e.g. "charging", "bluetooth").
        function simulate(key: string): string {
            if (!IslandState.isActivity(key))
                return "activities: " + IslandState.all.map(a => a.key).join(", ");
            IslandState.simulate(key);
            return IslandState.simulated[key] ? "on" : "off";
        }
    }

    IpcHandler {
        target: "lock"

        function lock(): void { Lock.lock(); }
        // Show the lock screen without locking (Escape closes it).
        function preview(): void { Lock.showPreview(!Lock.preview); }
        // Write the login screen's copy of the look now (`reef greeter sync`).
        function greeter(): string {
            GreeterExport.exportNow();
            return GreeterExport.dir;
        }
    }

    // First run: `reef welcome` (the welcome again) and `reef welcome tour` (the coach marks).
    IpcHandler {
        target: "welcome"

        function open(): void {
            FirstRun.welcome();
        }
        function tour(): void {
            FirstRun.tour();
        }
    }

    // Coral: `coral ask "what's using my battery?"` asks and opens the Island on the
    // answer; `coral stop` stops a reply, `coral clear` starts a new conversation.
    IpcHandler {
        target: "coral"

        function ask(text: string): void {
            Coral.ask(text);
            Actions.islandRequested("coral");
        }
        function open(): void { Actions.islandRequested("coral"); }
        function app(): void { Coral.openApp(); }
        function models(): void {
            Coral.appPage = "models";
            Coral.openApp();
        }
        function dashboard(): void {
            Coral.appPage = "dashboard";
            Coral.openApp();
        }
        function images(): void {
            Coral.appPage = "images";
            Coral.openApp();
        }
        function extensions(): void {
            Coral.appPage = "extras";
            Coral.openApp();
        }
        function scheduled(): void {
            Coral.appPage = "jobs";
            Coral.openApp();
        }
        // A new session in a folder, in the app.
        function work(folder: string): void {
            Coral.appPage = "chat";
            Coral.newChat(folder);
            Coral.openApp();
        }
        function closeApp(): void { Coral.appOpen = false; }
        function voice(): void { CoralVoice.start(); }
        function stop(): void {
            CoralVoice.cancel();
            Coral.stop();
        }
        function clear(): void { Coral.clear(); }
    }

    // Music: reef music [now|lyrics|songs|albums|artists|close|status]
    IpcHandler {
        target: "music"

        function open(page: string): void { Media.open(page); }
        function close(): void { Media.close(); }
        function toggle(): void { Media.toggle(); }
        function status(): string {
            return JSON.stringify({ open: Media.appOpen, page: Media.page, player: Media.player?.identity ?? null, players: Media.players.map(p => p.identity), library: { loaded: MusicLibrary.loaded, tracks: MusicLibrary.tracks.length, albums: MusicLibrary.albums.length, playing: MusicLibrary.nowPath }, title: Media.title, artist: Media.artist, artAccent: Media.artAccent, artTint: Media.artTint });
        }
    }

    // Notes: reef notes [new|open <file>|close|status]
    IpcHandler {
        target: "notes"

        function open(file: string): void { Notes.open(file); }
        function newNote(): void { Notes.open("new"); }
        function close(): void { Notes.close(); }
        function toggle(): void { Notes.appOpen ? Notes.close() : Notes.open(""); }
        function status(): string {
            return JSON.stringify({ open: Notes.appOpen, folder: Notes.folder, notes: Notes.notes.length, view: Notes.view, current: Notes.current, pins: Notes.pins });
        }
    }

    // Photos: reef photos [folder|file] | close | refresh | undo | status
    IpcHandler {
        target: "photos"
        function open(target: string): void { Photos.open(target); }
        function close(): void { Photos.close(); }
        function toggle(): void { Photos.appOpen ? Photos.close() : Photos.open(""); }
        function refresh(): void { Photos.refresh(); }
        function undo(): void { Photos.undo(); }
        function status(): string {
            return JSON.stringify({
                open: Photos.appOpen, view: Photos.view, album: Photos.album, loaded: Photos.loaded,
                files: Photos.files.length, shown: Photos.shown.length, albums: Photos.albums.map(a => a.path),
                roots: Photos.roots, selected: Photos.selected.length, undo: Photos.undoStack.length
            });
        }
    }

    // Calendar: reef calendar [month|week|agenda] [YYYY-MM-DD|today|tomorrow] | close | refresh | status
    IpcHandler {
        target: "calendar"
        function open(view: string, day: string): void { Calendar.open(view, day); }
        function close(): void { Calendar.close(); }
        function toggle(): void { Calendar.appOpen ? Calendar.close() : Calendar.open("", ""); }
        function refresh(): void { Calendar.refresh(); }
        function status(): string {
            return JSON.stringify({
                open: Calendar.appOpen, view: Calendar.view, date: Qt.formatDate(Calendar.focusDate, "yyyy-MM-dd"),
                calendars: Calendar.calendars.map(c => ({ id: c.id, name: c.name, readOnly: c.readOnly, hidden: Calendar.isHidden(c.id), color: c.color, error: c.error ?? "" })),
                events: Calendar.events.length, personal: Calendar.personal.events.length,
                next: Calendar.next ? { title: Calendar.next.title, start: Calendar.next.start.toISOString() } : null
            });
        }
    }

    // Clock: reef clock [alarms|timers|stopwatch|world|close|alarm <HH:MM> [label]|ring|stop|snooze|status]
    IpcHandler {
        target: "clock"

        function open(page: string): void { Clock.open(page); }
        function close(): void { Clock.close(); }
        function toggle(): void { Clock.appOpen ? Clock.close() : Clock.open(""); }
        // A new alarm at HH:MM (24 h), on, ringing once.
        function alarm(time: string, label: string): string {
            const m = String(time).trim().match(/^(\d{1,2}):(\d{2})$/);
            if (!m || Number(m[1]) > 23 || Number(m[2]) > 59)
                return "use HH:MM, like 07:30";
            Clock.addAlarm({ hour: Number(m[1]), minute: Number(m[2]), label: label ?? "" });
            return "ok";
        }
        // Rings now, to hear and see it (a test alarm).
        function ring(): void { Clock.ring("alarm", "", "Test alarm", Clock.timeText(new Date().getHours(), new Date().getMinutes())); }
        function stop(): void { Clock.stop(); }
        function snooze(): void { Clock.snooze(); }
        function status(): string {
            return JSON.stringify({
                open: Clock.appOpen, page: Clock.page,
                alarms: Clock.alarms.map(a => ({ time: Clock.timeText(a.hour, a.minute), label: a.label, days: Clock.daysText(a.days), on: a.on, next: a.next ? new Date(a.next).toISOString() : null })),
                next: Clock.nextText,
                timers: Countdown.timers.map(t => ({ name: t.name, state: t.state, left: Countdown.format(Countdown.remainingOf(t)) })),
                stopwatch: { running: Stopwatch.running, elapsed: Stopwatch.formatPrecise(Stopwatch.elapsedNow()), laps: Stopwatch.laps.length },
                ringing: Clock.ringing, cities: Clock.cities.map(c => c.name)
            });
        }
    }

    // Task Manager: reef taskmanager [open [page]|close|toggle]
    IpcHandler {
        target: "taskmanager"

        function open(page: string): void { TaskManager.open(page); }
        function close(): void { TaskManager.close(); }
        function toggle(): void { TaskManager.toggle(); }
    }

    // Weather: reef weather [city|close|refresh|scene <scene> [hh:mm] [wind]|scene off|status]
    IpcHandler {
        target: "weather"

        function open(city: string): void { Weather.open(city); }
        function close(): void { Weather.close(); }
        function toggle(): void { Weather.appOpen ? Weather.close() : Weather.open(""); }
        function refresh(): void { Weather.refresh(); }
        // Debug: force a scene (and the time of day, and the wind in km/h) until "off", so
        // every scene can be reviewed: scene rain 17:30 40.
        function scene(scene: string, time: string, wind: string): string {
            return Weather.force(scene, time, wind);
        }
        function status(): string {
            const c = Weather.currentCity, r = Weather.readingOf(c);
            return JSON.stringify({
                open: Weather.appOpen, cities: Weather.cities.map(x => x.name), home: Weather.homeCity?.name ?? null,
                current: c?.name ?? null, temperature: r ? Weather.temp(r.current.tempC) : null,
                scene: c ? Weather.sceneOf(c, r, Date.now()).scene : null, forced: Weather.forced, error: Weather.error
            });
        }
    }

    // Dive, the game overlay: reef dive [open|close|card <id> on|off|toggle|pin|unpin|game-mode|library|pad <button>|replay|status]
    IpcHandler {
        target: "dive"

        function toggle(): void { Dive.toggle(); }
        function open(): void { Dive.show(); }
        function close(): void { Dive.hide(); }
        function card(id: string, state: string): void {
            const c = Dive.card(id);
            if (state === "on" || state === "off")
                Dive.setCard(id, { on: state === "on" });
            else if (state === "pin" || state === "unpin")
                Dive.setCard(id, { on: c.on || state === "pin", pinned: state === "pin" });
            else
                Dive.toggleCard(id);
        }
        function replay(): void { Dive.saveReplay(); }
        function gameMode(): void { GameMode.toggle(); }
        function library(): void { Dive.openLibrary(); }
        function pad(button: string): void { Dive.pad(button); }
        function saveProfile(): void { Dive.saveProfile(); }
        function status(): string {
            return JSON.stringify({ open: Dive.open, screen: Dive.screenName, game: Dive.gameName, played: Dive.playedText,
                cards: Dive.shownCards, pinned: Dive.pinnedCards, replay: Dive.replayOn, gameMode: GameMode.active,
                profile: Dive.profile ? Dive.profileId : "", pads: Dive.pads, grab: Gamepad.grab });
        }
    }

    IpcHandler {
        target: "stopwatch"

        function start(): void { Stopwatch.start(); }
        function pause(): void { Stopwatch.pause(); }
        function toggle(): void { Stopwatch.toggle(); }
        function lap(): void { Stopwatch.lap(); }
        function reset(): void { Stopwatch.reset(); }
    }

    IpcHandler {
        target: "keepAwake"

        // "30m", "2h", or "" to stay awake until turned off.
        function on(duration: string): void {
            KeepAwake.enable(Countdown.parse(duration || "0") / 60);
        }
        function off(): void { KeepAwake.disable(); }
        function toggle(): void { KeepAwake.toggle(0); }
    }

    IpcHandler {
        target: "panel"

        // "controlCenter", "search", "overview", "editMode", "power", "calendar", "wifi",
        // "bluetooth", "audio"
        function toggle(name: string): void { PanelState.toggle(name); }
        function open(name: string): void { PanelState.open(name); }
        function close(): void { PanelState.closeAll(); }
        // The control center in its edit state (edit mode's Control center section).
        function edit(): void { PanelState.editControlCenter(); }
        function current(): string { return PanelState.panel; }
    }

    // Edit mode's island, opened at a section: "" (its row), "home", "controlCenter", "bar"
    // or "wallpaper" (the wallpaper switcher).
    IpcHandler {
        target: "editMode"

        function open(section: string): void { PanelState.edit(section); }
        function close(): void {
            if (PanelState.panel === "editMode")
                PanelState.closeAll();
        }
        function section(): string { return PanelState.panel === "editMode" ? PanelState.editSection : ""; }
    }

    IpcHandler {
        target: "search"

        // Open search, optionally with text in the field ("=2+2", ">htop", "/").
        function open(text: string): void { PanelState.openSearch(text); }
        function toggle(): void { PanelState.toggle("search"); }
    }

    IpcHandler {
        target: "keyboard"

        function next(): void { Keyboard.next(); }
        function select(index: int): void { Keyboard.select(index); }
        function current(): string { return Keyboard.layout; }
        // The configured layouts, one per line: "us" or "us(intl)".
        function list(): string {
            const l = Keyboard.configured.length > 0 ? Keyboard.configured : Keyboard.codes.map(c => ({ layout: c, variant: "" }));
            return l.map(x => x.layout + (x.variant ? "(" + x.variant + ")" : "")).join("\n");
        }
        function add(layout: string, variant: string): void { Keyboard.add(layout, variant); }
        function remove(index: int): void { Keyboard.remove(index); }
    }

    IpcHandler {
        target: "record"

        // mode: screen | sound | region
        function start(mode: string): string {
            if (Recording.active)
                return "already recording";
            Recording.toggle(mode || "screen");
            return "ok";
        }
        function stop(): string {
            if (!Recording.active)
                return "not recording";
            Recording.stop();
            return "ok";
        }
        function toggle(mode: string): void { Recording.toggle(mode || "screen"); }
        function status(): string { return Recording.active ? "recording " + Recording.text : "idle"; }
    }

    IpcHandler {
        target: "screenshot"

        // mode: region | screen | window
        function take(mode: string): void {
            if (!mode || mode === "region")
                Screenshot.region();
            else
                Screenshot.take(mode);
        }
    }

    IpcHandler {
        target: "audio"

        // Percent: "40", "+5", "-5".
        function volume(level: string): string {
            if (level !== "") {
                const n = Number(level.replace("%", ""));
                if (isNaN(n))
                    return "not a number";
                Audio.setVolume(/^[+-]/.test(level) ? Audio.volume + n / 100 : n / 100);
            }
            return Math.round(Audio.volume * 100) + (Audio.muted ? "% (muted)" : "%");
        }
        function mute(): string {
            Audio.toggleMute();
            return Audio.muted ? "muted" : "unmuted";
        }
        function micMute(): string {
            Audio.toggleMicMute();
            return Audio.micMuted ? "muted" : "unmuted";
        }
    }

    IpcHandler {
        target: "brightness"

        function set(level: string): string {
            if (!Brightness.available)
                return "no backlight";
            if (level !== "") {
                const n = Number(level.replace("%", ""));
                if (isNaN(n))
                    return "not a number";
                /^[+-]/.test(level) ? Brightness.step(n / 100) : Brightness.set(n / 100);
            }
            return Math.round(Brightness.level * 100) + "%";
        }
    }

    IpcHandler {
        target: "media"

        function toggle(): void { Media.togglePlaying(); }
        function next(): void { Media.next(); }
        function previous(): void { Media.previous(); }
        function stop(): void { Media.stop(); }
        function status(): string {
            return Media.active ? `${Media.playing ? "playing" : "paused"}: ${Media.title}${Media.artist ? " · " + Media.artist : ""}` : "nothing playing";
        }
    }

    IpcHandler {
        target: "look"

        function wallpaper(path: string): string {
            if (path !== "")
                Config.options.look.wallpaper = path;
            return Config.wallpaper;
        }
        // auto | light | dark
        function theme(mode: string): string {
            if (["auto", "light", "dark"].includes(mode))
                Config.options.look.theme = mode;
            return Config.options.look.theme;
        }
        function nightLight(): string {
            NightLight.toggle();
            return NightLight.enabled ? "on" : "off";
        }
        // The home logo: reef | distro | an image's path ("" asks with the file chooser).
        function logo(choice: string): string {
            if (choice === "reef" || choice === "distro") {
                Config.options.look.homeLogo = choice;
            } else if (choice !== "") {
                Config.options.look.homeLogoPath = choice;
                Config.options.look.homeLogo = "custom";
            } else {
                FilePicker.open({ title: I18n.tr("Choose a logo"), images: true }, paths => {
                    Config.options.look.homeLogoPath = paths[0];
                    Config.options.look.homeLogo = "custom";
                });
            }
            return Config.options.look.homeLogo;
        }
    }

    IpcHandler {
        target: "home"

        // On the focused monitor.
        function add(kind: string): string {
            if (!Home.kinds.includes(kind))
                return "widgets: " + Home.kinds.join(", ");
            Home.place(Monitors.focused, kind);
            return "ok";
        }
        function list(): string {
            return Home.layout(Monitors.focused).map(w => `${w.id}\t${w.kind}\t${w.size ?? "medium"}`).join("\n");
        }
        function remove(id: string): void { Home.remove(Monitors.focused, id); }
        // small | medium | large
        function size(id: string, size: string): void { Home.setSize(Monitors.focused, id, size); }
        function reset(): void { Home.reset(Monitors.focused); }
        // The home menu, at the middle of the screen (or a widget's, by id).
        function menu(id: string): void { Home.menuRequested(Monitors.focused, id); }
    }

    // The Store: reef store [presets|wallpapers|mods|installed|close|back|keep]
    IpcHandler {
        target: "store"

        function open(page: string): void {
            Store.open(({ presets: "preset", wallpapers: "wallpaper", mods: "mod", installed: "installed" })[page] ?? "");
        }
        function toggle(): void { Actions.run("store"); }
        function close(): void { Store.close(); }
        // While a preset is being tried.
        function back(): void { if (Store.trying !== "") Store.goBack(); }
        function keep(): void { if (Store.trying !== "") Store.keep(); }
    }

    IpcHandler {
        target: "mods"

        // Reads the folder (what the other calls work on).
        function refresh(): void { Mods.refresh(); }
        function list(): string {
            return Mods.found.map(m => `${m.id}\t${Mods.active.some(a => a.id === m.id) ? "on" : "off"}\t${Mods.errors[m.id] ?? Mods.blocked(m)}`).join("\n");
        }
        function enable(id: string): string { return _set(id, true); }
        function disable(id: string): string { return _set(id, false); }
        function _set(id: string, on: bool): string {
            const m = Mods.byId(id);
            if (!m && on)
                return "no mod called " + id;
            if (on && Mods.blocked(m) !== "")
                return Mods.blocked(m);
            Mods.setEnabled(id, on);
            return "ok";
        }
        function remove(id: string): string {
            if (!Mods.byId(id))
                return "no mod called " + id;
            Mods.remove(id);
            return "ok";
        }
        // Every mod off until Reef restarts, or back on.
        function safe(on: bool): void { Mods.safe = on; }
    }

    IpcHandler {
        target: "calc"

        function evaluate(expression: string): string {
            const v = Calculator.evaluate(expression);
            return v === null ? "couldn't work that out" : Calculator.format(v);
        }
    }

    // The workspace overview: `overview go 3` goes to workspace 3 the way Enter on its card
    // does (the overview must be open).
    IpcHandler {
        target: "overview"

        function go(id: int): void { PanelState.overviewGoRequested(id); }
        function select(id: int): void { PanelState.overviewWorkspace = id; }
    }

    IpcHandler {
        target: "focus"

        function start(minutes: string): void { Focus.start(Number(minutes) || 0); }
        function stop(): void { Focus.stop(); }
        function toggle(): void { Focus.toggle(); }
    }

    IpcHandler {
        target: "notifications"

        function dnd(): string {
            Notifications.setDnd(!Notifications.dnd);
            return Notifications.dnd ? "on" : "off";
        }
        function clear(): void { Notifications.clearAll(); }
    }

    Connections {
        target: Focus
        function onPhaseEnded(phase) {
            if (phase === "focus")
                Toasts.show({ text: I18n.tr("Focus session done"), icon: "self_improvement", action: I18n.tr("Take a break"), onAction: () => Focus.startBreak() });
            else
                Toasts.show({ text: I18n.tr("Break's over"), icon: "local_cafe", action: I18n.tr("Focus again"), onAction: () => Focus.start(0) });
        }
    }

    // A finished timer rings (services/Clock).

    Variants {
        model: Actions.shortcuts
        GlobalShortcut {
            required property string modelData
            appid: "reef"
            name: modelData
            description: Actions.actions[modelData][0]
            onPressed: Actions.run(modelData)
        }
    }

    // Dictation (hypr/reef.lua binds Super+K's press and release to this): held, it listens
    // until let go; tapped, until pressed again.
    GlobalShortcut {
        appid: "reef"
        name: "dictate"
        description: "Dictation: hold to talk, tap to keep listening"     // i18n: keep
        onPressed: Dictation.pressed()
        onReleased: Dictation.released()
    }

    // Holding Super (hypr/reef.lua binds Super's press to this): the Navigator shows the
    // workspaces while it's held.
    GlobalShortcut {
        appid: "reef"
        name: "superHold"
        description: "Hold Super to see the workspaces"     // i18n: keep
        onPressed: PanelState.superDown()
        onReleased: PanelState.superUp()
    }

    IpcHandler {
        target: "superHold"

        function down(): void { PanelState.superDown(); }
        function up(): void { PanelState.superUp(); }
    }
}
