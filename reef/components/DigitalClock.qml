import QtQuick
import qs.theme
import qs.services

// The digital clock face (the clock home widget's digital face; the Pearl's). Laid out for
// a 260px face (power-clock-size) and scaled with `size`, clock-digital-padding inside the
// shape (wavy shapes add their dip), so the time never crowds the edge. Above the time, the
// weather (its icon and temperature, once known); below it, the date in an accent pill.
// Draws no face of its own: it sits on the widget's shape or the Pearl.
//
//   DigitalClock { size: Tokens.widgetClockSize; ink: …; softInk: …; accent: …; accentInk: … }
Item {
    id: root

    property real size: Tokens.powerClockSize
    property string shape: "circle"
    property bool date: true
    property bool weather: true
    property color ink: Colors.on.surface
    property color softInk: Colors.on.surfaceVariant
    property color accent: Colors.primary
    property color accentInk: Colors.on.primary

    readonly property real k: size / Tokens.powerClockSize
    readonly property var _def: Shapes.defs[shape] ?? Shapes.defs.circle
    readonly property real dip: (_def.kind === "polygon" ? 1 - Math.cos(Math.PI / _def.n) : _def.depth ?? 0) * size / 2
    readonly property real room: size - (Tokens.clockDigitalPadding * k + dip) * 2

    implicitWidth: size
    implicitHeight: size
    Accessible.role: Accessible.StaticText
    Accessible.name: I18n.tr("Time %1", Time.time) + (date ? ", " + I18n.date(Time.now, "dddd d MMMM") : "")

    // Weather reads only while someone holds it.
    readonly property bool reading: weather && visible
    property bool _held: false
    function _sync() {
        if (reading === _held)
            return;
        _held = reading;
        reading ? Weather.hold() : Weather.release();
    }
    onReadingChanged: _sync()
    Component.onCompleted: _sync()
    Component.onDestruction: if (_held) Weather.release()

    Column {
        anchors.centerIn: parent
        width: root.room
        spacing: Tokens.space1 * root.k

        Row {
            anchors.horizontalCenter: parent.horizontalCenter
            visible: root.weather && Weather.ready
            spacing: Tokens.space1 * root.k
            Icon {
                anchors.verticalCenter: parent.verticalCenter
                name: Weather.icon
                size: Tokens.iconMd * root.k
                color: root.softInk
            }
            StyledText {
                anchors.verticalCenter: parent.verticalCenter
                style: "clockDigitalLabel"
                font.pixelSize: Type.size("clockDigitalLabel") * root.k
                lineHeight: Type.lineHeight("clockDigitalLabel") * root.k
                color: root.softInk
                text: Weather.temperature
            }
        }

        TextMetrics {
            id: timeMetrics
            font: Type.font("clockDigital", { ROND: 100 }, root.k)
            text: Time.time
        }
        StyledText {
            anchors.horizontalCenter: parent.horizontalCenter
            style: "clockDigital"
            rond: 100
            // Fits the room inside the padding, whatever the time format.
            readonly property real fit: Math.min(1, root.room / Math.max(1, timeMetrics.advanceWidth))
            font.pixelSize: Type.size("clockDigital") * root.k * fit
            font.letterSpacing: Type.spec("clockDigital").letterSpacing * root.k * fit
            lineHeight: Type.lineHeight("clockDigital") * root.k * fit
            font.features: ({ tnum: 1 })
            color: root.ink
            text: Time.time
        }

        Rectangle {
            anchors.horizontalCenter: parent.horizontalCenter
            visible: root.date
            width: dateText.implicitWidth + Tokens.space3 * 2 * root.k
            height: Tokens.clockDigitalPill * root.k
            radius: Tokens.pill(height)
            color: root.accent
            StyledText {
                id: dateText
                anchors.centerIn: parent
                style: "clockDigitalLabel"
                font.pixelSize: Type.size("clockDigitalLabel") * root.k
                lineHeight: Type.lineHeight("clockDigitalLabel") * root.k
                color: root.accentInk
                text: I18n.date(Time.now, "ddd d MMM")
            }
        }
    }
}
