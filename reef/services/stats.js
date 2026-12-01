.pragma library

// Parsing /proc and sysfs for services/SystemStats and the login screen's SystemStats
// (sddm/). Pure functions, no QML.

// "1.2 MB/s"
function rate(bytes) {
    const units = ["B/s", "KB/s", "MB/s", "GB/s"];
    let v = Math.max(0, bytes), i = 0;
    while (v >= 1000 && i < units.length - 1) {
        v /= 1000;
        i++;
    }
    return (v < 10 && i > 0 ? v.toFixed(1) : Math.round(v)) + " " + units[i];
}

// "467 G"
function size(bytes) {
    const g = bytes / 1e9;
    return g >= 1000 ? (g / 1000).toFixed(1) + " T" : Math.round(g) + " G";
}

// /proc/net/dev: bytes in and out of every interface but lo, { rx, tx }.
function net(text) {
    let rx = 0, tx = 0;
    for (const line of text.split("\n").slice(2)) {
        const c = line.indexOf(":");
        if (c < 0 || line.slice(0, c).trim() === "lo")
            continue;
        const f = line.slice(c + 1).trim().split(/\s+/).map(Number);
        rx += f[0] || 0;
        tx += f[8] || 0;
    }
    return { rx: rx, tx: tx };
}

// /proc/stat's first line: { idle, total } jiffies, or null.
function stat(text) {
    const nl = text.indexOf("\n");
    const f = (nl < 0 ? text : text.slice(0, nl)).trim().split(/\s+/);
    if (f[0] !== "cpu")
        return null;
    const v = f.slice(1).map(Number);
    return { idle: v[3] + (v[4] || 0), total: v.reduce((a, b) => a + b, 0) };
}

// The busy share (0..1) between two stat() readings, or -1.
function load(last, now) {
    if (!last || !now || now.total <= last.total)
        return -1;
    return Math.max(0, Math.min(1, 1 - (now.idle - last.idle) / (now.total - last.total)));
}

// /proc/meminfo: { total, available } KiB (-1 when missing).
function mem(text) {
    let total = -1, available = -1;
    for (const line of text.split("\n")) {
        if (line.startsWith("MemTotal:"))
            total = Number(line.trim().split(/\s+/)[1]);
        else if (line.startsWith("MemAvailable:"))
            available = Number(line.trim().split(/\s+/)[1]);
        if (total >= 0 && available >= 0)
            break;
    }
    return { total: total, available: available };
}

// A sysfs reading in thousandths (°C), or -1.
function milli(text) {
    const s = text.trim();
    const n = Number(s);
    return s === "" || isNaN(n) ? -1 : Math.floor(n / 1000);
}
