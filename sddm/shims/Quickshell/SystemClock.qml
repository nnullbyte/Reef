import QtQuick

// Quickshell's SystemClock for the login screen (sddm/): `date`, `hours`, `minutes` and
// `seconds`, updated on each boundary of `precision`.
QtObject {
    id: root

    enum Precision {
        Hours,
        Minutes,
        Seconds
    }
    property int precision: SystemClock.Seconds
    property bool enabled: true
    property date date: new Date()
    readonly property int hours: date.getHours()
    readonly property int minutes: date.getMinutes()
    readonly property int seconds: date.getSeconds()

    function _tick() {
        const now = new Date();
        date = now;
        const step = precision === SystemClock.Seconds ? 1000 : precision === SystemClock.Minutes ? 60000 : 3600000;
        _timer.interval = step - now.getTime() % step + 5;
        _timer.restart();
    }
    onEnabledChanged: if (enabled) _tick()
    onPrecisionChanged: _tick()
    Component.onCompleted: _tick()

    property Timer _timer: Timer {
        running: root.enabled
        onTriggered: root._tick()
    }
}
