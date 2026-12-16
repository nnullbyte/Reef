pragma Singleton
import QtQuick
import Quickshell
import qs.theme
import "weather.js" as W

// Weather on the login screen (sddm/): Open-Meteo as on the desktop (weather.js), for the
// home city Reef exported (weather.cities, weather.home), fetched with XMLHttpRequest every
// weather-refresh while something shows it (hold() / release()).
Singleton {
    id: root

    property int _users: 0
    readonly property bool active: _users > 0
    function hold() { _users++; }
    function release() { _users = Math.max(0, _users - 1); }

    readonly property var options: Config.options.weather ?? ({})
    readonly property bool fahrenheit: Config.options.home.temperatureUnit === "f"
    readonly property var cities: options.cities ?? []
    readonly property var homeCity: cities[Math.max(0, Math.min(options.home ?? 0, cities.length - 1))] ?? null

    property var homeReading: null
    property string error: ""
    readonly property var _summary: homeReading ? W.summary(homeReading, fahrenheit) : null
    readonly property bool ready: _summary !== null
    readonly property real tempC: _summary?.tempC ?? 0
    readonly property real tempF: _summary?.tempF ?? 0
    readonly property int code: _summary?.code ?? 0
    readonly property string description: _summary ? (_sceneText[W.scene(_summary.code)] ?? _summary.description) : error
    // As services/Weather's: the scenes' names in the exported language.
    readonly property var _sceneText: ({
        "clear": I18n.trc("weather", "Clear"), "mostly-clear": I18n.tr("Mostly clear"),
        "partly-cloudy": I18n.tr("Partly cloudy"), "overcast": I18n.tr("Overcast"), "fog": I18n.tr("Fog"),
        "drizzle": I18n.tr("Drizzle"), "rain": I18n.tr("Rain"), "heavy-rain": I18n.tr("Heavy rain"),
        "freezing-rain": I18n.tr("Freezing rain"), "snow": I18n.tr("Snow"), "heavy-snow": I18n.tr("Heavy snow"),
        "sleet": I18n.tr("Sleet"), "thunderstorm": I18n.tr("Thunderstorm"),
        "thunderstorm-hail": I18n.tr("Thunderstorm with hail")
    })
    readonly property string place: homeCity?.name ?? ""
    readonly property bool night: _summary?.night ?? false
    readonly property real feelsC: _summary?.feelsC ?? 0
    readonly property real feelsF: _summary?.feelsF ?? 0
    readonly property real highC: _summary?.highC ?? 0
    readonly property real highF: _summary?.highF ?? 0
    readonly property real lowC: _summary?.lowC ?? 0
    readonly property real lowF: _summary?.lowF ?? 0
    readonly property var forecast: _summary?.forecast ?? []
    readonly property string feelsLike: Math.round(fahrenheit ? feelsF : feelsC) + "°"
    readonly property string high: Math.round(fahrenheit ? highF : highC) + "°"
    readonly property string low: Math.round(fahrenheit ? lowF : lowC) + "°"
    readonly property string temperature: Math.round(fahrenheit ? tempF : tempC) + "°"
    readonly property string icon: W.icon(code, night)

    function refresh() {
        if (!homeCity)
            return;
        const x = new XMLHttpRequest();
        x.onreadystatechange = () => {
            if (x.readyState !== XMLHttpRequest.DONE)
                return;
            try {
                root.homeReading = W.parse(x.responseText)[0];
                root.error = "";
            } catch (e) {
                root.error = "Weather unavailable";
            }
        };
        x.open("GET", W.url([homeCity]));
        x.send();
    }

    property Timer _timer: Timer {
        running: root.active
        interval: Tokens.weatherRefresh
        repeat: true
        triggeredOnStart: true
        onTriggered: root.refresh()
    }
}
