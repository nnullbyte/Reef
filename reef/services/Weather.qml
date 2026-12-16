pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import qs.theme
import "weather.js" as W

// The weather, from Open-Meteo (open-meteo.com: no key; weather.js builds the requests and
// reads the replies, and the login screen shares it). For the Weather app (M16), the weather
// home widget, the Spotlight, the digital clock and the lock screen.
//
// Places: Config weather.cities, searched with Open-Meteo's geocoding (search()); Open-Meteo
// can't guess where you are, so with none the app and widgets ask for a city. The city the
// widgets show is weather.home. The old wttr.in setting (home.weatherLocation) is looked up
// once and becomes the first city.
//
// Cost: nothing is fetched while nothing shows the weather. Widgets call hold() / release();
// the app holds it while open. Every weather-refresh it fetches, in one request, the home
// city (and, with the app open, every saved city).
Singleton {
    id: root

    readonly property var options: Config.options.weather
    readonly property bool fahrenheit: Config.options.home.temperatureUnit === "f"
    readonly property string windUnit: options.wind

    property int _users: 0
    readonly property bool active: _users > 0 || appOpen
    function hold() { _users++; }
    function release() { _users = Math.max(0, _users - 1); }

    // ── cities ──
    readonly property var cities: options.cities ?? []
    readonly property int homeIndex: Math.max(0, Math.min(options.home, cities.length - 1))
    readonly property var homeCity: cities[homeIndex] ?? null
    function key(c) {
        return c ? Number(c.lat).toFixed(3) + "," + Number(c.lon).toFixed(3) : "";
    }
    function addCity(c) {
        if (!c || c.lat === undefined)
            return;
        const i = cities.findIndex(x => key(x) === key(c));
        if (i >= 0) {
            current = i;
            return;
        }
        options.cities = cities.concat([{ name: c.name, region: c.region ?? "", timezone: c.timezone ?? "", lat: c.lat, lon: c.lon }]);
        current = cities.length - 1;
        refresh();
    }
    function removeCity(i) {
        if (i < 0 || i >= cities.length)
            return;
        const h = homeIndex;
        options.cities = cities.filter((_, k) => k !== i);
        if (i < h || (i === h && h >= cities.length))
            options.home = Math.max(0, h - 1);
        current = Math.max(0, Math.min(current > i ? current - 1 : current, cities.length - 1));
    }
    function moveCity(i, to) {
        if (i === to || i < 0 || to < 0 || i >= cities.length || to >= cities.length)
            return;
        const c = cities.slice();
        const [x] = c.splice(i, 1);
        c.splice(to, 0, x);
        const homeKey = key(homeCity), currentKey = key(cities[current]);
        options.cities = c;
        options.home = Math.max(0, c.findIndex(v => key(v) === homeKey));
        current = Math.max(0, c.findIndex(v => key(v) === currentKey));
    }
    function setHome(i) {
        if (i >= 0 && i < cities.length)
            options.home = i;
    }

    // ── readings ──
    // { "<lat,lon>": reading } (weather.js → parse()), kept while Reef runs.
    property var readings: ({})
    function readingOf(c) {
        return readings[key(c)] ?? null;
    }
    property string error: ""
    readonly property bool fetching: fetcher.running

    // The home city's reading, as the widgets read it.
    readonly property var homeReading: readingOf(homeCity)
    readonly property var _summary: homeReading ? W.summary(homeReading, fahrenheit) : null
    readonly property bool ready: _summary !== null
    readonly property real tempC: _summary?.tempC ?? 0
    readonly property real tempF: _summary?.tempF ?? 0
    readonly property int code: _summary?.code ?? 0
    readonly property string description: _summary ? describe(_summary.code) : (cities.length === 0 ? I18n.tr("Add a city") : error)
    readonly property string place: homeCity?.name ?? ""
    readonly property bool night: _summary?.night ?? false
    readonly property real feelsC: _summary?.feelsC ?? 0
    readonly property real feelsF: _summary?.feelsF ?? 0
    readonly property real highC: _summary?.highC ?? 0
    readonly property real highF: _summary?.highF ?? 0
    readonly property real lowC: _summary?.lowC ?? 0
    readonly property real lowF: _summary?.lowF ?? 0
    // The next few three-hourly readings: [{ time: "15:00", temp: "18°", icon }].
    readonly property var forecast: _summary?.forecast ?? []
    readonly property string feelsLike: Math.round(fahrenheit ? feelsF : feelsC) + "°"
    readonly property string high: Math.round(fahrenheit ? highF : highC) + "°"
    readonly property string low: Math.round(fahrenheit ? lowF : lowC) + "°"
    readonly property string temperature: Math.round(fahrenheit ? tempF : tempC) + "°"
    readonly property string icon: W.icon(code, night)

    function temp(c) {
        return W.tempText(c, fahrenheit);
    }
    function wind(kmh) {
        return W.wind(kmh, windUnit);
    }

    function refresh() {
        const places = appOpen ? cities : (homeCity ? [homeCity] : []);
        if (places.length === 0)
            return;
        if (fetcher.running) {
            fetcher.again = true;      // the places changed under it: fetch once more after
            return;
        }
        fetcher.places = places;
        fetcher.command = ["curl", "-fsSL", "--max-time", "20", W.url(places)];
        fetcher.running = true;
    }
    onCitiesChanged: if (active) refresh()
    onHomeCityChanged: if (active && !readingOf(homeCity)) refresh()
    onAppOpenChanged: if (appOpen && cities.some(c => !readingOf(c))) refresh()

    Timer {
        running: root.active
        interval: Tokens.weatherRefresh
        repeat: true
        triggeredOnStart: true
        onTriggered: root.refresh()
    }

    Process {
        id: fetcher
        property var places: []
        property bool again: false
        stdout: StdioCollector {
            onStreamFinished: {
                if (text.trim() === "")
                    return;
                try {
                    const list = W.parse(text);
                    const r = Object.assign({}, root.readings);
                    list.forEach((reading, i) => {
                        const c = fetcher.places[i];
                        if (c)
                            r[root.key(c)] = reading;
                    });
                    root.readings = r;
                    root.error = "";
                } catch (e) {
                    root.error = "Weather unavailable";
                }
            }
        }
        onExited: code => {
            if (code !== 0)
                root.error = "Weather unavailable";
            if (again) {
                again = false;
                Qt.callLater(root.refresh);
            }
        }
    }

    // ── place search (Open-Meteo's geocoding; Clock's world clock uses the same) ──
    property var results: []
    property bool searching: false
    property string query: ""
    function search(q) {
        query = String(q ?? "").trim();
        if (query.length < 2) {
            results = [];
            searcher.running = false;
            searching = false;
            return;
        }
        searcher.running = false;
        searcher.command = ["curl", "-fsSL", "--max-time", "10", W.searchUrl(query)];
        searching = true;
        searcher.running = true;
    }
    Process {
        id: searcher
        stdout: StdioCollector {
            onStreamFinished: {
                root.searching = false;
                try {
                    root.results = W.places(text);
                } catch (e) {
                    root.results = [];
                }
            }
        }
        onExited: code => {
            if (code !== 0)
                root.searching = false;
        }
    }

    // ── carrying over wttr.in's city (once) ──
    readonly property bool _needsMigration: Config.loaded && !options.migrated
    on_NeedsMigrationChanged: Qt.callLater(_migrate)
    Component.onCompleted: Qt.callLater(_migrate)
    function _migrate() {
        if (!_needsMigration || migrator.running)
            return;
        const old = String(Config.options.home.weatherLocation ?? "").trim();
        if (old === "" || cities.length > 0) {
            options.migrated = true;
            return;
        }
        migrator.command = ["curl", "-fsSL", "--max-time", "10", W.searchUrl(old.split(",")[0])];
        migrator.running = true;
    }
    Process {
        id: migrator
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    const r = W.places(text)[0];
                    if (r && root.cities.length === 0)
                        root.options.cities = [r];
                    root.options.migrated = true;
                } catch (e) {}
            }
        }
        // Offline: try again next time Reef starts.
    }

    // ── the app ──
    property bool appOpen: false
    property int current: 0            // the city the app shows (an index into cities)
    readonly property var currentCity: cities[Math.min(current, cities.length - 1)] ?? null
    function open(city) {
        const q = String(city ?? "").trim().toLowerCase();
        if (q !== "") {
            const i = cities.findIndex(c => c.name.toLowerCase() === q || c.name.toLowerCase().startsWith(q));
            if (i >= 0)
                current = i;
        }
        appOpen = true;
    }
    function close() {
        appOpen = false;
        forced = null;
    }
    // Opens the app on its city search (Settings → Apps → Weather → Add a city); the app reads
    // searchPending when it loads, or hears searchRequested when it's already open.
    signal searchRequested
    property bool searchPending: false
    function openSearch() {
        searchPending = true;
        open("");
        searchRequested();
    }

    // What the sky shows for a city at ms (its reading's hour; the forced scene when one is):
    // { scene, at, windKmh, windDir }.
    function sceneOf(city, reading, ms) {
        const offset = reading ? reading.offset : -new Date(ms).getTimezoneOffset() * 60;
        const c = W.conditionsAt(reading, ms);
        const out = { scene: c ? W.scene(c.code) : "clear", at: ms, windKmh: c?.windKmh ?? 10, windDir: c?.windDir ?? 270 };
        const f = forced;
        if (f) {
            out.scene = f.scene;
            if (f.minutes >= 0) {
                const day = Math.floor((Date.now() + offset * 1000) / 86400000) * 86400000 - offset * 1000;
                out.at = day + f.minutes * 60000 + (ms - Date.now());    // previews shift it
            }
            if (f.wind >= 0)
                out.windKmh = f.wind;
        }
        return out;
    }

    // Debug (reef weather scene …): force a scene, and optionally the time of day and wind,
    // so every scene can be reviewed. null = the real weather.
    // { scene: "rain", minutes: 1020 (or -1: now), wind: 30 (km/h, or -1: real) }
    property var forced: null
    readonly property var sceneNames: W.scenes()

    // The scenes' and compass points' names in the reader's language (weather.js keeps the
    // English ones, for the login screen).
    readonly property var _sceneText: ({
        "clear": I18n.trc("weather", "Clear"), "mostly-clear": I18n.tr("Mostly clear"),
        "partly-cloudy": I18n.tr("Partly cloudy"), "overcast": I18n.tr("Overcast"), "fog": I18n.tr("Fog"),
        "drizzle": I18n.tr("Drizzle"), "rain": I18n.tr("Rain"), "heavy-rain": I18n.tr("Heavy rain"),
        "freezing-rain": I18n.tr("Freezing rain"), "snow": I18n.tr("Snow"), "heavy-snow": I18n.tr("Heavy snow"),
        "sleet": I18n.tr("Sleet"), "thunderstorm": I18n.tr("Thunderstorm"),
        "thunderstorm-hail": I18n.tr("Thunderstorm with hail")
    })
    readonly property var _compassText: [I18n.tr("north"), I18n.tr("northeast"), I18n.tr("east"), I18n.tr("southeast"),
        I18n.tr("south"), I18n.tr("southwest"), I18n.tr("west"), I18n.tr("northwest")]
    function sceneName(s) {
        return _sceneText[s] ?? W.sceneName(s);
    }
    function describe(code) {
        return sceneName(W.scene(code));
    }
    function compass(deg) {
        return _compassText[Math.round((((deg % 360) + 360) % 360) / 45) % 8];
    }
    function force(scene, time, windKmh) {
        if (scene === "off" || scene === "") {
            forced = null;
            return "ok";
        }
        if (!W.scenes().includes(scene))
            return "Scenes: " + W.scenes().join(", ") + ", or off";  // i18n: keep (IPC)
        let minutes = -1;
        const m = String(time ?? "").match(/^(\d{1,2}):(\d{2})$/);
        if (m)
            minutes = Number(m[1]) * 60 + Number(m[2]);
        const w = Number(windKmh);
        forced = { scene: scene, minutes: minutes, wind: String(windKmh ?? "") !== "" && isFinite(w) ? w : -1 };
        return "ok";
    }
}
