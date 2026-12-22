pragma Singleton
import QtQuick
import Quickshell
import qs.theme

// Home widgets (SURFACES.md → Home widgets, Edit mode): which ones sit on each monitor's
// desktop, where, how big and set up how. A layout is a list of
// { id, kind, x, y, size, options }, with x and y measured from the top-left of the free
// desktop (the screen minus the bar). size is small, medium or large: a footprint of whole
// widget cells (footprint(); the widget grid below); options are the widget's own settings (optionSpecs). Monitors
// without a saved layout show the default one (screens/Home). Edit mode adds, moves,
// resizes, sets up and removes widgets; every change is saved to Config at once.
Singleton {
    id: root

    // The kinds, in the order edit mode lists them.
    // Mods' widgets (Mods.widgets) come after Reef's own.
    readonly property var kinds: ["clock", "weather", "media", "lyrics", "system", "calendar", "date", "battery", "notes", "photo", "apps", "visualizer"].concat(Object.keys(Mods.widgets).filter(k => k !== Mods.previewId))
    readonly property var labels: Object.assign(Mods.field(Mods.widgets, "label"), {
            clock: I18n.tr("Clock"),
            weather: I18n.tr("Weather"),
            media: I18n.tr("Music"),
            lyrics: I18n.tr("Lyrics"),
            system: I18n.tr("System"),
            calendar: I18n.tr("Calendar"),
            date: I18n.tr("Date"),
            battery: I18n.tr("Battery"),
            notes: I18n.tr("Note"),
            photo: I18n.tr("Photo"),
            apps: I18n.tr("Apps"),
            visualizer: I18n.tr("Visualizer")
        })
    readonly property var icons: Object.assign(Mods.field(Mods.widgets, "icon"), {
            clock: "schedule",
            weather: "partly_cloudy_day",
            media: "music_note",
            lyrics: "lyrics",
            system: "memory",
            calendar: "calendar_month",
            date: "today",
            battery: "battery_full",
            notes: "sticky_note_2",
            photo: "image",
            apps: "apps",
            visualizer: "graphic_eq"
        })
    // Each kind's file in modules/home (the desktop and the lock screen's windows load them).
    readonly property var files: ({
            clock: "ClockWidget.qml",
            weather: "WeatherWidget.qml",
            media: "MediaWidget.qml",
            lyrics: "LyricsWidget.qml",
            system: "SystemWidget.qml",
            calendar: "CalendarWidget.qml",
            date: "DateWidget.qml",
            battery: "BatteryWidget.qml",
            notes: "NotesWidget.qml",
            photo: "PhotoWidget.qml",
            apps: "AppsWidget.qml",
            visualizer: "VisualizerWidget.qml"
        })
    // A note widget's text has the keyboard (the desktop gives it back otherwise: Desktop.qml).
    property bool typingNote: false

    readonly property var sizes: ["small", "medium", "large"]
    // The sizes a kind comes in (a mod's widget may leave some out).
    function sizesOf(kind) {
        const own = Mods.widgets[kind]?.sizes;
        return own ? sizes.filter(s => own.includes(s)) : sizes;
    }
    function defaultSize(kind) {
        const own = sizesOf(kind);
        return own.includes("medium") ? "medium" : own[0];
    }
    readonly property var sizeLabels: ({ small: I18n.tr("Small"), medium: I18n.tr("Medium"), large: I18n.tr("Large") })

    // ── the widget grid (SURFACES.md → Home widgets) ──
    // Every widget sits on whole widget cells: a footprint of c × r cells is
    // c × widget-cell − home-grid by r × widget-cell − home-grid, so every size of every
    // widget starts and ends on the home-grid it snaps to. The size category sets the rows
    // (Small 2, Medium 3, Large 4); the kind's shape sets the columns. Music and lyrics keep
    // the player's own shape, and the visualizer is a strip.
    readonly property var shapes: ({
            clock: "square", weather: "square", date: "square", battery: "square", photo: "square", calendar: "square",
            system: "wide", notes: "wide", apps: "wide",
            media: "music", lyrics: "music",
            visualizer: "strip"
        })
    // [columns, rows] per shape and size.
    readonly property var spans: ({
            square: { small: [2, 2], medium: [3, 3], large: [4, 4] },
            wide: { small: [3, 2], medium: [4, 3], large: [6, 4] },
            music: { small: [3, 3], medium: [6, 3], large: [6, 6] },
            strip: { small: [4, 2], medium: [6, 2], large: [9, 3] }
        })
    function span(cells) {
        return cells * Tokens.widgetCell - Tokens.homeGrid;
    }
    // { width, height, columns, rows } of a kind at a size.
    function footprint(kind, size) {
        const s = spans[shapes[kind] ?? (Mods.widgets[kind]?.shape === "wide" ? "wide" : "square")][sizes.includes(size) ? size : "medium"];
        return { width: span(s[0]), height: span(s[1]), columns: s[0], rows: s[1] };
    }

    // Kinds with a layout of their own for each size (MusicSurface), which size themselves.
    readonly property var layoutKinds: ["media", "lyrics"]
    // Kinds drawn at their footprint's own size, unscaled (the visualizer's bars).
    readonly property var fillKinds: ["visualizer"]
    // Kinds you can resize freely in edit mode (a handle on the outline's corner; Shift+arrows),
    // in home-grid steps: their entry keeps { width, height } over the size's footprint.
    readonly property var freeKinds: ["visualizer"]
    readonly property real minFree: Tokens.homeGrid * 2
    // A placed widget's footprint: its own size when it has one (freeKinds), else its size's.
    function footprintOf(entry) {
        const kind = entry?.kind ?? "";
        if (freeKinds.includes(kind) && entry.width > 0 && entry.height > 0)
            return { width: entry.width, height: entry.height };
        return footprint(kind, entry?.size ?? "medium");
    }

    // How much a kind's drawing (designed at baseOf) is scaled to fit a footprint; it's then
    // given the footprint over that scale, so it fills it exactly (any slack goes to the
    // side its layout can grow along).
    function scaleOf(size, kind) {
        if (layoutKinds.includes(kind) || fillKinds.includes(kind))
            return 1;
        return fitScale(kind, footprint(kind, size).width, footprint(kind, size).height);
    }
    function fitScale(kind, width, height) {
        const b = baseOf(kind);
        return Math.min(width / b.width, height / b.height);
    }

    // Each kind's own settings, for edit mode's Widget card:
    //   { key, label, type: "choice" | "switch" | "file" | "slider", choices: [{ value, label }], default }
    //   a slider also has { from, to, step, unit, icon }
    readonly property var _ownSpecs: ({
            clock: [
                { key: "face", label: I18n.tr("Face"), type: "choice", default: "analog", choices: [{ value: "analog", label: I18n.tr("Analog") }, { value: "digital", label: I18n.tr("Digital") }, { value: "pixel", label: I18n.tr("Pixel") }, { value: "inflate", label: I18n.tr("Inflate") }, { value: "metro", label: I18n.tr("Metro") }, { value: "overlap", label: I18n.tr("Overlap") }, { value: "thin", label: I18n.tr("Thin") }, { value: "line", label: I18n.tr("Line") }] },
                // Its own shape (analog and digital faces): "" keeps Settings → Widgets → Clock's.
                { key: "shape", label: I18n.tr("Shape"), type: "choice", default: "", when: { face: ["analog", "digital"] }, choices: [{ value: "", label: I18n.tr("Default") }].concat(Shapes.choices) },
            ],
            weather: [
                { key: "description", label: I18n.tr("Show the condition"), type: "switch", default: true }
            ],
            media: [
                { key: "art", label: I18n.tr("Artwork"), type: "choice", default: "squircle", choices: [{ value: "squircle", label: I18n.tr("Square") }, { value: "clover4", label: I18n.tr("Clover") }, { value: "circle", label: I18n.tr("Circle") }] },
                { key: "background", label: I18n.tr("Background"), type: "choice", default: "artwork", choices: [{ value: "artwork", label: I18n.tr("Artwork") }, { value: "theme", label: I18n.tr("Theme") }] }
            ],
            lyrics: [
                { key: "background", label: I18n.tr("Background"), type: "choice", default: "artwork", choices: [{ value: "artwork", label: I18n.tr("Artwork") }, { value: "theme", label: I18n.tr("Theme") }] }
            ],
            system: [
                { key: "show", label: I18n.tr("Show"), type: "choice", default: "usage", choices: [{ value: "usage", label: I18n.tr("Usage") }, { value: "temperature", label: I18n.tr("Temperature") }] },
                { key: "gpu", label: I18n.tr("GPU"), type: "switch", default: true }
            ],
            calendar: [
                { key: "event", label: I18n.tr("Next event"), type: "switch", default: true }
            ],
            date: [
                { key: "color", label: I18n.tr("Color"), type: "choice", default: "secondary", choices: [{ value: "primary", label: I18n.tr("Primary") }, { value: "secondary", label: I18n.tr("Secondary") }, { value: "tertiary", label: I18n.tr("Tertiary") }] },
                { key: "year", label: I18n.tr("Show the year"), type: "switch", default: false }
            ],
            battery: [
                { key: "percent", label: I18n.tr("Show the percentage"), type: "switch", default: true }
            ],
            notes: [
                { key: "color", label: I18n.tr("Color"), type: "choice", default: "tertiary", choices: [{ value: "primary", label: I18n.tr("Primary") }, { value: "secondary", label: I18n.tr("Secondary") }, { value: "tertiary", label: I18n.tr("Tertiary") }] },
                // Its own text (kept in Config), or a note from Notes: one of the first pinned
                // ones (the first by default).
                { key: "source", label: I18n.tr("Shows"), type: "choice", default: "own", choices: [{ value: "own", label: I18n.tr("Its own text") }, { value: "notes", label: I18n.tr("A note from Notes") }] },
                { key: "note", label: I18n.tr("Pinned note"), type: "choice", default: "", choices: Notes.pins.slice(0, 4).map(p => ({ value: p, label: Notes.nameOf(p) })) }
            ],
            photo: [
                { key: "path", label: I18n.tr("Picture"), type: "file", default: "" },
                { key: "shape", label: I18n.tr("Shape"), type: "choice", default: "squircle", choices: [{ value: "squircle", label: I18n.tr("Square") }, { value: "cookie9", label: I18n.tr("Cookie") }, { value: "circle", label: I18n.tr("Circle") }] }
            ],
            apps: [
                { key: "source", label: I18n.tr("Apps"), type: "choice", default: "dock", choices: [{ value: "dock", label: I18n.tr("Dock") }, { value: "recent", label: I18n.tr("Recent") }] }
            ],
            visualizer: [
                { key: "style", label: I18n.tr("Style"), type: "choice", default: "bars", choices: [{ value: "bars", label: I18n.tr("Bars") }, { value: "mirror", label: I18n.tr("Mirror") }, { value: "wave", label: I18n.tr("Wave") }] },
                { key: "color", label: I18n.tr("Color"), type: "choice", default: "primary", choices: [{ value: "primary", label: I18n.tr("Primary") }, { value: "secondary", label: I18n.tr("Secondary") }, { value: "tertiary", label: I18n.tr("Tertiary") }, { value: "surface", label: I18n.tr("Light") }, { value: "artwork", label: I18n.tr("Artwork") }] },
                { key: "opacity", label: I18n.tr("Look"), type: "choice", default: "clear", choices: [{ value: "clear", label: I18n.tr("Clear") }, { value: "soft", label: I18n.tr("Soft") }] },
                { key: "angle", label: I18n.tr("Rotation"), type: "slider", icon: "rotate_right", from: -180, to: 180, step: 5, unit: "°", default: 0 }
            ]
        })
    // Every kind also gets "Behind the subject" (the wallpaper's subject drawn over the widget,
    // services/Depth): on by default for the clock, off for the rest.
    readonly property var optionSpecs: {
        const out = {};
        for (const kind of Object.keys(labels)) {
            out[kind] = (_ownSpecs[kind] ?? _modSpecs(kind)).concat([
                { key: "depth", label: I18n.tr("Behind the subject"), type: "switch", default: kind === "clock" }
            ]);
        }
        return out;
    }

    // A mod's options as its mod.json lists them, in the shell's language when it has it.
    function _modSpecs(kind) {
        const p = Mods.widgets[kind];
        const tr = o => Object.assign({}, o, { label: p.mod.tr(o.label) });
        return (p?.options ?? []).map(o => Object.assign(tr(o), o.choices ? { choices: o.choices.map(tr) } : {}));
    }

    // A widget's options with the defaults filled in.
    function optionsOf(entry) {
        const out = {};
        for (const spec of optionSpecs[entry?.kind] ?? [])
            out[spec.key] = spec.default;
        return Object.assign(out, entry?.options ?? {});
    }

    // The size each kind's drawing is designed at (its scale 1).
    function baseOf(kind) {
        switch (kind) {
        case "clock": return { width: Tokens.widgetClockSize, height: Tokens.widgetClockSize };
        case "weather": return { width: Tokens.widgetWeatherSize, height: Tokens.widgetWeatherSize };
        case "system": return { width: Tokens.widgetSystemWidth, height: Tokens.widgetSystemWidth * 2 / 3 };
        case "date": return { width: Tokens.widgetDateSize, height: Tokens.widgetDateSize };
        case "battery": return { width: Tokens.widgetBatterySize, height: Tokens.widgetBatterySize };
        case "notes": return { width: Tokens.widgetNotesWidth, height: Tokens.widgetNotesHeight };
        case "photo": return { width: Tokens.widgetPhotoSize, height: Tokens.widgetPhotoSize };
        case "apps": return { width: Tokens.widgetAppsWidth, height: Tokens.widgetAppsWidth / 2 };
        }
        return { width: Tokens.widgetCalendarWidth, height: Tokens.widgetCalendarWidth };
    }

    // A kind's Medium footprint (to center a dropped widget on the pointer).
    function sizeOf(kind) {
        return footprint(kind, "medium");
    }

    // The default layout, on whole cells from the top-left inset: a Large clock, the
    // weather and system beside it, music under them.
    function cellX(c) {
        return (Math.round(Tokens.widgetInset / Tokens.widgetCell) + c) * Tokens.widgetCell;
    }
    function cellY(r) {
        return (Math.round(Tokens.widgetInsetTop / Tokens.widgetCell) + r) * Tokens.widgetCell;
    }
    function defaultLayout() {
        return [
            { id: "clock", kind: "clock", x: cellX(0), y: cellY(0), size: "large" },
            { id: "weather", kind: "weather", x: cellX(4), y: cellY(0), size: "medium" },
            { id: "system", kind: "system", x: cellX(4), y: cellY(3), size: "medium" },
            { id: "media", kind: "media", x: cellX(0), y: cellY(6), size: "medium" }
        ];
    }

    function layout(screen) {
        const saved = Config.widgets(screen);
        return saved ? saved.map(w => Object.assign({}, w)) : defaultLayout();
    }

    function add(screen, kind, x, y, size) {
        const list = layout(screen);
        let n = 1;
        while (list.some(w => w.id === kind + (n > 1 ? n : "")))
            n++;
        const id = kind + (n > 1 ? n : "");
        list.push({ id: id, kind: kind, x: Math.round(x), y: Math.round(y), size: sizesOf(kind).includes(size) ? size : defaultSize(kind) });
        Config.setWidgets(screen, list);
        return id;
    }

    // Adds a widget without a drop point (a click or Enter on its thumbnail): near the
    // top-left, stepping down and right past the widgets already there.
    function place(screen, kind) {
        const n = layout(screen).length;
        return add(screen, kind, cellX(n), cellY(n));
    }

    function _update(screen, id, change) {
        Config.setWidgets(screen, layout(screen).map(w => w.id === id ? Object.assign(w, change(w)) : w));
    }

    function move(screen, id, x, y) {
        _update(screen, id, () => ({ x: Math.round(x), y: Math.round(y) }));
    }

    // A size category drops any free size.
    function setSize(screen, id, size) {
        if (!sizes.includes(size))
            return;
        Config.setWidgets(screen, layout(screen).map(w => {
            if (w.id !== id)
                return w;
            const out = Object.assign(w, { size: size });
            delete out.width;
            delete out.height;
            return out;
        }));
    }

    // A free size (freeKinds), whole home-grid steps, at least minFree a side.
    function resize(screen, id, width, height) {
        const g = Tokens.homeGrid;
        const snap = v => Math.max(minFree, Math.round(v / g) * g);
        _update(screen, id, () => ({ width: snap(width), height: snap(height) }));
    }

    function setOption(screen, id, key, value) {
        _update(screen, id, w => ({ options: Object.assign({}, w.options ?? {}, { [key]: value }) }));
    }

    function remove(screen, id) {
        if (selectedScreen === screen && selectedId === id)
            select("", "");
        Config.setWidgets(screen, layout(screen).filter(w => w.id !== id));
    }

    function reset(screen) {
        select("", "");
        Config.setWidgets(screen, defaultLayout());
    }

    // A click on a widget (not while editing): the clock, date and calendar open the
    // calendar, the weather its forecast, the system widget Task Manager's Performance, the battery
    // Power settings, the photo its picture. Media, notes and apps handle their own clicks.
    // Opens a monitor's home menu at its middle: the desktop's, or a widget's by id
    // (`ipc call home menu ""`; Desktop.qml listens).
    signal menuRequested(string screen, string id)

    readonly property var activatable: ["clock", "date", "calendar", "weather", "system", "battery", "photo"]
    function activate(entry) {
        switch (entry?.kind) {
        case "clock":
        case "date":
        case "calendar":
            Calendar.open("", "");
            break;
        case "weather":
            Weather.open("");
            break;
        case "system":
            TaskManager.open("performance");
            break;
        case "battery":
            Actions.openSettings("power");
            break;
        case "photo":
            Photos.open(entry.options?.path ?? "");
            break;
        }
    }

    // The widget being set up in edit mode (its Widget card), on one monitor.
    property string selectedScreen: ""
    property string selectedId: ""
    function select(screen, id) {
        selectedScreen = screen;
        selectedId = id;
    }
    function selected(screen) {
        return selectedScreen === screen ? layout(screen).find(w => w.id === selectedId) ?? null : null;
    }

    // A widget just added from the edit island's Add: it follows the pointer over the desktop
    // until a click puts it down (Desktop.qml); right-click or Escape takes it back out.
    // `at` is where the pointer is, in the desktop's own coordinates.
    property string carryScreen: ""
    property string carryId: ""
    property point carryStart: Qt.point(0, 0)
    function addCarried(screen, kind, size, at) {
        const s = footprint(kind, size);
        const id = add(screen, kind, at.x - s.width / 2, at.y - s.height / 2, size);
        carryStart = at;
        carryScreen = screen;
        carryId = id;
        select(screen, id);
        return id;
    }
    function endCarry() {
        carryScreen = "";
        carryId = "";
    }
    function cancelCarry() {
        if (carryId !== "")
            remove(carryScreen, carryId);
        endCarry();
    }
}
