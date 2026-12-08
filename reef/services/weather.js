.pragma library

// Open-Meteo for services/Weather, the Weather app's sky and the login screen's Weather
// (sddm/). Pure functions, no QML. Open-Meteo (open-meteo.com) needs no key: its forecast
// API takes several places in one request, its geocoding API finds places by name.
// Readings are always fetched in °C, km/h and mm, and converted for display here.

const FORECAST = "https://api.open-meteo.com/v1/forecast";
const GEOCODING = "https://geocoding-api.open-meteo.com/v1/search";

const CURRENT = ["temperature_2m", "apparent_temperature", "relative_humidity_2m", "dew_point_2m", "is_day",
    "precipitation", "weather_code", "cloud_cover", "pressure_msl", "wind_speed_10m", "wind_direction_10m",
    "wind_gusts_10m", "visibility", "uv_index"];
const HOURLY = ["temperature_2m", "weather_code", "precipitation_probability", "is_day", "cloud_cover",
    "wind_speed_10m", "wind_direction_10m", "precipitation"];
const DAILY = ["weather_code", "temperature_2m_max", "temperature_2m_min", "precipitation_probability_max",
    "precipitation_sum", "sunrise", "sunset", "uv_index_max", "snowfall_sum"];

// The forecast for places [{ lat, lon }], 10 days, times as Unix seconds.
function url(places) {
    const f = v => Number(v).toFixed(3);
    return FORECAST + "?latitude=" + places.map(p => f(p.lat)).join(",")
        + "&longitude=" + places.map(p => f(p.lon)).join(",")
        + "&current=" + CURRENT.join(",") + "&hourly=" + HOURLY.join(",") + "&daily=" + DAILY.join(",")
        + "&timezone=auto&forecast_days=10&timeformat=unixtime";
}

function searchUrl(q) {
    return GEOCODING + "?count=8&format=json&name=" + encodeURIComponent(String(q).trim());
}

// Geocoding results → [{ name, region, timezone, lat, lon }].
function places(text) {
    return (JSON.parse(text).results ?? []).filter(r => r.timezone).map(r => ({
        name: r.name,
        region: [r.admin1, r.country].filter(x => x).join(", "),
        timezone: r.timezone,
        lat: r.latitude,
        lon: r.longitude
    }));
}

// A forecast reply → one reading per place, in request order:
// { offset (s from UTC), timezone, fetched (ms),
//   current: { time, tempC, feelsC, humidity, dewC, day, precip, code, cloud, pressure,
//              windKmh, windDir, gustKmh, visibility (m), uv },
//   hourly: [{ time, tempC, code, pop, day, cloud, windKmh, windDir, precip }],
//   daily: [{ time, code, maxC, minC, pop, precip, sunrise, sunset, uv, snow }] }
// Times are ms since the epoch. Throws on a reply it can't read.
function parse(text) {
    let d = JSON.parse(text);
    if (!Array.isArray(d))
        d = [d];
    return d.map(one);
}

function one(d) {
    if (!d.current || !d.hourly || !d.daily)
        throw new Error(d.reason ?? "no forecast");
    const c = d.current, h = d.hourly, y = d.daily;
    const ms = s => Number(s) * 1000;
    const hourly = h.time.map((t, i) => ({
        time: ms(t), tempC: h.temperature_2m[i], code: h.weather_code[i], pop: h.precipitation_probability[i] ?? 0,
        day: !!h.is_day[i], cloud: h.cloud_cover[i] ?? 0, windKmh: h.wind_speed_10m[i] ?? 0,
        windDir: h.wind_direction_10m[i] ?? 0, precip: h.precipitation[i] ?? 0
    }));
    const daily = y.time.map((t, i) => ({
        time: ms(t), code: y.weather_code[i], maxC: y.temperature_2m_max[i], minC: y.temperature_2m_min[i],
        pop: y.precipitation_probability_max[i] ?? 0, precip: y.precipitation_sum[i] ?? 0,
        sunrise: ms(y.sunrise[i]), sunset: ms(y.sunset[i]), uv: y.uv_index_max[i] ?? 0, snow: y.snowfall_sum[i] ?? 0
    }));
    return {
        offset: d.utc_offset_seconds ?? 0,
        timezone: d.timezone ?? "",
        fetched: Date.now(),
        current: {
            time: ms(c.time), tempC: c.temperature_2m, feelsC: c.apparent_temperature, humidity: c.relative_humidity_2m,
            dewC: c.dew_point_2m, day: !!c.is_day, precip: c.precipitation ?? 0, code: c.weather_code,
            cloud: c.cloud_cover ?? 0, pressure: c.pressure_msl ?? 0, windKmh: c.wind_speed_10m ?? 0,
            windDir: c.wind_direction_10m ?? 0, gustKmh: c.wind_gusts_10m ?? 0, visibility: c.visibility ?? 0,
            uv: c.uv_index ?? 0
        },
        hourly: hourly,
        daily: daily
    };
}

