.pragma library

// wttr.in's JSON (format j1) for services/Weather and the login screen's Weather (sddm/).
// Pure functions, no QML.

// WWO condition codes (wttr.in) → Material Symbols.
function icon(c, isNight) {
    if (c === 113)
        return isNight ? "clear_night" : "clear_day";
    if (c === 116)
        return isNight ? "partly_cloudy_night" : "partly_cloudy_day";
    if (c === 119 || c === 122)
        return "cloud";
    if ([143, 248, 260].includes(c))
        return "foggy";
    if ([200, 386, 389, 392, 395].includes(c))
        return "thunderstorm";
    if ([179, 182, 185, 227, 230, 281, 284, 311, 314, 317, 320, 323, 326, 329, 332, 335, 338, 350, 362, 365, 368, 371, 374, 377].includes(c))
        return "weather_snowy";
    return "rainy";
}

// "06:12 AM" → minutes since midnight
function minutes(s) {
    const m = /(\d+):(\d+)\s*(AM|PM)/i.exec(s ?? "");
    if (!m)
        return -1;
    return (Number(m[1]) % 12 + (m[3].toUpperCase() === "PM" ? 12 : 0)) * 60 + Number(m[2]);
}

function url(location) {
    return "https://wttr.in/" + encodeURIComponent(location) + "?format=j1";
}

// The reading as Weather's properties: { tempC, tempF, code, description, place, feelsC,
// feelsF, highC, highF, lowC, lowF, forecast, night }. Throws on a reply it can't read.
function parse(text, fahrenheit) {
    const d = JSON.parse(text);
    const c = d.current_condition[0];
    const r = {
        tempC: Number(c.temp_C),
        tempF: Number(c.temp_F),
        code: Number(c.weatherCode),
        description: (c.weatherDesc?.[0]?.value ?? "").trim(),
        place: d.nearest_area?.[0]?.areaName?.[0]?.value ?? "",
        feelsC: Number(c.FeelsLikeC),
        feelsF: Number(c.FeelsLikeF)
    };
    const today = d.weather?.[0];
    r.highC = Number(today?.maxtempC ?? r.tempC);
    r.highF = Number(today?.maxtempF ?? r.tempF);
    r.lowC = Number(today?.mintempC ?? r.tempC);
    r.lowF = Number(today?.mintempF ?? r.tempF);
    // Three-hourly slots from now on, today then tomorrow.
    const hour = new Date().getHours();
    const slots = [];
    for (let day = 0; day < 2; day++) {
        for (const h of d.weather?.[day]?.hourly ?? []) {
            const at = Number(h.time) / 100;
            if (day === 0 && at <= hour)
                continue;
            slots.push({
                time: String(at).padStart(2, "0") + ":00",
                temp: Math.round(Number(fahrenheit ? h.tempF : h.tempC)) + "°",
                icon: icon(Number(h.weatherCode), at < 6 || at >= 20)
            });
        }
    }
    r.forecast = slots.slice(0, 4);
    const astro = d.weather?.[0]?.astronomy?.[0];
    const now = new Date();
    const mins = now.getHours() * 60 + now.getMinutes();
    const rise = minutes(astro?.sunrise), set = minutes(astro?.sunset);
    r.night = rise >= 0 && set >= 0 ? (mins < rise || mins >= set) : (now.getHours() < 6 || now.getHours() >= 19);
    return r;
}
