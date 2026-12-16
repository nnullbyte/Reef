import QtQuick
import QtQuick.Shapes
import qs.theme
import qs.services
import qs.components
import "../../services/weather.js" as W

// The details (SURFACES.md → Weather → Details): Feels like, Wind (with a compass), Humidity,
// UV index (a meter), Rain, Sunrise and sunset (an arc with the sun on it), Pressure,
// Visibility and Moon. Wide: the first six as two columns of weather-detail squares beside
// the 10 days (this item), the last three in a row under both (at restY, fullWidth wide).
// Narrow: all in a grid of squares.
Item {
    id: root

    property var reading: null
    property real now: Date.now()
    property real shownTime: now
    property bool twelve: false
    property real lat: 0
    property color shade: "black"
    property real snow: 0
    property bool wide: true
    property real fullWidth: width
    property real gap: Tokens.space4
    property real square: Tokens.weatherDetail
    property real restY: 0

    readonly property var cards: [feels, windCard, humidity, uv, rain, sun, pressure, visibility, moon]
    readonly property real sideHeight: square * 3 + gap * 2
    readonly property real restHeight: square
    readonly property int columns: wide ? 2 : Math.max(2, Math.floor((width + gap) / (square + gap)))
    readonly property real cell: wide ? square : (width - gap * (columns - 1)) / columns
    height: wide ? sideHeight : Math.ceil(cards.length / columns) * (cell + gap) - gap

    function place(i) {
        if (wide && i >= 6) {
            const w = (fullWidth - gap * 2) / 3;
            return { x: -x + (i - 6) * (w + gap), y: restY, w: w, h: square };
        }
        const c = i % columns, r = Math.floor(i / columns);
        return { x: c * (cell + gap), y: r * (cell + gap), w: cell, h: cell };
    }

    readonly property var c: W.conditionsAt(reading, shownTime) ?? reading?.current ?? null
    readonly property var day: reading ? W.dayOf(reading, shownTime) : null
    readonly property int offset: reading?.offset ?? 0
    readonly property var windNow: Weather.wind(c?.windKmh ?? 0)
    readonly property var gust: Weather.wind(reading?.current.gustKmh ?? 0)

    DetailCard {
        id: feels
        readonly property var p: root.place(0)
        x: p.x; y: p.y; width: p.w; height: p.h
        shade: root.shade
        snow: root.snow
        icon: "thermostat"
        label: I18n.tr("Feels like")
        value: root.reading ? Weather.temp(root.reading.current.feelsC) : ""
        note: {
            const r = root.reading?.current;
            if (!r)
                return "";
            const d = r.feelsC - r.tempC;
            if (Math.abs(d) < 1.5)
                return I18n.tr("Close to the actual temperature.");
            if (d < 0)
                return r.windKmh > 12 ? I18n.tr("Wind makes it feel colder.") : I18n.tr("Feels colder than it is.");
            return r.humidity > 60 ? I18n.tr("Humidity makes it feel warmer.") : I18n.tr("Feels warmer than it is.");
        }
    }

    DetailCard {
        id: windCard
        readonly property var p: root.place(1)
        x: p.x; y: p.y; width: p.w; height: p.h
        shade: root.shade
        snow: root.snow
        icon: "air"
        label: I18n.tr("Wind")
        value: String(root.windNow.value)
        unit: root.windNow.unit
        note: root.reading ? I18n.tr("Gusts %1 · from the %2", root.gust.value, Weather.compass(root.c?.windDir ?? 0)) : ""
        // The compass: N at the top, the arrow pointing where the wind goes.
        Item {
            id: compass
            readonly property real size: Math.min(Tokens.weatherCompass, windCard.noteTop)
            anchors.right: parent.right
            width: size
            height: size
            Accessible.ignored: true
            Shape {
                anchors.fill: parent
                preferredRendererType: Shape.CurveRenderer
                ShapePath {
                    strokeColor: Qt.rgba(windCard.ink.r, windCard.ink.g, windCard.ink.b, 0.45)
                    strokeWidth: 2
                    strokeStyle: ShapePath.DashLine
                    dashPattern: [1, 2.5]
                    fillColor: "transparent"
                    PathAngleArc {
                        centerX: compass.size / 2
                        centerY: compass.size / 2
                        radiusX: compass.size / 2 - 2
                        radiusY: compass.size / 2 - 2
                        sweepAngle: 360
                    }
                }
            }
            StyledText {
                anchors.horizontalCenter: parent.horizontalCenter
                y: Tokens.space1
                style: "labelSm"
                color: windCard.ink
                text: I18n.tr("N")
            }
            Shape {
                anchors.fill: parent
                rotation: (root.c?.windDir ?? 0) + 180
                preferredRendererType: Shape.CurveRenderer
                ShapePath {
                    strokeColor: windCard.ink
                    strokeWidth: 3
                    fillColor: "transparent"
                    capStyle: ShapePath.RoundCap
                    joinStyle: ShapePath.RoundJoin
                    startX: compass.size / 2
                    startY: compass.size * 0.8
                    PathLine { x: compass.size / 2; y: compass.size * 0.22 }
                    PathMove { x: compass.size * 0.4; y: compass.size * 0.33 }
                    PathLine { x: compass.size / 2; y: compass.size * 0.22 }
                    PathLine { x: compass.size * 0.6; y: compass.size * 0.33 }
                }
            }
        }
    }

    DetailCard {
        id: humidity
        readonly property var p: root.place(2)
        x: p.x; y: p.y; width: p.w; height: p.h
        shade: root.shade
        snow: root.snow
        icon: "humidity_percentage"
        label: I18n.tr("Humidity")
        value: root.reading ? Math.round(root.reading.current.humidity) + "%" : ""
        note: root.reading ? I18n.tr("Dew point ") + Weather.temp(root.reading.current.dewC) : ""
    }

    DetailCard {
        id: uv
        readonly property var p: root.place(3)
        readonly property real index: root.reading?.current.uv ?? 0
        x: p.x; y: p.y; width: p.w; height: p.h
        shade: root.shade
        snow: root.snow
        icon: "light_mode"
        label: I18n.tr("UV index")
        value: String(Math.round(index))
        note: index < 3 ? I18n.tr("Low") : index < 6 ? I18n.tr("Moderate") : index < 8 ? I18n.tr("High") : index < 11 ? I18n.tr("Very high") : I18n.tr("Extreme")
        Rectangle {
            y: uv.noteTop - height - Tokens.space2
            width: parent.width
            height: Tokens.weatherBar
            radius: Tokens.pill(height)
            gradient: Gradient {
                orientation: Gradient.Horizontal
                GradientStop { position: 0; color: Tokens.weather.uv[0] }
                GradientStop { position: 0.25; color: Tokens.weather.uv[1] }
                GradientStop { position: 0.5; color: Tokens.weather.uv[2] }
                GradientStop { position: 0.75; color: Tokens.weather.uv[3] }
                GradientStop { position: 1; color: Tokens.weather.uv[4] }
            }
            Rectangle {
                width: Tokens.weatherDot
                height: width
                radius: Tokens.pill(width)
                anchors.verticalCenter: parent.verticalCenter
                x: parent.width * Math.min(1, uv.index / 11) - width / 2
                color: uv.ink
                border.width: 2
                border.color: root.shade
            }
        }
    }

    DetailCard {
        id: rain
        readonly property var p: root.place(4)
        x: p.x; y: p.y; width: p.w; height: p.h
        shade: root.shade
        snow: root.snow
        icon: "rainy"
        label: I18n.tr("Rain")
        value: root.day ? root.day.pop + "%" : ""
        note: {
            if (!root.day)
                return "";
            if (root.day.snow > 0.1)
                return I18n.tr("%1 cm of snow today", Math.round(root.day.snow * 10) / 10);
            if (root.day.precip >= 0.1)
                return I18n.tr("%1 mm today", Math.round(root.day.precip * 10) / 10);
            return I18n.tr("None expected today");
        }
    }

    DetailCard {
        id: sun
        readonly property var p: root.place(5)
        // The next of the day's sunrise or sunset.
        readonly property bool beforeRise: root.day && root.shownTime < root.day.sunrise
        readonly property bool afterSet: root.day && root.shownTime >= root.day.sunset
        readonly property real t: root.day ? (root.shownTime - root.day.sunrise) / Math.max(1, root.day.sunset - root.day.sunrise) : 0
        x: p.x; y: p.y; width: p.w; height: p.h
        shade: root.shade
        snow: root.snow
        icon: "wb_twilight"
        label: beforeRise || afterSet ? I18n.tr("Sunrise") : I18n.tr("Sunset")
        value: {
            if (!root.day)
                return "";
            if (afterSet) {
                const next = root.reading.daily.find(d => d.sunrise > root.shownTime);
                return next ? W.hhmm(next.sunrise, root.offset, root.twelve) : "";
            }
            return W.hhmm(beforeRise ? root.day.sunrise : root.day.sunset, root.offset, root.twelve);
        }
        note: root.day ? (beforeRise || afterSet ? I18n.tr("Sunset ") + W.hhmm(root.day.sunset, root.offset, root.twelve) : I18n.tr("Sunrise ") + W.hhmm(root.day.sunrise, root.offset, root.twelve)) : ""
        Item {
            id: arc
            y: sun.valueBottom + Tokens.space3
            width: parent.width
            height: Math.max(0, sun.noteTop - y - Tokens.space1)
            Shape {
                anchors.fill: parent
                preferredRendererType: Shape.CurveRenderer
                ShapePath {
                    strokeColor: Qt.rgba(sun.ink.r, sun.ink.g, sun.ink.b, Tokens.weatherTrackOpacity * 2.5)
                    strokeWidth: 2
                    fillColor: "transparent"
                    startX: 0
                    startY: arc.height
                    PathQuad { x: arc.width; y: arc.height; controlX: arc.width / 2; controlY: -arc.height * 0.9 }
                }
            }
            Rectangle {
                visible: sun.t >= 0 && sun.t <= 1
                readonly property real tt: Math.max(0, Math.min(1, sun.t))
                width: Tokens.weatherDot
                height: width
                radius: Tokens.pill(width)
                // On the quadratic: B(t) = (1-t)²P0 + 2(1-t)tP1 + t²P2.
                x: arc.width * tt - width / 2
                y: (1 - tt) * (1 - tt) * arc.height + 2 * (1 - tt) * tt * (-arc.height * 0.9) + tt * tt * arc.height - height / 2
                color: Tokens.weather.sun.disc
            }
        }
    }

    DetailCard {
        id: pressure
        readonly property var p: root.place(6)
        x: p.x; y: p.y; width: p.w; height: p.h
        shade: root.shade
        snow: root.snow
        icon: "compress"
        label: I18n.tr("Pressure")
        value: root.reading ? String(Math.round(root.reading.current.pressure)) : ""
        unit: "hPa"
    }

    DetailCard {
        id: visibility
        readonly property var p: root.place(7)
        readonly property real m: root.reading?.current.visibility ?? 0
        x: p.x; y: p.y; width: p.w; height: p.h
        shade: root.shade
        snow: root.snow
        icon: "visibility"
        label: I18n.tr("Visibility")
        value: m >= 1000 ? String(Math.round(m / 1000)) : String(Math.round(m / 50) * 50)
        unit: m >= 1000 ? "km" : "m"
        note: m >= 10000 ? I18n.tr("Clear view") : m >= 4000 ? I18n.tr("Haze") : m >= 1000 ? I18n.tr("Mist") : I18n.tr("Fog")
    }

    DetailCard {
        id: moon
        readonly property var p: root.place(8)
        readonly property real phase: W.moonPhase(root.shownTime)
        x: p.x; y: p.y; width: p.w; height: p.h
        shade: root.shade
        snow: root.snow
        icon: "bedtime"
        label: I18n.tr("Moon")
        value: Math.round((1 - Math.cos(phase * 2 * Math.PI)) * 50) + "%"
        note: W.moonName(phase)
        MoonShape {
            readonly property real size: Math.min(Tokens.weatherMoon, moon.noteTop)
            anchors.right: parent.right
            width: size
            height: size
            phase: moon.phase
            south: root.lat < 0
            glow: false
            earthshine: 0.22
        }
    }
}
