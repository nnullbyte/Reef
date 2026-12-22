pragma Singleton
import QtQuick
import Quickshell
import qs.theme

// The lock screen's widgets (SURFACES.md → Lock screen → Windowed): made for the side
// windows' grid, not the desktop's. Each side holds a list of { kind, size, options } in
// order (lock.windows.left / right); the grid is two lock-cell columns and packs them
// first-fit, top to bottom, at most lock-rows rows (what doesn't fit is left out).
//
//   sizes: small (1×1), wide (2×1), tall (1×2), large (2×2); each kind allows some.
//
//   LockWidgets.entries("left")       the side's widgets, normalized
//   LockWidgets.pack(entries)         [{ entry, index, col, row, cols, rows }] and how many rows
Singleton {
    id: root

    readonly property var kinds: ["weather", "media", "notifications", "photo", "calendar", "battery", "cpu", "memory", "temperature", "storage", "network"]
    readonly property var labels: ({
            weather: I18n.tr("Weather"),
            media: I18n.tr("Music"),
            notifications: I18n.tr("Notifications"),
            photo: I18n.tr("Photo"),
            calendar: I18n.tr("Calendar"),
            battery: I18n.tr("Battery"),
            cpu: "CPU",
            memory: I18n.tr("Memory"),
            temperature: I18n.tr("Temperature"),
            storage: I18n.tr("Storage"),
            network: I18n.tr("Network")
        })
    readonly property var icons: ({
            weather: "partly_cloudy_day",
            media: "music_note",
            notifications: "notifications",
            photo: "image",
            calendar: "calendar_month",
            battery: "battery_full",
            cpu: "memory",
            memory: "memory_alt",
            temperature: "thermostat",
            storage: "hard_drive",
            network: "swap_vert"
        })
    // What each kind can be, its default first.
    readonly property var allowed: ({
            weather: ["wide", "small", "large"],
            media: ["wide", "small", "large"],
            notifications: ["large", "wide", "tall"],
            photo: ["large", "small", "wide", "tall"],
            calendar: ["small", "wide", "large"],
            battery: ["small", "wide"],
            cpu: ["small", "tall", "wide"],
            memory: ["small", "tall", "wide"],
            temperature: ["small", "tall", "wide"],
            storage: ["small", "tall", "wide"],
            network: ["small", "wide"]
        })
    readonly property var sizes: ["small", "wide", "tall", "large"]
    readonly property var sizeLabels: ({ small: I18n.tr("Small"), wide: I18n.tr("Wide"), tall: I18n.tr("Tall"), large: I18n.tr("Large") })
    readonly property var spans: ({ small: [1, 1], wide: [2, 1], tall: [1, 2], large: [2, 2] })

    // A side's widgets as { kind, size, options }; older configs listed bare kinds.
    function entries(side) {
        const list = Config.options.lock.windows[side] ?? [];
        return Array.from(list).map(e => normalize(e)).filter(e => kinds.includes(e.kind));
    }
    function normalize(e) {
        const o = typeof e === "string" ? { kind: e } : Object.assign({}, e);
        const ok = allowed[o.kind] ?? ["small"];
        if (!ok.includes(o.size))
            o.size = ok[0];
        o.options = o.options ?? {};
        return o;
    }
    function save(side, list) {
        Config.options.lock.windows[side] = list.map(e => normalize(e));
    }

    // First fit on a two-column grid, at most lock-rows rows.
    function pack(list) {
        const rows = Tokens.lockRows, used = [];
        for (let r = 0; r < rows; r++)
            used.push([false, false]);
        const placed = [];
        let height = 0;
        for (let index = 0; index < list.length; index++) {
            const e = list[index];
            const [w, h] = spans[e.size] ?? [1, 1];
            let spot = null;
            for (let r = 0; r + h <= rows && !spot; r++)
                for (let c = 0; c + w <= 2 && !spot; c++) {
                    let free = true;
                    for (let y = r; y < r + h; y++)
                        for (let x = c; x < c + w; x++)
                            free = free && !used[y][x];
                    if (free)
                        spot = { col: c, row: r };
                }
            if (!spot)
                continue;
            for (let y = spot.row; y < spot.row + h; y++)
                for (let x = spot.col; x < spot.col + w; x++)
                    used[y][x] = true;
            placed.push({ entry: e, index: index, col: spot.col, row: spot.row, cols: w, rows: h });
            height = Math.max(height, spot.row + h);
        }
        return { tiles: placed, rows: height, dropped: list.length - placed.length };
    }
}
