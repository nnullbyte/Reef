pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io

// User settings, backed by ~/.config/reef/config.json.
// Missing keys fall back to the defaults below; the file is created on first run
// and reloaded live when it changes on disk. Change a value from QML with
// `Config.options.motion.speed = 1.5` and it is written back automatically.
Singleton {
    id: root

    readonly property string configHome: Quickshell.env("XDG_CONFIG_HOME") || (Quickshell.env("HOME") + "/.config")
    readonly property string cacheHome: Quickshell.env("XDG_CACHE_HOME") || (Quickshell.env("HOME") + "/.cache")
    readonly property string dir: configHome + "/reef"
    readonly property string path: dir + "/config.json"
    readonly property string cacheDir: cacheHome + "/reef"   // FileView creates it on first write
    readonly property string dataDir: (Quickshell.env("XDG_DATA_HOME") || Quickshell.env("HOME") + "/.local/share") + "/reef"

    // The wallpaper in use: look.wallpaper, or Reef's own when none is chosen (a fresh
    // install starts from it, so the desktop and its colors are never blank).
    readonly property string defaultWallpaper: Quickshell.shellPath("assets/wallpapers/reef.png")
    readonly property string wallpaper: adapter.look.wallpaper !== "" ? adapter.look.wallpaper : defaultWallpaper
    // A moving wallpaper (a video, or a GIF): Reef plays it (modules/home/Wallpaper), and
    // everything that needs a picture (the colors, the lock and login screens, the overview,
    // previews) uses its still frame, wallpaperImage, made by WallpaperPreview ("" until then).
    readonly property bool wallpaperMoving: /\.(mp4|webm|mkv|mov|m4v|avi|ogv|gif)$/i.test(wallpaper)
    property string wallpaperStill: ""
    readonly property string wallpaperImage: wallpaperMoving ? wallpaperStill : wallpaper

    readonly property alias options: adapter
    // True once settings are usable: the file was read, or it was missing and defaults were written.
    readonly property bool loaded: _ready
    property bool _ready: false

    // Per-monitor settings: defaults merged with config.monitors[<output name>].
    function monitor(name) {
        const m = adapter.monitors?.[name] ?? {};
        return {
            showBar: m.showBar ?? true,
            // the Island: off everywhere with island.enabled, else per monitor
            showIsland: adapter.island.enabled && (m.showIsland ?? true),
            showCorners: m.showCorners ?? true,
            showWidgets: m.showWidgets ?? true,
            // the visualizer strip under the main bar (visualizer.underBar unless set here)
            barVisualizer: m.barVisualizer ?? adapter.visualizer.underBar,
            // bottom | top | left | right
            barPosition: ["bottom", "top", "left", "right"].includes(m.barPosition) ? m.barPosition : "bottom",
            // island | notch (Settings → Bar & Island; a monitor may override it)
            islandStyle: m.islandStyle === "island" || m.islandStyle === "notch" ? m.islandStyle : adapter.island.style,
            // left | center | right: where the Island rests when nothing's in its way (island.position)
            islandPosition: ["left", "center", "right"].includes(m.islandPosition) ? m.islandPosition : adapter.island.position,
            disabled: m.disabled ?? false       // turned off (services/Displays)
        };
    }

    // Home widgets on a monitor: [{ id, kind, x, y }] (x, y from the free desktop's
    // top-left). null until edit mode saves a layout there; the default layout is used.
    function widgets(name) {
        return adapter.home.layouts?.[name] ?? null;
    }

    function setWidgets(name, list) {
        const all = Object.assign({}, adapter.home.layouts);
        all[name] = list;
        adapter.home.layouts = all;
    }

    function setMonitor(name, key, value) {
        const all = Object.assign({}, adapter.monitors);
        all[name] = Object.assign({}, all[name] ?? {}, { [key]: value });
        adapter.monitors = all;
    }

    // Settings → About → Reset: takes `groups` (top-level keys, or ["all"]: everything but who
    // you are and your accounts) out of the file, then reloads the shell so they start from
    // their defaults. Nothing is written back meanwhile, so the old values can't return.
    property bool resetting: false
    function reset(groups) {
        if (resetting)
            return;
        resetting = true;
        resetProc.command = ["python3", "-I", Quickshell.shellPath("scripts/reset-config.py"), path].concat(groups);
        resetProc.running = true;
    }
    Process {
        id: resetProc
        onExited: code => {
            if (code === 0) {
                Quickshell.reload(true);
            } else {
                console.warn("Config: reset failed");
                root.resetting = false;
            }
        }
    }

    // Several settings changed in one write, for the same reason as _migrate's.
    function batch(change) {
        _migrating = true;
        change();
        _migrating = false;
        file.writeAdapter();
    }

    // Brings an older config up to date, in one write (so the file watcher's reload can't
    // undo half of it). layoutVersion 2: three cay zones ("start | center | end"), the
    // Workspaces and Spotlight cays listed only when shown, and the clock its own cay
    // (docked before Status, where it was).
    property bool _migrating: false
    function _migrate() {
        const bar = adapter.bar;
        if (bar.layoutVersion >= 4)
            return;
        _migrating = true;
        if (bar.layoutVersion < 2)
            _migrateZones(bar);
        // layoutVersion 3: the bar is the first of the bar's components (BarLayout), holding
        // its cays and its unified look. Its edge stays per monitor (barPosition).
        if (Array.from(bar.components ?? []).length === 0)
            bar.components = [{
                    id: "main", preset: "bar", width: "full", align: "center",
                    attach: bar.unified ? "attached" : "floating", style: bar.unified ? "unified" : "separate",
                    surface: "theme", visibility: "always", reserve: true, cays: Array.from(bar.cays)
                }];
        // layoutVersion 4: the Date cay is part of the Clock cay (clockShow), and every
        // component keeps its own edge, the main bar's per monitor in `edges`.
        _migrateClock(bar);
        _migrateEdges(bar);
        bar.layoutVersion = 4;
        _migrating = false;
        file.writeAdapter();
    }
    function _migrateClock(bar) {
        let show = bar.clockDate ? "both" : "time";
        const list = Array.from(bar.components ?? []).map(c => {
            const cays = Array.from(c.cays ?? []);
            const d = cays.indexOf("date");
            if (d < 0)
                return c;
            const hasClock = Array.from(bar.components).some(x => Array.from(x.cays ?? []).includes("clock"));
            if (hasClock) {
                cays.splice(d, 1);
                show = "both";
            } else {
                cays[d] = "clock";
                show = "date";
            }
            return Object.assign({}, c, { cays: cays });
        });
        bar.components = list;
        bar.clockShow = show;
    }
    function _migrateEdges(bar) {
        const list = Array.from(bar.components ?? []);
        if (list.length === 0 || list[0].edges)
            return;
        const edges = {};
        for (const name in adapter.monitors ?? {})
            if (adapter.monitors[name].barPosition)
                edges[name] = adapter.monitors[name].barPosition;
        list[0] = Object.assign({}, list[0], { edge: list[0].edge ?? "bottom", edges: edges });
        bar.components = list;
    }
    function _migrateZones(bar) {
        let list = Array.from(bar.cays);
        if (!bar.workspacesCay)
            list = list.filter(id => id !== "workspaces");
        if (!bar.showSpotlight)
            list = list.filter(id => id !== "spotlight");
        const gaps = list.filter(id => id === "|").length;
        if (gaps === 0)
            list.push("|", "|");
        else if (gaps === 1)
            list.splice(list.indexOf("|") + 1, 0, "|");
        if (!list.includes("clock") && list.includes("status"))
            list.splice(list.indexOf("status"), 0, "clock");
        bar.cays = list;
        bar.layoutVersion = 2;
    }

    FileView {
        id: file
        path: root.path
        watchChanges: true
        atomicWrites: true
        printErrors: false          // load failures are handled below
        onFileChanged: if (!root.resetting) reload()
        onLoaded: {
            // A config from before first run existed: those people know their way round.
            if (adapter.firstRun.version < 1) {
                root._migrating = true;     // one write, not one per field
                adapter.firstRun.welcomed = true;
                adapter.firstRun.toured = true;
                adapter.firstRun.version = 1;
                root._migrating = false;
                writeAdapter();
            }
            root._migrate();
            root._ready = true;
        }
        onAdapterUpdated: if (!root._migrating && !root.resetting) writeAdapter()
        onLoadFailed: error => {
            if (error === FileViewError.FileNotFound) {
                adapter.firstRun.version = 1;
                root._migrate();
                writeAdapter();
                root._ready = true;
            } else {
                console.warn("Config: could not read", root.path, "-", FileViewError.toString(error));
                root._ready = true; // run on defaults
            }
        }

        JsonAdapter {
            id: adapter

            // Language and region (Settings → Language): "system" follows $LANG when Reef has
            // that language (reef/i18n/<code>.json), else English; or a code ("en", "es").
            property JsonObject region: JsonObject {
                property string language: "system"
            }

            // First run (services/FirstRun): the welcome and the coach marks. version 0 is a
            // config from before first run existed: it's marked done once and never welcomed.
            property JsonObject firstRun: JsonObject {
                property int version: 0
                property bool welcomed: false
                property bool toured: false
            }

            // Settings → Look
            property JsonObject look: JsonObject {
                property string palette: "wallpaper"     // wallpaper | a classic palette id from tokens (gruvbox, catppuccin, …)
                property string colorfulness: "tinted"   // monochrome | neutral | tinted | vivid | deep (wallpaper palette only)
                property string theme: "dark"            // auto | light | dark
                property string autoLightAt: "07:00"     // used when theme is auto
                property string autoDarkAt: "19:00"
                property string transparency: "solid"    // solid | frosted
                property string shape: "rounded"         // rounded | squared (every radius at most radius-squared)
                property string staticColor: ""          // a hex seed; empty = from the wallpaper
                property string wallpaper: ""            // image path the scheme is generated from
                property string wallpaperFolder: ""      // the wallpaper switcher's pictures; "" = the wallpaper's own folder
                property string font: "google-sans"      // google-sans | space-grotesk | space-mono | custom (Type.qml)
                property string fontFamily: ""           // custom: any installed font family's name
                property string homeLogo: "reef"         // reef | distro | custom
                property string homeLogoPath: ""
                property bool drawWallpaper: true        // Reef draws the wallpaper itself (off: another program does)
                // A moving wallpaper pauses (besides the lock and Performance mode): "windows" while
                // windows are open on its monitor, "fullscreen" only under a fullscreen one, or "never".
                property string motionPause: "windows"
                property bool themeHyprland: true        // Hyprland's borders follow the scheme (Reef's Hyprland config)
                property bool frostedApps: true          // with Frosted transparency, app windows see-through over the blur too (Hyprland)
                property bool tintIcons: false           // app icons drawn only in the scheme's colors (components/AppIcon)
            }

            // Settings → Look → Menus: right-click menus everywhere (components/ContextMenu).
            property JsonObject menus: JsonObject {
                property bool icons: true                // an icon before each row's label
                property bool compact: false             // context-menu-row-compact rows
            }

            // Settings → Scale (multipliers on the tokens)
            property JsonObject scale: JsonObject {
                property real zoom: 1                    // the whole shell: sizes, spacing, corners and text
                property real text: 1
                property real spacing: 1
                property real corners: 1
            }

            // Settings → Motion
            property JsonObject motion: JsonObject {
                property bool reduceMotion: false
                property real speed: 1                   // animation speed multiplier; 2 = twice as fast
                property bool islandHoverReveal: true
            }

            // Settings → Power & performance
            property JsonObject performance: JsonObject {
                // Performance mode turns off the heavy effects below at once (Performance.qml):
                // off | battery (while on battery or in Power saver) | on
                property string mode: "off"
                property bool blur: true
                property bool shapeMorphs: true          // false = crossfade instead of morphing
                property bool visualizer: true           // cava-driven waveforms (Island, Pearl)
                property int visualizerFps: 30
                property bool liveThumbnails: true       // overview/switcher windows update live; off = one still frame
            }

            // Settings → Sound
            property JsonObject audio: JsonObject {
                property bool headsetSwitch: true        // choosing a Bluetooth headset's mic switches it to headset mode (and back)
            }

            // The visualizer (the Visualizer home widget and the strip under the bar).
            property JsonObject visualizer: JsonObject {
                property bool underBar: false            // a strip along the inner side of the main bar (per monitor: Displays)
                property string layer: "desktop"         // desktop (behind windows) | above (over windows)
                property string style: "bars"            // bars | mirror | wave
                property string color: "primary"         // primary | secondary | tertiary | surface | artwork (the album art's color)
                property real opacity: 0.85              // 0.2–1: how see-through the bars are
            }

            // Settings → Sound → Sounds (DESIGN.md § 8): short, soft UI sounds. Never on hover.
            property JsonObject sounds: JsonObject {
                property bool enabled: true              // the master toggle
                property real volume: 0.6                // 0–1, on top of the output's volume
                property bool lock: true                 // lock and unlock
                property bool power: true                // the power actions open
                property bool island: true               // the Island expands
                property bool shelf: true                // something lands on the Shelf
                property bool coralListen: true          // Coral starts listening
                property bool coralReply: true           // Coral finishes a reply
                property bool notification: true        // a notification arrives (never with Do not disturb)
                property bool typing: true               // a mechanical key per character typed into the shell's text fields
                property bool clicks: true               // a mechanical switch click on every press (buttons, cays, rows, tiles, switches)
            }

            // Settings → Bar & Island
            property JsonObject bar: JsonObject {
                // The cays, in three zones split by "|": start | center | end (BarCays). The
                // start zone packs from the bar's start, the end zone from its far end, the
                // center zone is centered on the bar. A cay that isn't listed isn't shown.
                // "clock" right before "status" in the same zone is drawn inside the Status cay.
                // The bar's components (BarLayout): [{ id, preset, edge, width, align, attach, style,
                // surface, visibility, reserve, cays }]. The first is the main bar; its edge is
                // per monitor (monitors.<output>.barPosition). Empty until migrated (layoutVersion 3).
                property var components: []
                // Before layoutVersion 3 (migrated into the main component, then unused):
                property list<string> cays: ["dock", "navigator", "spotlight", "|", "|", "clock", "status"]
                property int layoutVersion: 0            // migrations already done (Config._migrate)
                // Before layoutVersion 2 (migrated into `cays`, then unused):
                property bool showSpotlight: true
                property bool workspacesCay: false
                property bool clockDate: false           // before layoutVersion 4 (now clockShow)
                property string clockShow: "time"        // the Clock cay: time | date | both (the date before the time)
                property int flotsamVisible: 3           // background apps shown in the Flotsam cay; the rest fold into +N
                property bool helmSecondary: true        // the Helm cay shows the window's title after the app's name
                property list<string> sonarMetrics: ["cpu", "memory", "gpu"]   // cpu | memory | gpu | temperature
                property string sonarApp: ""   // desktop entry id opened on click; "" opens Task Manager → Performance
                // The control center's tiles pinned in the Lagoon cay (3 to 5).
                property list<string> lagoonTiles: ["wifi", "bluetooth", "dnd", "nightLight", "micMute"]
                property bool specialWorkspaces: true    // a special workspace shown: the numbers blur behind a list of them
                // What the Spotlight cay shows: the first of these that's live, else `fallback`.
                property JsonObject spotlight: JsonObject {
                    property bool media: true
                    property bool timers: true           // a timer or the stopwatch
                    property bool events: true           // today's next calendar event
                    property string fallback: "weather"  // weather | system | none
                    property string system: "usage"      // usage | temperature: what the system view shows for CPU and GPU
                }
                property list<string> pinnedApps: []     // desktop entry ids, in Dock order
                property bool pinsEdited: false          // false = pin sensible defaults (pinnedApps is ignored)
                property int workspaceCount: 5           // always shown in the Navigator; more appear when used
                property string clockFormat: "hh:mm"     // Qt time format
                property bool statusBluetooth: true      // a Bluetooth item in the Status cay (with an adapter)
                property bool statusMenusOnHover: true   // rest on a Status item to open its menu; off = click it
                property bool panelsPushBar: true        // Tide panels move the cays aside instead of covering them
                // One backdrop along the screen edge behind the cays, hugging the screen with
                // concave fillets where it meets the desktop (the cays stay separate on it).
                property bool unified: false             // before layoutVersion 3 (now the main component's style)
                property bool statusKeyboard: true       // the keyboard layout in the Status cay (with more than one)
                property bool batteryPercent: true       // the Battery cay shows the charge beside its icon
                property bool dockMagnify: false         // the Apps cay's tiles grow under the pointer (macOS-style)
                property string dateFormat: "ddd d MMM"  // the Clock cay's date (Qt date format)
            }

            // The control center's quick toggles (QuickTiles): the ones shown, in order, and
            // each one's size (small: one of the four columns, icon only; large: two, with its
            // label). Tiles left out of the list wait in the editor's "Add tiles". The control
            // center's own edit state changes both.
            property JsonObject controlCenter: JsonObject {
                property list<string> tiles: ["wifi", "bluetooth", "dnd", "nightLight", "darkMode", "micMute", "record", "screenshot", "keepAwake", "focus"]
                property var sizes: ({})                 // { "<tile>": "small" | "large" }; missing = the tile's default
            }

            // Settings → Keyboard & shortcuts: the layouts Super+Space cycles through, applied to
            // Hyprland live. Empty: Hyprland's own config (input.layout) decides.
            property JsonObject keyboard: JsonObject {
                property var layouts: []                 // [{ layout: "us", variant: "" }, …]
                property string options: ""              // xkb options, e.g. "caps:escape"
            }

            // Home widgets (edit mode). Per-monitor on/off is monitors.<output>.showWidgets.
            property JsonObject home: JsonObject {
                // { "<output>": [ { id, kind, x, y, size, options } ] }; missing = default layout.
                // size: small | medium | large; options: the widget's own settings (Home.optionSpecs).
                property var layouts: ({})
                property string weatherLocation: ""      // wttr.in's city before Open-Meteo: looked up once into weather.cities
                property string temperatureUnit: "c"     // c | f
                property bool wiggle: true               // widgets wiggle in edit mode (never with Reduce motion)
                property bool lyricsOnline: true         // look lyrics up on lrclib.net (artist, title, album, length) when there's no .lrc
                // Settings → Widgets → Clock
                property JsonObject clock: JsonObject {
                    property string shape: "cookie12"    // a Shapes name: circle | squircle | cookie4 | cookie6 | cookie9 | cookie12 | sunny | flower | clover8
                    property string numbers: "hour"      // none | quarters | all | hour (the current hour, large behind the hands)
                    property bool ticks: true            // hour ticks around the edge
                    property bool seconds: false         // a second hand
                    property bool date: true             // the day of the month in a bubble at three o'clock
                    property string color: "surface"     // surface | primary | secondary | tertiary (the face's container color)
                }
            }

            property JsonObject island: JsonObject {
                // island: a floating pill at the top center; notch: hangs from the top edge of the
                // screen (or sits in a top bar), opening into one wide panel with its tabs on top.
                property string style: "island"
                // Off: no Island on any monitor (notifications then come as toasts). Per monitor: Displays.
                property bool enabled: true
                // Where it rests: left | center | right (a monitor may override it). With avoid on it
                // moves to another of them when something's in the way there, and below as a last resort.
                property string position: "center"
                property bool avoid: true                // "Move out of the way"
                // The opened Notch's Now tab: two shortcut pills (Actions names).
                property list<string> notchShortcuts: ["screenshot", "colorPicker"]
                property string color: "black"           // black | graphite | tinted | light (Tokens.islandTones; for visibility)
                property bool detectRecording: true      // show other apps' screen recordings as an activity
                property bool peek: true                 // hover the resting Island to peek at the activity
                property bool dropToShelf: true          // dropping files or text on the Island keeps them on the Shelf
                // Which live activities the Island shows.
                property JsonObject activities: JsonObject {
                    property bool recording: true
                    property bool screenShare: true
                    property bool micCamera: true
                    property bool battery: true          // low battery and charging
                    property bool bluetooth: true        // a device connects
                    property bool timer: true
                    property bool stopwatch: true
                    property bool alarm: true            // an alarm ringing or a timer done, and an alarm within alarm-soon
                    property bool media: true
                    property bool keepAwake: true
                    property bool progress: true         // notifications reporting progress
                    property bool event: true            // calendar event starting soon
                    property bool focus: true            // focus session
                    property bool coral: true            // Coral thinking, replying, or a reply you haven't seen
                }
            }

            // Settings → You: how you appear (the lock screen's windowed password).
            property JsonObject user: JsonObject {
                property string name: ""                 // "" = the account's full name (GECOS), else the login
                property string picture: ""              // a picture file; "" = AccountsService's or ~/.face
                property string shape: "circle"          // the picture's shape (a Shapes name)
                property bool handle: true               // @login under the name
            }

            // Settings → Lock screen
            property JsonObject lock: JsonObject {
                // Two stages: locked (the face; any key or click goes on) and password.
                property string face: "clock"            // the locked stage: clock | pearl
                property string password: "minimal"      // the password stage: minimal (pills in a row) | windowed
                property JsonObject clock: JsonObject {
                    property string style: "pixel"       // pixel | inflate | metro | overlap | thin | line
                    property string color: "primary"     // primary | secondary | tertiary | neutral
                    property bool date: true             // the date above the time
                }
                // The windowed password's side windows: lock widgets in order (services/LockWidgets),
                // [{ kind, size: small | wide | tall | large, options }].
                property JsonObject windows: JsonObject {
                    property var left: [
                        { kind: "weather", size: "wide" },
                        { kind: "cpu", size: "small" },
                        { kind: "memory", size: "small" },
                        { kind: "storage", size: "small" },
                        { kind: "network", size: "small" }
                    ]
                    property var right: [
                        { kind: "notifications", size: "large" },
                        { kind: "media", size: "wide" }
                    ]
                }
                property bool notificationContent: true  // the lock's notifications widget shows what they say
                property bool activity: true             // the Island's main activity inside the Pearl (media: a player)
                property bool status: true               // the weather and battery, bottom left
                property bool powerButtons: true         // Sleep, Power off and Restart beside the field
                property bool user: true                 // the user and keyboard layout beside the field
                property string background: "blur"       // blur (the desktop as it was, blurred) | wallpaper
                property string windowAlign: "center"    // the windowed password's middle window: center | left | right
                property bool onLidClose: true           // closing the laptop lid locks the session
                // The Pearl (lock screen, power actions, Settings → Lock screen)
                property JsonObject pearl: JsonObject {
                    property string shape: "cookie9"     // a Shapes name (as home.clock.shape)
                    property string color: "island"      // island (black) | primary | secondary | tertiary (container)
                    property string face: "digital"      // digital | analog | stats: what it shows with no activity
                    property bool date: true             // the date under the digital clock
                    property bool hop: true              // hops on the minute and when its activity changes
                    // A line under the locked Pearl: none | date | greeting | weather | battery | text
                    property string companion: "none"
                    property string companionText: ""    // what "text" says
                }
            }

            // Settings → Lock screen → Login screen: the SDDM theme (sddm/), which mirrors the
            // lock screen. services/GreeterExport writes these to it (SDDM can't read this file).
            property JsonObject greeter: JsonObject {
                property string look: "lock"             // lock (the lock screen's look and wallpaper) | own
                property string face: "pearl"            // own: clock | pearl
                property string password: "windowed"     // own: minimal | windowed
                property string wallpaper: ""            // own: a picture; "" = the desktop's wallpaper
            }

            // Settings → Power & session
            property JsonObject session: JsonObject {
                property bool lockBeforeSleep: true      // Sleep from the power actions locks first
                property bool polkitAgent: true          // Reef answers polkit prompts (only one agent per session)
            }

            // Settings → Power & performance → When idle (services/Idle). 0 = never.
            property JsonObject idle: JsonObject {
                property bool enabled: true
                property int lockMinutes: 5
                property int screenOffMinutes: 8
                property int suspendMinutes: 0           // plugged in
                property int suspendOnBatteryMinutes: 15
                property bool whileMedia: false          // false: playing media holds the lock and sleep timers
            }

            property JsonObject battery: JsonObject {
                property real lowLevel: 0.15             // "low battery" activity at or below this
                property real criticalLevel: 0.05
            }

            // Settings → Notifications
            property JsonObject notifications: JsonObject {
                property bool dnd: false                 // Do not disturb
                // Apps whose notifications don't pop up or sound (they still reach the control
                // center): { "<app name>": until (ms since epoch; 0 = always) }.
                property var muted: ({})
            }

            property JsonObject focus: JsonObject {
                property int focusMinutes: 25
                property int breakMinutes: 5
            }

            property JsonObject nightLight: JsonObject {
                property bool enabled: false
                property int temperature: 4000           // kelvin; lower is warmer
            }

            // Settings → Apps → Calendar (services/Calendar). Personal's events are in
            // $XDG_DATA_HOME/reef/calendars/personal.ics, not here.
            property JsonObject calendar: JsonObject {
                property list<string> sources: []        // linked calendars (read-only): .ics files, folders of them, https links
                property var names: ({})                 // { "<source>": "Work" }, else the file's own name
                property var colors: ({})                // { "<calendar id>": 0..5 }, one of the six scheme colors
                property list<string> hidden: []         // calendar ids switched off ("personal" or a source)
                property string view: "month"            // the app opens on: month | week | agenda
                property string firstDay: "locale"       // locale | monday | sunday | saturday
                property int reminder: 15                // a new event's reminder, minutes before (-1: none)
                property int length: 60                  // a new event's length, minutes
                property int weekFrom: 0                 // the week view's hours: from…
                property int weekTo: 24                  // …to (it opens scrolled to 07:00 when that's shown)
            }

            // Settings → Bar & Island → Clipboard
            property JsonObject clipboard: JsonObject {
                property int limit: 200                  // entries the Clipboard tab lists (cliphist keeps its own)
            }

            property JsonObject screenshots: JsonObject {
                property string folder: ""               // empty = ~/Pictures/Screenshots
            }

            // Screen recording (services/Recording, gpu-screen-recorder or wf-recorder)
            property JsonObject recordings: JsonObject {
                property string folder: ""               // empty = ~/Videos/Recordings
                property int fps: 60
            }

            // Settings → Look → Apps: apps that follow Reef's colors (services/AppTheme)
            property JsonObject appTheme: JsonObject {
                property bool kitty: true                // ~/.config/kitty/reef-colors.conf, reloaded live
                property real kittyOpacity: -1           // kitty's background, 0.3–1; -1 = the token (color.terminal.opacity)
                property bool gtk: true                  // light or dark for GTK and libadwaita apps
                property string fastfetchLogo: "reef"    // reef | distro (the distro's logo in the scheme's colors)
            }

            // Settings → Apps
            property JsonObject apps: JsonObject {
                property list<string> hidden: []         // desktop entry ids search doesn't list
            }

            // Settings → Search
            property JsonObject search: JsonObject {
                property bool files: true                // look for files in the home folder
                property bool calculator: true           // math typed in search is worked out ("=" for qalc)
                property bool run: true                  // ">" runs a command
                property bool commands: true             // matching commands appear with every search
                property string position: "navigator"    // navigator (grows out of the cay) | center (a panel in the middle of the screen)
            }

            property JsonObject osd: JsonObject {
                property bool enabled: true              // volume and brightness OSD on the right edge
            }

            property JsonObject toasts: JsonObject {
                property bool enabled: true
            }

            // Settings → Displays: { "<output>": { showBar, showIsland, showCorners, barPosition, islandStyle } }
            property var monitors: ({})

            // Settings → Coral
            property JsonObject coral: JsonObject {
                // Where each part runs: "local" (on this computer) or "cloud" (coral.cloud). Chat can
                // also be "coral": Coral's daemon on this computer (coral/, `coral serve`).
                property string chat: "coral"            // the language model: coral | local | cloud
                property string listen: "local"          // speech to text: local (whisper.cpp) | coral | cloud (its transcriptions)
                property string speech: "local"          // text to speech: local (piper) | coral | cloud (its speech; falls back to piper)
                // How a new conversation works in its folder (coral/coral/permissions.py): plan (looks,
                // changes nothing), build (edits, and asks where it matters), auto (nothing in the
                // sandbox asks) or all (nothing asks, not even the screen, pointer and keyboard). ask,
                // edits and yolo, from before, are still read (Coral.normalMode). The rest of the agent's
                // settings (the sandbox, undo, checks, steps…) live in Coral's own config, set from
                // Settings → Coral → Agent.
                property string agentMode: "build"
                // The Coral app as a workspace: the side pane (changes, files, terminal, plan) and its
                // width, the sidebar, and folding what Coral did into one line once it's done.
                property JsonObject workspace: JsonObject {
                    property bool pane: false
                    property string tab: "changes"       // changes | files | terminal | plan
                    property real paneWidth: 0           // 0: coral-pane-width
                    property bool sidebar: true
                    property bool foldSteps: true
                    property list<string> closed: []     // project folders folded in the sidebar
                }
                // Computer use: in agent mode Coral may look at the screen and use the pointer and
                // keyboard (coral/coral/computer.py), asking before each step.
                property bool computerUse: false
                // After each pointer, keyboard or focus step, the model gets a fresh screenshot of
                // what it did (coral/coral/computer.py: look), instead of asking for one.
                property bool computerLook: true
                // Coral in control (screens/ComputerUse): while the agent uses the computer, a
                // black island says what it's doing, with Stop (coralStop's key stops it too).
                // sign: show it (and the edge waves, waves.control); ask: its questions wait on
                // the island as well, to answer there; position: the island's edge.
                property JsonObject control: JsonObject {
                    property bool sign: true
                    property bool ask: true
                    property string position: "bottom"   // bottom | top
                }
                // Images (apps/CoralImages): ComfyUI on this computer, run by Coral's daemon
                // (coral/coral/images.py). enabled: the Images page; chat: Coral may make pictures
                // in any conversation (it asks before changing a workflow). Where pictures go, the
                // default workflow, freeing the GPU, when ComfyUI stops and sharing workflows with it live in Coral's own
                // config (~/.config/coral/config.json), set from Settings → Coral → Images.
                property JsonObject images: JsonObject {
                    property bool enabled: true
                    property bool chat: true
                }
                // Dictation (Super+K: hold to talk, tap to keep listening): what you say is
                // typed into the focused window. Language: auto or a code; tidy: Coral's model
                // fixes punctuation and drops filler words first; position: the island's edge.
                property JsonObject dictation: JsonObject {
                    property bool enabled: true
                    property string language: "auto"
                    property bool tidy: false
                    property string position: "bottom"   // bottom | top
                }
                // Coral's mark (components/CoralMark). colors: rainbow (the logo), coral (warm) or
                // scheme (the shell's colors); motion: always, busy (while Coral works or talks) or never.
                property JsonObject mark: JsonObject {
                    property string colors: "rainbow"
                    property string motion: "always"
                }
                // The waves along the screen's edges while dictating and while Coral's voice
                // listens or speaks. colors: scheme (the shell's colors, from the palette or the
                // wallpaper), wallpaper (the wallpaper's own colors) or one (primary).
                // thickness, waviness and speed run 0..1 (0.5 is the default look).
                property JsonObject waves: JsonObject {
                    property bool dictation: true
                    property bool voice: true
                    property bool control: true          // while Coral is in control
                    property string colors: "scheme"
                    property real thickness: 0.5
                    property real waviness: 0.5
                    property real speed: 0.5
                    property bool followVoice: true
                }
                // Coral's daemon (coral.chat "coral"): started when chat needs it.
                property JsonObject daemon: JsonObject {
                    property int port: 8098
                    property string model: ""            // empty: what's loaded, or the last model used
                }
                // A local OpenAI-compatible server (Ollama, llama.cpp, LM Studio…).
                property JsonObject local: JsonObject {
                    property string endpoint: "http://localhost:11434/v1"
                    property string model: ""            // empty: the server's first model
                }
                // An OpenAI-compatible service (Groq by default). The key is kept in
                // ~/.config/reef/keys/cloud (only you can read it), or read from keyEnv.
                property JsonObject cloud: JsonObject {
                    property string endpoint: "https://api.groq.com/openai/v1"
                    property string keyEnv: "GROQ_API_KEY"       // used when no key is saved
                    property string model: "openai/gpt-oss-120b"
                    property string listenModel: "whisper-large-v3-turbo"
                    property string speechModel: "canopylabs/orpheus-v1-english"
                    property string speechVoice: "troy"
                    property list<string> speechLanguages: ["en"]   // what the cloud voice can speak; others use piper
                }
                property bool actions: true              // Coral may offer buttons that act (they run only when pressed)
                property bool voice: true                // voice mode (Super+C)
                property bool wake: false                // listen for "hey Coral" / "oye Coral"
                property string wakeWith: "local"        // local (whisper-server, tiny model) | cloud (coral.cloud)
                property int wakePort: 39471             // whisper-server's port on 127.0.0.1
                property int wakeGapMs: 450              // quiet that ends a burst of speech
                property int wakeMinMs: 400              // bursts shorter than this aren't checked
                property int wakeMaxMs: 7000             // nor longer than this
                property bool speak: true                // say replies aloud in voice mode
                property string voiceDir: ""             // models; empty: Coral's ~/.local/share/coral/voice (reef/voice still read)
                property string listenLanguage: "auto"   // whisper's language: auto, or a code (es, en, …)
                property string voiceLanguage: "en"      // the voice to use when the language has none
                property real silenceDb: -42             // quieter than this (RMS dB) is always silence
                property real speechMarginDb: 10         // speech stands this far above the room's background
                property int silenceMs: 1700             // this much silence after speech ends listening
                property int noSpeechMs: 8000            // nothing said this long: give up
                property int maxListenMs: 30000          // never listen longer than this
                property bool followUp: true             // after a spoken reply, listen a little for a follow-up
                property int followUpMs: 5000            // how long, before folding away
            }

            // Settings → Mods (services/Mods). Never part of a preset (scripts/presets.py).
            property JsonObject mods: JsonObject {
                property list<string> enabled: []        // the ids of the mods that are on
                property bool allowUnsigned: false       // also run mods the Store hasn't signed
                property bool maker: true                // Make your own in edit mode (services/Maker)
                property var made: ({})                  // the ones made there: { "<id>": digest of what was saved }
            }

            // Settings → Mods → Store (services/Store)
            property JsonObject store: JsonObject {
                property string wallpaperFolder: "~/Pictures/Wallpapers/Reef Store" // where its wallpapers go
                property bool ratings: true              // read who likes what from GitHub when it opens
            }

            // Settings → Apps → Music (modules/music).
            property JsonObject music: JsonObject {
                property bool tinted: true               // the page takes the album art's color (Media.artTint)
                property bool visualizer: true           // the visualizer along Now playing's bottom, in the art's color
                property list<string> folders: ["~/Music"] // the library's folders (played with mpv)
            }

            // Settings → Apps → Notes (services/Notes; pins and the last note are state, in notes.json)
            property JsonObject notes: JsonObject {
                property string folder: ""               // the notes folder; "" until one is chosen
                property bool firstLine: true            // the list shows each note's first line
                property string font: "sans"             // the editor's font: sans | mono
                property string size: "medium"           // the editor's text: small | medium | large
                property string openIn: "edit"           // a note opens in: edit | preview | last (the mode used last)
                property bool lastPreview: false         // the mode used last (openIn: last)
            }

            // Settings → Apps → Photos (services/Photos). The library is these folders; albums are their subfolders.
            property JsonObject photos: JsonObject {
                property list<string> roots: ["~/Pictures", "~/Videos"]
                property bool videos: true               // recordings and other videos in the library
                property int row: 160                    // thumbnails' row height (photos-row-min…max), at zoom 1
                property int slideSeconds: 5             // the slideshow's interval
                property bool editCopy: true             // Edit saves a copy by default (else over the picture)
            }

            // Settings → Apps → Clock (services/Clock; alarms, timers and cities are state, in clock.json)
            property JsonObject clock: JsonObject {
                property string sound: "tide"            // tide | chime | ripple, or a file's path
                property real volume: 0.8                // where alarms end up after alarm-ramp
                property int snoozeMinutes: 10           // a new alarm's snooze (5, 10 or 15)
                property int ringMinutes: 10             // alarm-ring-length: how long one rings
                property bool keepAwake: false           // keep the computer awake while an alarm is on
            }

            // Settings → Apps → Weather (services/Weather; Open-Meteo). The temperature unit is
            // home.temperatureUnit, shared with the widgets.
            property JsonObject weather: JsonObject {
                property var cities: []                  // [{ name, region, timezone, lat, lon }], in the sidebar's order
                property int home: 0                     // the city the widgets and the lock screen show (an index)
                property string wind: "kmh"              // kmh | ms | mph | kn
                property bool livingSky: true            // the backdrop moves (off: a still gradient)
                property bool cardEffects: true          // rain splashes and snow settles on the cards
                property bool migrated: false            // home.weatherLocation (wttr.in's city) was looked up once
            }

            // Settings → Apps → Dive (the game overlay; services/Dive)
            property JsonObject dive: JsonObject {
                property var cards: ({})                 // { "<card>": { on, pinned, x, y } }, x and y fractions of the screen
                property bool replay: false              // keep gpu-screen-recorder's replay buffer running
                property int replaySeconds: 30           // how much "Save the last" keeps
                property bool recordSound: true          // Record includes the speakers' audio
                property bool breakReminder: false       // "Played 2 h" every breakMinutes of one game
                property int breakMinutes: 120           // how often it asks
                property string note: ""                 // the Quick note card's text
                // Game mode's parts (services/GameMode)
                property bool gameModeDnd: true
                property bool gameModeKeepAwake: true
                property bool gameModePerformance: true  // the performance power profile, when there is one
                property bool gameModeEffects: true      // Hyprland's animations, blur and shadows off
                // The crosshair: shape dot | cross | circle | t, color primary | white | green | red, scale × dive-crosshair
                property var crosshair: ({ shape: "cross", color: "primary", scale: 1 })
                // Per game (the window's class): { "<class>": { name, cards, crosshair, gameMode, volumes: { "<app>": 0..1 } } }
                property var profiles: ({})
                property var played: ({})                // { "<library id>": ms }, when Play last started it
                // The controller (services/Gamepad): Dive follows the gamepads; padOpen is
                // select+start | guide | select | start; padGrab keeps the game from the presses while Dive is open.
                property bool controller: true
                property string padOpen: "select+start"
                property bool padGrab: true
            }

            property JsonObject debug: JsonObject {
                property bool devWindow: false           // the M0 token/motion/shape inspector
            }
        }
    }
}