// ── conditions ──
// WMO weather codes → Reef's scenes (tokens.json → weather.conditions).
function scene(code) {
    switch (Number(code)) {
    case 0: return "clear";
    case 1: return "mostly-clear";
    case 2: return "partly-cloudy";
    case 3: return "overcast";
    case 45: case 48: return "fog";
    case 51: case 53: case 55: return "drizzle";
    case 56: case 57: return "sleet";
    case 61: case 63: case 80: case 81: return "rain";
    case 65: case 82: return "heavy-rain";
    case 66: case 67: return "freezing-rain";
    case 71: case 73: case 77: case 85: return "snow";
    case 75: case 86: return "heavy-snow";
    case 95: return "thunderstorm";
    case 96: case 99: return "thunderstorm-hail";
    }
    return "partly-cloudy";
}

const NAMES = {
    "clear": "Clear", "mostly-clear": "Mostly clear", "partly-cloudy": "Partly cloudy", "overcast": "Overcast",
    "fog": "Fog", "drizzle": "Drizzle", "rain": "Rain", "heavy-rain": "Heavy rain", "freezing-rain": "Freezing rain",
    "snow": "Snow", "heavy-snow": "Heavy snow", "sleet": "Sleet", "thunderstorm": "Thunderstorm",
    "thunderstorm-hail": "Thunderstorm with hail"
};
const SCENES = Object.keys(NAMES);
function scenes() {
    return SCENES;
}

function sceneName(s) {
    return NAMES[s] ?? "";
}

function description(code) {
    return NAMES[scene(code)];
}

// A scene → its Material Symbol.
function sceneIcon(s, night) {
    switch (s) {
    case "clear": return night ? "clear_night" : "clear_day";
    case "mostly-clear":
    case "partly-cloudy": return night ? "partly_cloudy_night" : "partly_cloudy_day";
    case "overcast": return "cloud";
    case "fog": return "foggy";
    case "drizzle": return "rainy_light";
    case "rain": return "rainy";
    case "heavy-rain": return "rainy_heavy";
    case "freezing-rain":
    case "sleet": return "rainy_snow";
    case "snow": return "weather_snowy";
    case "heavy-snow": return "snowing_heavy";
    case "thunderstorm": return "thunderstorm";
    case "thunderstorm-hail": return "weather_hail";
    }
    return "cloud";
}

function icon(code, night) {
    return sceneIcon(scene(code), night);
}

// ── units ──
function temp(c, fahrenheit) {
    return Math.round(fahrenheit ? c * 9 / 5 + 32 : c);
}
function tempText(c, fahrenheit) {
    return isFinite(c) ? temp(c, fahrenheit) + "°" : "–°";
}
// km/h → { value, unit } in kmh | ms | mph | kn.
function wind(kmh, unit) {
    switch (unit) {
    case "ms": return { value: Math.round(kmh / 3.6), unit: "m/s" };
    case "mph": return { value: Math.round(kmh / 1.609344), unit: "mph" };
    case "kn": return { value: Math.round(kmh / 1.852), unit: "kn" };
    }
    return { value: Math.round(kmh), unit: "km/h" };
}
const COMPASS = ["north", "northeast", "east", "southeast", "south", "southwest", "west", "northwest"];
function compass(deg) {
    return COMPASS[Math.round((((deg % 360) + 360) % 360) / 45) % 8];
}

