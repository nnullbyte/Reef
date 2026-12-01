pragma Singleton
import QtQuick
import Quickshell
import qs.theme
import "weather.js" as W

// Weather on the login screen (sddm/): wttr.in as on the desktop (weather.js), fetched with
// XMLHttpRequest, every weather-refresh while something shows it (hold() / release()).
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
    property var forecast: []
    readonly property string feelsLike: Math.round(fahrenheit ? feelsF : feelsC) + "°"
    readonly property string high: Math.round(fahrenheit ? highF : highC) + "°"
    readonly property string low: Math.round(fahrenheit ? lowF : lowC) + "°"
    readonly property string temperature: Math.round(fahrenheit ? tempF : tempC) + "°"
    readonly property string icon: W.icon(code, night)

    function refresh() {
        const x = new XMLHttpRequest();
        x.onreadystatechange = () => {
            if (x.readyState !== XMLHttpRequest.DONE)
                return;
            try {
                const r = W.parse(x.responseText, root.fahrenheit);
                for (const k of Object.keys(r))
                    root[k] = r[k];
                root.error = "";
                root.ready = true;
            } catch (e) {
                root.error = "Weather unavailable";
            }
        };
        x.open("GET", W.url(location));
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
