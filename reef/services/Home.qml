pragma Singleton
import QtQuick
import Quickshell
import qs.theme

// Home widgets (SURFACES.md → Home widgets, Edit mode): which ones sit on each monitor's
// desktop, where, how big and set up how. A layout is a list of
// { id, kind, x, y, size, options }, with x and y measured from the top-left of the free
// desktop (the screen minus the bar). size is small, medium or large (widget-scale-small,
// 1, widget-scale-large; music and lyrics lay out per size instead, layoutKinds); options are the widget's own settings (optionSpecs). Monitors
// without a saved layout show the default one (screens/Home). Edit mode adds, moves,
// resizes, sets up and removes widgets; every change is saved to Config at once.
Singleton {
    id: root

    // The kinds, in the order edit mode lists them.
    readonly property var kinds: ["clock", "weather", "media", "lyrics", "system", "calendar", "date", "battery", "notes", "photo", "apps"]
    readonly property var labels: ({
            clock: "Clock",
            weather: "Weather",
            media: "Music",
            lyrics: "Lyrics",
            system: "System",
            calendar: "Calendar",
            date: "Date",
            battery: "Battery",
            notes: "Note",
            photo: "Photo",
            apps: "Apps"
        })
    readonly property var icons: ({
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
            apps: "apps"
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
            apps: "AppsWidget.qml"
        })
    // A note widget's text has the keyboard (the desktop gives it back otherwise: Desktop.qml).
    property bool typingNote: false

    readonly property var sizes: ["small", "medium", "large"]
    readonly property var sizeLabels: ({ small: "Small", medium: "Medium", large: "Large" })

    // Kinds with a layout of their own for each size (MusicSurface), which don't scale.
    readonly property var layoutKinds: ["media", "lyrics"]

    function scaleOf(size, kind) {
        if (layoutKinds.includes(kind))
            return 1;
        return size === "small" ? Tokens.widgetScaleSmall : size === "large" ? Tokens.widgetScaleLarge : 1;
    }

    // Each kind's own settings, for edit mode's Widget card:
    //   { key, label, type: "choice" | "switch" | "file", choices: [{ value, label }], default }
    readonly property var optionSpecs: ({
            clock: [
                { key: "face", label: "Face", type: "choice", default: "analog", choices: [{ value: "analog", label: "Analog" }, { value: "digital", label: "Digital" }] }
            ],
            weather: [
                { key: "description", label: "Show the condition", type: "switch", default: true }
            ],
            media: [
                { key: "art", label: "Artwork", type: "choice", default: "squircle", choices: [{ value: "squircle", label: "Square" }, { value: "clover4", label: "Clover" }, { value: "circle", label: "Circle" }] },
                { key: "background", label: "Background", type: "choice", default: "artwork", choices: [{ value: "artwork", label: "Artwork" }, { value: "theme", label: "Theme" }] }
            ],
            lyrics: [
                { key: "background", label: "Background", type: "choice", default: "artwork", choices: [{ value: "artwork", label: "Artwork" }, { value: "theme", label: "Theme" }] }
            ],
            system: [
                { key: "show", label: "Show", type: "choice", default: "usage", choices: [{ value: "usage", label: "Usage" }, { value: "temperature", label: "Temperature" }] },
                { key: "gpu", label: "GPU", type: "switch", default: true }
            ],
            calendar: [
                { key: "event", label: "Next event", type: "switch", default: true }
            ],
            date: [
                { key: "color", label: "Color", type: "choice", default: "secondary", choices: [{ value: "primary", label: "Primary" }, { value: "secondary", label: "Secondary" }, { value: "tertiary", label: "Tertiary" }] },
                { key: "year", label: "Show the year", type: "switch", default: false }
            ],
            battery: [
                { key: "percent", label: "Show the percentage", type: "switch", default: true }
            ],
            notes: [
                { key: "color", label: "Color", type: "choice", default: "tertiary", choices: [{ value: "primary", label: "Primary" }, { value: "secondary", label: "Secondary" }, { value: "tertiary", label: "Tertiary" }] },
                // Its own text (kept in Config), or a note from Notes: one of the first pinned
                // ones (the first by default).
                { key: "source", label: "Shows", type: "choice", default: "own", choices: [{ value: "own", label: "Its own text" }, { value: "notes", label: "A note from Notes" }] },
                { key: "note", label: "Pinned note", type: "choice", default: "", choices: Notes.pins.slice(0, 4).map(p => ({ value: p, label: Notes.nameOf(p) })) }
            ],
            photo: [
                { key: "path", label: "Picture", type: "file", default: "" },
                { key: "shape", label: "Shape", type: "choice", default: "squircle", choices: [{ value: "squircle", label: "Square" }, { value: "cookie9", label: "Cookie" }, { value: "circle", label: "Circle" }] }
            ],
            apps: [
                { key: "source", label: "Apps", type: "choice", default: "dock", choices: [{ value: "dock", label: "Dock" }, { value: "recent", label: "Recent" }] }
            ]
        })

    // A widget's options with the defaults filled in.
    function optionsOf(entry) {
        const out = {};
        for (const spec of optionSpecs[entry?.kind] ?? [])
            out[spec.key] = spec.default;
        return Object.assign(out, entry?.options ?? {});
    }

    // About how big each kind is at medium (to center a dropped widget on the pointer).
    function sizeOf(kind) {
        switch (kind) {
        case "clock": return { width: Tokens.widgetClockSize, height: Tokens.widgetClockSize };
        case "weather": return { width: Tokens.widgetWeatherSize, height: Tokens.widgetWeatherSize };
        case "media":
        case "lyrics": return { width: Tokens.widgetMusicLarge, height: Tokens.widgetMusicSmall };
        case "system": return { width: Tokens.widgetSystemWidth, height: Tokens.widgetSystemWidth * 2 / 3 };
        case "date": return { width: Tokens.widgetDateSize, height: Tokens.widgetDateSize };
        case "battery": return { width: Tokens.widgetBatterySize, height: Tokens.widgetBatterySize };
        case "notes": return { width: Tokens.widgetNotesWidth, height: Tokens.widgetNotesHeight };
        case "photo": return { width: Tokens.widgetPhotoSize, height: Tokens.widgetPhotoSize };
        case "apps": return { width: Tokens.widgetAppsWidth, height: Tokens.widgetAppsWidth / 2 };
        }
        return { width: Tokens.widgetCalendarWidth, height: Tokens.widgetCalendarWidth };
    }

    function defaultLayout() {
        const col2 = Tokens.widgetInset + Tokens.widgetClockSize + Tokens.space6;
        return [
            { id: "clock", kind: "clock", x: Tokens.widgetInset, y: Tokens.widgetInsetTop + Tokens.space2, size: "medium" },
            { id: "weather", kind: "weather", x: col2, y: Tokens.widgetInsetTop, size: "medium" },
            { id: "system", kind: "system", x: col2, y: Tokens.widgetInsetTop + Tokens.widgetWeatherSize + Tokens.space6, size: "medium" },
            { id: "media", kind: "media", x: Tokens.widgetInset, y: Tokens.widgetInsetTop + Tokens.widgetClockSize + Tokens.space12 * 2 + Tokens.space6, size: "medium" }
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
        list.push({ id: id, kind: kind, x: Math.round(x), y: Math.round(y), size: sizes.includes(size) ? size : "medium" });
        Config.setWidgets(screen, list);
        return id;
    }

    // Adds a widget without a drop point (a click or Enter on its thumbnail): near the
    // top-left, stepping down and right past the widgets already there.
    function place(screen, kind) {
        const n = layout(screen).length;
        return add(screen, kind, Tokens.widgetInset + n * Tokens.space6, Tokens.widgetInsetTop + n * Tokens.space6);
    }

    function _update(screen, id, change) {
        Config.setWidgets(screen, layout(screen).map(w => w.id === id ? Object.assign(w, change(w)) : w));
    }

    function move(screen, id, x, y) {
        _update(screen, id, () => ({ x: Math.round(x), y: Math.round(y) }));
    }

    function setSize(screen, id, size) {
        if (sizes.includes(size))
            _update(screen, id, () => ({ size: size }));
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
    // calendar, the weather its forecast, the system widget a system monitor, the battery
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
            Quickshell.execDetached(["sh", "-c", 'command -v xdg-terminal-exec >/dev/null && exec xdg-terminal-exec btop; exec "${TERMINAL:-kitty}" btop']);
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
        const s = sizeOf(kind), f = scaleOf(size, kind);
        const id = add(screen, kind, at.x - s.width * f / 2, at.y - s.height * f / 2, size);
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
