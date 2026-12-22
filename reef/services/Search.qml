pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import qs.theme

// Search results (SURFACES.md → Search; screens/Search). The search panel sets `query`
// and `active`, shows `sections` and calls activate(). Sections, in order: Calculator
// (math, worked out as you type; "=" sends the rest to qalc), Run (">" runs a command,
// in the background or a terminal), Apps (with Reef's own Settings and Coral), Commands
// (the few that match), Settings, Notes (titles from the notes folder), Files (from `find` in the home folder), Coral. A query
// starting with "/" lists every command instead. Commands are a short named list with
// icons (commandIndex); the rest of Reef's actions are for keys and the `reef` CLI.
//
// Each result: { kind, title, subtitle, icon, iconSource, run }; apps also carry
// `entryId` (for the app menu). Apps hidden in Settings → Apps aren't listed.
Singleton {
    id: root

    property string query: ""
    // True while the panel is open; file search only runs then.
    property bool active: false

    readonly property string text: query.trim()
    readonly property string q: text.toLowerCase()
    readonly property bool commandMode: text.startsWith("/")
    readonly property bool runMode: Config.options.search.run && text.startsWith(">")
    // Anything else that isn't a plain search.
    readonly property bool special: commandMode || runMode

    readonly property int maxApps: 5
    readonly property int maxSettings: 3
    readonly property int maxFiles: 4
    readonly property int maxCommands: 8

    // ── matching ────────────────────────────────────────────────
    // 0 = no match; higher is better. Whole word starts beat substrings beat fuzzy
    // (letters in order, only when `fuzzy`: app names).
    function score(haystack, needle, fuzzy) {
        if (!haystack || !needle)
            return 0;
        const h = String(haystack).toLowerCase();
        if (h === needle)
            return 100;
        if (h.startsWith(needle))
            return 80;
        const at = h.indexOf(needle);
        if (at > 0 && /[\s\-_.\/]/.test(h[at - 1]))
            return 60;
        if (at > 0)
            return 40;
        if (!fuzzy || needle.length < 2)
            return 0;
        // Fuzzy: every character of the needle, in order.
        let i = 0;
        for (const c of h) {
            if (c === needle[i])
                i++;
            if (i === needle.length)
                return 10;
        }
        return 0;
    }

    // Matches only at the start of a word (for keyword lists and paths).
    function wordScore(haystack, needle) {
        const s = String(haystack ?? "").split(/[\s›&]+/).reduce((m, w) => Math.max(m, score(w, needle)), 0);
        return s >= 80 ? s : 0;
    }

    function ago(ms) {
        const m = Math.floor((Date.now() - ms) / 60000);
        if (m < 1)
            return I18n.tr("just now");
        if (m < 60)
            return I18n.tr("%1 min ago", m);
        const h = Math.floor(m / 60);
        if (h < 24)
            return I18n.trn("%1 hour ago", "%1 hours ago", h);
        const d = Math.floor(h / 24);
        return d === 1 ? I18n.tr("yesterday") : I18n.tr("%1 days ago", d);
    }

    // ── apps ────────────────────────────────────────────────────
    function appResult(entry) {
        const last = Apps.lastOpened[entry.id];
        return {
            kind: "app",
            entryId: entry.id,
            title: entry.name,
            subtitle: last ? I18n.tr("App · last opened %1", ago(last)) : (entry.genericName || I18n.tr("App")),
            icon: "web_asset",      // when the icon theme has none
            // Resolved by the row (SearchRow), so only rows in view look the icon up.
            iconName: entry.icon ?? "",
            iconSource: "",
            run: () => Apps.launch(entry)
        };
    }

    // Reef's own apps, listed like any other even without their desktop files (which the
    // installer adds, so they can also be pinned and found by other launchers).
    readonly property var reefApps: [
        { id: "reef-settings", name: I18n.tr("Settings"), keys: "preferences options configure control panel reef", icon: "settings", run: () => Actions.openSettings("") },
        { id: "reef-coral", name: "Coral", keys: "assistant ai chat conversations reef", icon: "", run: () => Coral.openApp() },
        { id: "reef-music", name: I18n.tr("Music"), keys: "music now playing player song lyrics spotify mpris audio reef", icon: "music_note", run: () => Media.open("now") },
        { id: "reef-notes", name: I18n.tr("Notes"), keys: "notes markdown write journal obsidian reef", icon: "edit_note", run: () => Notes.open("") },
        { id: "reef-weather", name: I18n.tr("Weather"), keys: "weather forecast temperature rain snow wind sky city cities reef", icon: "partly_cloudy_day", run: () => Weather.open("") },
        { id: "reef-photos", name: I18n.tr("Photos"), keys: "photos pictures images gallery albums screenshots recordings videos viewer reef", icon: "photo_library", run: () => Photos.open("") },
        { id: "reef-store", name: I18n.tr("Store"), keys: "store shop presets wallpapers mods widgets themes download install reef", icon: "storefront", run: () => Store.open("") },
        { id: "reef-calendar", name: I18n.tr("Calendar"), keys: "calendar events agenda month week day schedule appointment ics reef", icon: "calendar_month", run: () => Calendar.open("", "") },
        { id: "reef-clock", name: I18n.tr("Clock"), keys: "alarm alarms timer timers stopwatch world clock time zone reef", icon: "alarm", run: () => Clock.open("") },
        { id: "reef-taskmanager", name: I18n.tr("Task Manager"), keys: "task manager processes performance cpu memory ram disk network gpu startup services kill end task system monitor top htop reef", icon: "monitoring", run: () => TaskManager.open("") },
        { id: "reef-dive", name: "Dive", keys: "game overlay gaming capture performance fps reef", icon: "sports_esports", run: () => Dive.show() }
    ]
    function reefAppResult(a) {
        const entry = DesktopEntries.byId(a.id);
        return {
            kind: a.id === "reef-coral" ? "coral" : "app",
            entryId: entry ? a.id : "",
            title: a.name,
            subtitle: I18n.tr("Reef"),
            icon: a.icon,
            iconSource: "",
            run: a.run
        };
    }

    // The apps search can list, with their names lowercased once: rebuilt only when the
    // installed apps or the hidden list change, not on every key.
    readonly property var appIndex: {
        if (!active)
            return [];
        const hidden = Config.options.apps.hidden;
        const lower = v => String(v ?? "").toLowerCase();
        return DesktopEntries.applications.values
            .filter(e => !e.noDisplay && !hidden.includes(e.id) && !e.id.startsWith("reef-"))
            .map(e => ({
                e: e,
                name: lower(e.name),
                generic: lower(e.genericName),
                keywords: (e.keywords ?? []).map(lower),
                id: lower(e.id)
            }));
    }

    // Nothing is computed while the panel is closed.
    readonly property var apps: {
        if (!active || special)
            return [];
        const index = appIndex;
        const own = reefApps.filter(a => q === "" || score(a.name, q, true) > 0 || wordScore(a.keys, q) > 0).map(reefAppResult);
        const last = Apps.lastOpened;
        if (q === "") {
            // Every app: recently opened first, then the rest A–Z (the panel scrolls).
            const recent = index.filter(x => last[x.e.id]).sort((a, b) => last[b.e.id] - last[a.e.id]);
            const rest = index.filter(x => !last[x.e.id]).map(x => appResult(x.e)).concat(own).sort((a, b) => a.title.localeCompare(b.title));
            return recent.map(x => appResult(x.e)).concat(rest);
        }
        const scored = [];
        for (const x of index) {
            let s = score(x.name, q, true);
            if (s < 100) {
                s = Math.max(s, score(x.generic, q) * 0.7, score(x.id, q) * 0.5);
                for (const k of x.keywords)
                    s = Math.max(s, score(k, q) * 0.6);
            }
            if (s > 0)
                scored.push({ e: x.e, s: s + (last[x.e.id] ? 5 : 0) });
        }
        scored.sort((a, b) => b.s - a.s || (last[b.e.id] ?? 0) - (last[a.e.id] ?? 0));
        return own.concat(scored.slice(0, maxApps - own.length).map(x => appResult(x.e)));
    }

    // ── settings ────────────────────────────────────────────────
    // Until the Settings app (M9), each setting acts in place: a toggle flips, a menu opens.
    function setTheme(v) { Config.options.look.theme = v; }
    function setColorfulness(v) {
        Config.options.look.palette = "wallpaper";
        Config.options.look.colorfulness = v;
    }

    readonly property var settingsIndex: [
        { title: I18n.tr("Wi-Fi"), path: I18n.tr("Network"), icon: "wifi", keys: "network internet wireless", run: () => Actions.run("wifiMenu") },
        { title: I18n.tr("Bluetooth"), path: "Bluetooth", icon: "bluetooth", keys: "devices headphones pair", run: () => Actions.run("bluetoothMenu") },
        { title: I18n.tr("Sound output"), path: I18n.tr("Sound"), icon: "speaker", keys: "audio speakers headphones volume", run: () => Actions.run("audioOutput") },
        { title: I18n.tr("Calendar"), path: I18n.tr("Calendar"), icon: "calendar_month", keys: "events date", run: () => Actions.run("calendar") },
        { title: I18n.tr("Do not disturb"), path: I18n.tr("Notifications"), icon: "do_not_disturb_on", keys: "dnd quiet silence notifications", on: Notifications.dnd, run: () => Notifications.setDnd(!Notifications.dnd) },
        { title: I18n.tr("Night light"), path: I18n.tr("Displays"), icon: "nightlight", keys: "warm blue light screen", on: NightLight.enabled, run: () => NightLight.toggle() },
        { title: I18n.tr("Mute microphone"), path: I18n.tr("Sound"), icon: "mic_off", keys: "mic input", on: Audio.micMuted, run: () => Audio.toggleMicMute() },
        { title: I18n.tr("Keep awake"), path: "Power & performance", icon: "coffee", keys: "sleep idle caffeine", on: KeepAwake.active, run: () => KeepAwake.toggle(0) },
        { title: I18n.tr("Focus session"), path: I18n.tr("Focus"), icon: "self_improvement", keys: "pomodoro work", on: Focus.active, run: () => Focus.active ? Focus.stop() : Focus.start(0) },
        { title: I18n.tr("Dark theme"), path: I18n.tr("Look"), icon: "dark_mode", keys: "theme appearance", on: Config.options.look.theme === "dark", run: () => root.setTheme("dark") },
        { title: I18n.tr("Light theme"), path: I18n.tr("Look"), icon: "light_mode", keys: "theme appearance", on: Config.options.look.theme === "light", run: () => root.setTheme("light") },
        { title: I18n.tr("Automatic theme"), path: I18n.tr("Look"), icon: "brightness_auto", keys: "theme appearance auto schedule", on: Config.options.look.theme === "auto", run: () => root.setTheme("auto") },
        { title: I18n.tr("Font"), path: I18n.tr("Look"), icon: "font_download", keys: "font typeface type text space mono grotesk google sans family", run: () => Actions.openSettings("look") },
        { title: I18n.tr("Click sounds"), path: I18n.tr("Sound"), icon: "keyboard", keys: "click clicks mechanical keyboard typing sounds switch thock", on: Config.options.sounds.clicks, run: () => Config.options.sounds.clicks = !Config.options.sounds.clicks },
        { title: I18n.tr("Visualizer under the bar"), path: "Home & widgets", icon: "graphic_eq", keys: "cava visualizer audio bars spectrum music", on: Config.options.visualizer.underBar, run: () => Config.options.visualizer.underBar = !Config.options.visualizer.underBar },
        { title: I18n.tr("Monochrome colors"), path: I18n.tr("Look"), icon: "contrast", keys: "colorfulness scheme gray black white", on: Config.options.look.colorfulness === "monochrome", run: () => root.setColorfulness("monochrome") },
        { title: I18n.tr("Neutral colors"), path: I18n.tr("Look"), icon: "palette", keys: "colorfulness scheme gray", on: Config.options.look.colorfulness === "neutral", run: () => root.setColorfulness("neutral") },
        { title: I18n.tr("Tinted colors"), path: I18n.tr("Look"), icon: "palette", keys: "colorfulness scheme", on: Config.options.look.colorfulness === "tinted", run: () => root.setColorfulness("tinted") },
        { title: I18n.tr("Vivid colors"), path: I18n.tr("Look"), icon: "palette", keys: "colorfulness scheme vibrant", on: Config.options.look.colorfulness === "vivid", run: () => root.setColorfulness("vivid") },
        { title: I18n.tr("Deep colors"), path: I18n.tr("Look"), icon: "palette", keys: "colorfulness scheme rich saturated wallpaper", on: Config.options.look.colorfulness === "deep", run: () => root.setColorfulness("deep") },
        { title: I18n.tr("Color palette"), path: I18n.tr("Look"), icon: "format_paint", keys: "gruvbox catppuccin nord tokyo night rose pine everforest solarized dracula theme scheme", run: () => Actions.openSettings("look") },
        { title: I18n.tr("Default apps"), path: I18n.tr("Apps"), icon: "apps", keys: "browser terminal file manager editor mail open with", run: () => Actions.openSettings("apps") },
        { title: I18n.tr("Clock widget"), path: I18n.tr("Widgets"), icon: "schedule", keys: "analog face numbers shape seconds home", run: () => Actions.openSettings("widgets") },
        { title: I18n.tr("Reduce motion"), path: I18n.tr("Accessibility"), icon: "animation", keys: "animations accessibility", on: Config.options.motion.reduceMotion, run: () => Config.options.motion.reduceMotion = !Config.options.motion.reduceMotion },
        { title: I18n.tr("Island peek on hover"), path: I18n.tr("Island"), icon: "visibility", keys: "island hover", on: Config.options.island.peek, run: () => Config.options.island.peek = !Config.options.island.peek },
        { title: I18n.tr("Status menus on hover"), path: I18n.tr("Bars"), icon: "ads_click", keys: "status bar quick menus", on: Config.options.bar.statusMenusOnHover, run: () => Config.options.bar.statusMenusOnHover = !Config.options.bar.statusMenusOnHover },
        { title: I18n.tr("Panels push the bar"), path: I18n.tr("Bars"), icon: "width", keys: "control center tide", on: Config.options.bar.panelsPushBar, run: () => Config.options.bar.panelsPushBar = !Config.options.bar.panelsPushBar },
        { title: I18n.tr("Volume and brightness OSD"), path: I18n.tr("Notifications"), icon: "tune", keys: "osd overlay", on: Config.options.osd.enabled, run: () => Config.options.osd.enabled = !Config.options.osd.enabled },
        { title: I18n.tr("Performance mode"), path: "Power & performance", icon: "speed", keys: "battery saver fast lighter effects blur", on: Performance.active, run: () => Config.options.performance.mode = Performance.active ? "off" : "on" },
        { title: I18n.tr("Live window thumbnails"), path: "Power & performance", icon: "preview", keys: "overview switcher alt tab", on: Config.options.performance.liveThumbnails, run: () => Config.options.performance.liveThumbnails = !Config.options.performance.liveThumbnails },
        { title: I18n.tr("Search files"), path: I18n.tr("Search"), icon: "folder_open", keys: "find documents home", on: Config.options.search.files, run: () => Config.options.search.files = !Config.options.search.files },
        { title: I18n.tr("Toasts"), path: I18n.tr("Notifications"), icon: "chat_info", keys: "popups messages", on: Config.options.toasts.enabled, run: () => Config.options.toasts.enabled = !Config.options.toasts.enabled }
    ]

    readonly property var settings: {
        if (!active || special || q === "")
            return [];
        return settingsIndex
            .map(s => ({ s: s, score: Math.max(score(s.title, q), wordScore(s.keys, q) * 0.6, wordScore(s.path, q) * 0.5) }))
            .filter(x => x.score > 0)
            .sort((a, b) => b.score - a.score)
            .slice(0, maxSettings)
            .map(x => ({
                kind: "setting",
                title: x.s.title,
                subtitle: I18n.tr("Settings › %1", x.s.path) + (x.s.on === undefined ? "" : " · " + (x.s.on ? I18n.tr("On") : I18n.tr("Off"))),
                icon: x.s.icon,
                iconSource: "",
                run: x.s.run
            }));
    }

    // ── commands ────────────────────────────────────────────────
    // A short list with names people use. `on` marks the toggles.
    readonly property var commandIndex: [
        { title: I18n.tr("Settings"), icon: "settings", keys: "preferences options", run: () => Actions.run("settings") },
        { title: I18n.tr("Edit home"), icon: "dashboard_customize", keys: "widgets edit mode customize desktop", run: () => Actions.run("editMode") },
        { title: I18n.tr("Control center"), icon: "toggle_on", keys: "quick settings notifications", run: () => Actions.run("controlCenter") },
        { title: I18n.tr("Workspace overview"), icon: "grid_view", keys: "workspaces windows expose", run: () => Actions.run("overview") },
        { title: I18n.tr("Ask Coral"), icon: "graphic_eq", keys: "assistant ai voice", run: () => Actions.run("coral") },
        { title: I18n.tr("Take a screenshot"), icon: "screenshot_region", keys: "capture region print", run: () => Actions.run("screenshot") },
        { title: Recording.active ? I18n.tr("Stop recording") : I18n.tr("Record the screen"), icon: Recording.active ? "stop_circle" : "screen_record", keys: "video capture recording", run: () => Actions.run("record") },
        { title: I18n.tr("Pick a color"), icon: "colorize", keys: "eyedropper picker hex", run: () => Actions.run("colorPicker") },
        { title: I18n.tr("Clipboard history"), icon: "content_paste", keys: "copy paste", run: () => Actions.run("clipboard") },
        { title: I18n.tr("Emoji"), icon: "mood", keys: "emoticons symbols", run: () => Actions.run("emoji") },
        { title: I18n.tr("Do not disturb"), icon: "do_not_disturb_on", keys: "dnd quiet silence", on: Notifications.dnd, run: () => Actions.run("dnd") },
        { title: I18n.tr("Night light"), icon: "nightlight", keys: "warm blue light", on: NightLight.enabled, run: () => Actions.run("nightLight") },
        { title: I18n.tr("Dark theme"), icon: "dark_mode", keys: "light theme appearance", on: Colors.dark, run: () => Actions.run("darkMode") },
        { title: I18n.tr("Keep awake"), icon: "coffee", keys: "caffeine idle", on: KeepAwake.active, run: () => Actions.run("keepAwake") },
        { title: I18n.tr("Focus session"), icon: "self_improvement", keys: "pomodoro work", on: Focus.active, run: () => Actions.run("focus") },
        { title: I18n.tr("Next keyboard layout"), icon: "keyboard", keys: "language input switch", run: () => Actions.run("keyboardNext") },
        { title: I18n.tr("New colors from the wallpaper"), icon: "palette", keys: "scheme regenerate", run: () => Actions.run("scheme") },
        { title: I18n.tr("Keyboard shortcuts"), icon: "keyboard_command_key", keys: "keybinds hotkeys", run: () => Actions.run("shortcuts") },
        { title: I18n.tr("Lock"), icon: "lock", keys: "screen", run: () => Actions.run("lock") },
        { title: I18n.tr("Power off, restart, sleep"), icon: "power_settings_new", keys: "shutdown reboot suspend log out", run: () => Actions.run("power") }
    ]

    readonly property var commands: {
        if (!active || runMode || (!commandMode && (q === "" || !Config.options.search.commands)))
            return [];
        const want = commandMode ? q.slice(1).trim() : q;
        const list = commandIndex
            .map((c, i) => ({ c: c, i: i, score: want === "" ? 1 : Math.max(score(c.title, want), wordScore(c.keys, want) * 0.6) }))
            .filter(x => x.score > 0)
            .sort((a, b) => b.score - a.score || a.i - b.i);
        // A bare "/" lists them all, in order; typing narrows to the best few.
        return (want === "" ? list : list.slice(0, commandMode ? maxCommands : maxSettings))
            .map(x => ({
                kind: "command",
                title: x.c.title,
                subtitle: x.c.on === undefined ? I18n.tr("Command") : x.c.on ? I18n.tr("On") : I18n.tr("Off"),
                icon: x.c.icon,
                iconSource: "",
                run: x.c.run
            }));
    }

    // ── calculator ──────────────────────────────────────────────
    // Plain math is worked out here (Calculator's parser); "=" sends the rest to qalc
    // (units, functions, currencies) when it's installed.
    readonly property string mathText: text.startsWith("=") ? text.slice(1).trim() : text
    readonly property var localResult: {
        if (!active || special || !Config.options.search.calculator || mathText === "")
            return null;
        // Something to work out: an operator between numbers, not just a number.
        if (!/\d/.test(mathText) || !/[-+*\/^%×÷−()]/.test(mathText.replace(/^-/, "")))
            return null;
        const v = Calculator.evaluate(mathText.replace(/\*/g, "×").replace(/\//g, "÷").replace(/\s+/g, ""));
        return v === null || !isFinite(v) ? null : Calculator.format(v);
    }
    property string qalcResult: ""
    property string _qalcFor: ""
    onMathTextChanged: {
        qalcResult = "";
        if (active && Config.options.search.calculator && text.startsWith("=") && mathText !== "" && localResult === null)
            qalcDelay.restart();
    }
    Timer {
        id: qalcDelay
        interval: Tokens.searchFileDelay
        onTriggered: {
            root._qalcFor = root.mathText;
            qalc.command = ["sh", "-c", 'command -v qalc >/dev/null && exec qalc -t -- "$1"', "reef-calc", root.mathText];
            qalc.running = true;
        }
    }
    Process {
        id: qalc
        stdout: StdioCollector {
            onStreamFinished: {
                const out = text.trim().split("\n").pop() ?? "";
                if (root._qalcFor === root.mathText && out !== "" && !/^error/i.test(out))
                    root.qalcResult = out;
            }
        }
    }
    function copy(value) {
        Quickshell.execDetached(["wl-copy", "--", value]);
        Toasts.show({ text: I18n.tr("%1 copied", value), icon: "content_copy" });
    }
    readonly property var calculator: {
        const r = localResult ?? (qalcResult !== "" ? qalcResult : null);
        if (r === null)
            return [];
        return [{
            kind: "calculator",
            title: "= " + r,
            subtitle: mathText,
            icon: "calculate",
            iconSource: "",
            run: (v => () => root.copy(v.replace(/−/g, "-")))(r)
        }];
    }

    // ── run (">") ───────────────────────────────────────────────
    readonly property string runText: runMode ? text.slice(1).trim() : ""
    function runCommand(cmd, terminal) {
        if (!terminal) {
            Quickshell.execDetached(["sh", "-c", cmd]);
            return;
        }
        // The user's terminal (xdg-terminal-exec when there is one), kept open afterwards.
        const keep = cmd + '; printf "\\n[done] "; read -r _';
        Quickshell.execDetached(["sh", "-c", 'c="$1"; if command -v xdg-terminal-exec >/dev/null; then exec xdg-terminal-exec sh -c "$c"; fi; '
            + 'for t in kitty foot ghostty alacritty wezterm konsole gnome-terminal; do command -v $t >/dev/null || continue; '
            + 'case $t in wezterm) exec wezterm start -- sh -c "$c";; gnome-terminal) exec gnome-terminal -- sh -c "$c";; *) exec $t -e sh -c "$c";; esac; done', "reef-run", keep]);
    }
    readonly property var run: runText === "" ? [] : [
        { kind: "run", title: runText, subtitle: I18n.tr("Run"), icon: "play_arrow", iconSource: "", run: (c => () => root.runCommand(c, false))(runText) },
        { kind: "run", title: runText, subtitle: I18n.tr("Run in a terminal"), icon: "terminal", iconSource: "", run: (c => () => root.runCommand(c, true))(runText) }
    ]

    // ── files ───────────────────────────────────────────────────
    readonly property string home: Quickshell.env("HOME")
    property var files: []

    onQChanged: refreshFiles()
    onActiveChanged: {
        refreshFiles();
        // Note titles: the notes folder's list, read when search opens (at most every
        // notesRescan: each read starts Python, and search is opened often).
        if (active && Notes.hasFolder && Date.now() - _notesReadAt > Tokens.searchNotesRescan) {
            _notesReadAt = Date.now();
            Notes.refresh();
        }
    }
    property real _notesReadAt: 0

    // ── notes ───────────────────────────────────────────────────
    readonly property var notes: !active || special || q.length < 2 ? [] : Notes.notes
        .filter(n => n.name.toLowerCase().includes(q))
        .slice(0, Tokens.searchNotesMax)
        .map(n => ({
            kind: "note",
            title: n.name,
            subtitle: I18n.tr("Notes") + (n.folder ? " · " + n.folder : ""),
            icon: "description",
            iconSource: "",
            run: (p => () => Notes.open(p))(n.path)
        }))

    function refreshFiles() {
        if (files.length > 0)
            files = [];
        if (active && Config.options.search.files && !special && q.length >= 2 && localResult === null)
            fileDelay.restart();
        else {
            fileDelay.stop();
            finder.running = false;
        }
    }

    Timer {
        id: fileDelay
        interval: Tokens.searchFileDelay
        onTriggered: {
            if (finder.running) {
                finder.restart = true;
                finder.running = false;
            } else {
                root.findFiles();
            }
        }
    }

    function findFiles() {
        // The query is a find pattern, so escape the glob characters.
        const pattern = "*" + text.replace(/[\\*?\[\]]/g, "\\$&") + "*";
        finder.forQuery = q;
        finder.command = ["find", home, "-mindepth", "1", "-maxdepth", "5",
            "(", "-name", ".*", "-o", "-name", "node_modules", "-o", "-name", "__pycache__", ")", "-prune",
            "-o", "-iname", pattern, "-printf", "%y\t%p\n"];
        finder.running = true;
    }

    Process {
        id: finder
        property string forQuery: ""
        property bool restart: false
        stdout: SplitParser {
            onRead: line => {
                if (finder.forQuery !== root.q || root.files.length >= root.maxFiles)
                    return;
                const tab = line.indexOf("\t");
                const path = line.slice(tab + 1);
                const dir = path.slice(0, path.lastIndexOf("/"));
                root.files = root.files.concat([{
                    kind: "file",
                    title: path.slice(path.lastIndexOf("/") + 1),
                    subtitle: dir.startsWith(root.home) ? "~" + dir.slice(root.home.length) : dir,
                    icon: line.startsWith("d") ? "folder" : "description",
                    iconSource: "",
                    run: () => Quickshell.execDetached(["xdg-open", path])
                }]);
                if (root.files.length >= root.maxFiles)
                    finder.running = false;
            }
        }
        onExited: {
            if (restart) {
                restart = false;
                root.findFiles();
            }
        }
    }

    // ── Coral ───────────────────────────────────────────────────
    readonly property var coral: !active || special || q === "" || localResult !== null ? [] : [{
        kind: "coral",
        title: I18n.tr("Ask Coral about “%1”", text),
        subtitle: I18n.tr("Answers in the Island"),
        icon: "",
        iconSource: "",
        run: (question => () => {
                Coral.ask(question);
                Actions.islandRequested("coral");
            })(text)
    }]

    // ── together ────────────────────────────────────────────────
    readonly property var sections: [
        { title: I18n.tr("Calculator"), items: calculator },
        { title: I18n.tr("Run"), items: run },
        { title: I18n.tr("Apps"), items: apps },
        { title: I18n.tr("Commands"), items: commands },
        { title: I18n.tr("Settings"), items: settings },
        { title: I18n.tr("Notes"), items: notes },
        { title: I18n.tr("Files"), items: files },
        { title: "Coral", items: coral }
    ].filter(s => s.items.length > 0)

    // Every result in order, for keyboard selection.
    // Every result in order, each tagged with its section's title (for the headers).
    // `key` names a result across searches, so the list keeps the rows that stay (SearchView).
    readonly property var results: sections.reduce((all, s) => all.concat(s.items.map(i => Object.assign({
            section: s.title,
            key: s.title + "\u0001" + i.kind + "\u0001" + (i.entryId || i.subtitle) + "\u0001" + i.title
        }, i))), [])

    function activate(result) {
        result?.run();
    }
}