// ── a place's clock ──
// A Date whose UTC fields read as the place's local time at ms.
function local(ms, offset) {
    return new Date(ms + offset * 1000);
}
function hhmm(ms, offset, twelve) {
    const d = local(ms, offset);
    const h = d.getUTCHours(), m = String(d.getUTCMinutes()).padStart(2, "0");
    return twelve ? ((h + 11) % 12 + 1) + ":" + m + (h < 12 ? " AM" : " PM") : String(h).padStart(2, "0") + ":" + m;
}
function hourText(ms, offset, twelve) {
    const h = local(ms, offset).getUTCHours();
    return twelve ? ((h + 11) % 12 + 1) + (h < 12 ? " AM" : " PM") : String(h).padStart(2, "0");
}
const DAYS = ["Sun", "Mon", "Tue", "Wed", "Thu", "Fri", "Sat"];
function dayText(ms, offset) {
    return DAYS[local(ms, offset).getUTCDay()];
}

// The hourly readings from the hour holding `now` on.
function upcoming(reading, now, count) {
    const h = reading?.hourly ?? [];
    let i = h.findIndex(x => x.time + 3600000 > now);
    if (i < 0)
        return [];
    return h.slice(i, i + count);
}
// The daily reading for the day holding `at`.
function dayOf(reading, at) {
    const y = reading?.daily ?? [];
    for (let i = y.length - 1; i >= 0; i--)
        if (y[i].time <= at + 1000)
            return y[i];
    return y[0] ?? null;
}
// The conditions at `at`: now's current reading, or the hour holding it (for previews).
function conditionsAt(reading, ms) {
    if (!reading)
        return null;
    const c = reading.current;
    if (Math.abs(ms - Date.now()) < 1800000)
        return c;
    const h = reading.hourly.find(x => x.time <= ms && x.time + 3600000 > ms);
    return h ? Object.assign({}, c, h) : c;
}

// One line about the coming hours for the hourly card: when the sky changes kind (clear,
// cloudy, fog, rain, snow, storm), or that it stays the same.
function kind(code) {
    const s = scene(code);
    if (s === "clear" || s === "mostly-clear")
        return "clear";
    if (s === "partly-cloudy" || s === "overcast")
        return "cloud";
    if (s === "snow" || s === "heavy-snow")
        return "snow";
    if (s === "thunderstorm" || s === "thunderstorm-hail")
        return "storm";
    if (s === "fog")
        return "fog";
    return "rain";
}
function outlook(hours, offset, twelve) {
    if (!hours.length)
        return "";
    const first = kind(hours[0].code);
    const change = hours.find(h => kind(h.code) !== first);
    if (!change)
        return sceneName(scene(hours[0].code)) + " for the next 24 hours.";
    const what = { clear: "Clearing", cloud: "Clouds", snow: "Snow", storm: "Thunderstorms", fog: "Fog", rain: kind(change.code) === "rain" && scene(change.code) === "drizzle" ? "Drizzle" : "Rain" }[kind(change.code)];
    return what + " from " + hhmm(change.time, offset, twelve) + ".";
}

// The widget's and the lock screen's summary of a reading (Weather's legacy properties):
// { tempC, tempF, code, description, feelsC, feelsF, highC, highF, lowC, lowF, night,
//   forecast: the next four three-hourly slots [{ time: "15:00", temp: "18°", icon }] }.
function summary(reading, fahrenheit) {
    const c = reading.current, now = Date.now();
    const today = dayOf(reading, now) ?? { maxC: c.tempC, minC: c.tempC };
    const f = v => v * 9 / 5 + 32;
    const next = upcoming(reading, now, 13).slice(1).filter((_, i) => i % 3 === 2).slice(0, 4);
    return {
        tempC: c.tempC, tempF: f(c.tempC), code: c.code, description: description(c.code),
        feelsC: c.feelsC, feelsF: f(c.feelsC), highC: today.maxC, highF: f(today.maxC), lowC: today.minC, lowF: f(today.minC),
        night: !c.day,
        forecast: next.map(h => ({ time: hhmm(h.time, reading.offset, false), temp: tempText(h.tempC, fahrenheit), icon: icon(h.code, !h.day) }))
    };
}

