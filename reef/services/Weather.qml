pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import qs.theme
import "weather.js" as W

// Current weather for the weather home widget, from wttr.in (curl, JSON format j1; read
// by weather.js, which the login screen shares).
// The place is Config home.weatherLocation (a city), or wttr.in's guess from the IP
// address when empty. It refreshes every weather-refresh, and only while a widget shows
// it: widgets call hold() and release().
Singleton {
    id: root

    property int _users: 0
    readonly property bool active: _users > 0
    function hold() { _users++; }
    function release() { _users = Math.max(0, _users - 1); }

    readonly property string location: Config.options.home.weatherLocation
    readonly property bool fahrenheit: Config.options.home.temperatureUnit === "f"

    property bool ready: false
    property string error: ""
    property real tempC: 0
    property real tempF: 0
    property int code: 0
    property string description: ""
    property string place: ""
    property bool night: false
    property real feelsC: 0
    property real feelsF: 0
    property real highC: 0
    property real highF: 0
    property real lowC: 0
    property real lowF: 0
    // The next few three-hourly readings: [{ time: "15:00", temp: "18°", icon }].
    property var forecast: []
    readonly property string feelsLike: Math.round(fahrenheit ? feelsF : feelsC) + "°"
    readonly property string high: Math.round(fahrenheit ? highF : highC) + "°"
    readonly property string low: Math.round(fahrenheit ? lowF : lowC) + "°"

    readonly property string temperature: Math.round(fahrenheit ? tempF : tempC) + "°"
    readonly property string icon: W.icon(code, night)

    function _parse(text) {
        try {
            const r = W.parse(text, fahrenheit);
            for (const k of Object.keys(r))
                root[k] = r[k];
            error = "";
            ready = true;
        } catch (e) {
            error = "Weather unavailable";
        }
    }

    function refresh() {
        if (fetcher.running)
            return;
        fetcher.command = ["curl", "-fsSL", "--max-time", "20", W.url(location)];
        fetcher.running = true;
    }

    onLocationChanged: if (active) refresh()

    Timer {
        running: root.active
        interval: Tokens.weatherRefresh
        repeat: true
        triggeredOnStart: true
        onTriggered: root.refresh()
    }

    Process {
        id: fetcher
        stdout: StdioCollector {
            onStreamFinished: if (text.trim() !== "") root._parse(text)
        }
        onExited: exitCode => {
            if (exitCode !== 0)
                root.error = "Weather unavailable";
        }
    }
}
