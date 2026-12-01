.pragma library

// The battery's glyph, for services/Battery and the login screen's Battery (sddm/).

// level 0..1
function icon(present, full, charging, level) {
    if (!present)
        return "battery_unknown";
    if (full)
        return "battery_full";
    if (charging) {
        const steps = [20, 30, 50, 60, 80, 90];
        const pct = level * 100;
        const s = steps.find(x => pct <= x);
        return s ? `battery_charging_${s}` : "battery_charging_full";
    }
    if (level < 0.05)
        return "battery_alert";
    const bars = Math.min(6, Math.floor(level * 7));
    return level >= 0.95 ? "battery_full" : `battery_${bars}_bar`;
}