// ── the sky ──
const rad = Math.PI / 180;
// The sun's elevation in degrees at a place and time (low-precision solar position, good to
// a fraction of a degree), and its hour angle in degrees (negative before solar noon).
function sun(lat, lon, ms) {
    const d = ms / 86400000 - 10957.5;            // days since J2000
    const g = (357.529 + 0.98560028 * d) * rad;
    const q = 280.459 + 0.98564736 * d;
    const L = (q + 1.915 * Math.sin(g) + 0.020 * Math.sin(2 * g)) * rad;
    const e = (23.439 - 0.00000036 * d) * rad;
    const ra = Math.atan2(Math.cos(e) * Math.sin(L), Math.cos(L));
    const dec = Math.asin(Math.sin(e) * Math.sin(L));
    const gmst = ((18.697374558 + 24.06570982441908 * d) % 24 + 24) % 24;
    let ha = (gmst * 15 + lon) * rad - ra;
    ha = Math.atan2(Math.sin(ha), Math.cos(ha));
    const phi = lat * rad;
    const el = Math.asin(Math.sin(phi) * Math.sin(dec) + Math.cos(phi) * Math.cos(dec) * Math.cos(ha));
    return { elevation: el / rad, hourAngle: ha / rad };
}

// The moon's phase at ms: 0 new, 0.25 first quarter, 0.5 full, 0.75 last quarter.
function moonPhase(ms) {
    const synodic = 29.530588853;
    const ref = Date.UTC(2000, 0, 6, 18, 14);
    const p = ((ms - ref) / 86400000 / synodic) % 1;
    return p < 0 ? p + 1 : p;
}
// The lit share of the moon's disc (0–1).
function illumination(p) {
    return (1 - Math.cos(p * 2 * Math.PI)) / 2;
}
function moonName(p) {
    const n = ["New moon", "Waxing crescent", "First quarter", "Waxing gibbous", "Full moon", "Waning gibbous", "Last quarter", "Waning crescent"];
    return n[Math.round(p * 8) % 8];
}

// "#rrggbb" or a Qt color → [r, g, b] 0–1.
function rgb(c) {
    if (typeof c === "string") {
        const h = c.replace("#", "");
        return [0, 2, 4].map(i => parseInt(h.slice(i, i + 2), 16) / 255);
    }
    return [c.r, c.g, c.b];
}
function mix(a, b, t) {
    const A = rgb(a), B = rgb(b);
    return A.map((v, i) => v + (B[i] - v) * t);
}
function hex(c) {
    return "#" + c.map(v => Math.round(Math.max(0, Math.min(1, v)) * 255).toString(16).padStart(2, "0")).join("");
}
function smooth(a, b, x) {
    const t = Math.max(0, Math.min(1, (x - a) / (b - a)));
    return t * t * (3 - 2 * t);
}

// The sky at a sun elevation: { colors: [top, middle, horizon], shade } as "#rrggbb",
// between the keyframes (tokens.json → weather.sky, ordered by elevation).
function skyAt(keys, elevation) {
    if (elevation <= keys[0].elevation)
        return { colors: keys[0].colors.slice(), shade: keys[0].shade };
    for (let i = 1; i < keys.length; i++) {
        const a = keys[i - 1], b = keys[i];
        if (elevation <= b.elevation) {
            const t = smooth(0, 1, (elevation - a.elevation) / (b.elevation - a.elevation));
            return { colors: a.colors.map((c, k) => hex(mix(c, b.colors[k], t))), shade: hex(mix(a.shade, b.shade, t)) };
        }
    }
    const last = keys[keys.length - 1];
    return { colors: last.colors.slice(), shade: last.shade };
}

// How much of the night it is (0 day … 1 night) at an elevation.
function nightness(elevation) {
    return 1 - smooth(-12, 2, elevation);
}
