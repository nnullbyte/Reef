import QtQuick
import qs.theme
import qs.services
import qs.components
import "../../services/weather.js" as W

// The next 24 hours (SURFACES.md → Weather → Hourly): time, icon, temperature and rain chance
// over 20%, with the sunrise and sunset as columns of their own. Pressing and dragging along
// it (or Left / Right while it's focused) previews the sky at that hour: `previewTime` is the
// hour's moment (0 when not previewing), which the app hands to the Sky; letting go (or
// Escape, or leaving it) springs the sky back to now. The wheel scrolls it.
GlassCard {
    id: root

    property var reading: null
    property bool twelve: false
    property real now: Date.now()
    property int scrubIndex: -1
    readonly property real previewTime: scrubIndex >= 0 && scrubIndex < items.length ? (scrubIndex === 0 ? 0 : items[scrubIndex].time) : 0

    icon: "schedule"
    label: reading ? W.outlook(hours, reading.offset, twelve) : ""
    implicitHeight: padding * 2 + Tokens.iconSm + Tokens.space2 + list.height

    activeFocusOnTab: true
    Accessible.role: Accessible.List
    Accessible.name: I18n.tr("Next 24 hours. %1", label)
    onActiveFocusChanged: if (!activeFocus) scrubIndex = -1
    Keys.onLeftPressed: _step(-1)
    Keys.onRightPressed: _step(1)
    Keys.onEscapePressed: event => {
        if (scrubIndex >= 0)
            scrubIndex = -1;
        else
            event.accepted = false;
    }
    function _step(d) {
        scrubIndex = Math.max(0, Math.min(items.length - 1, (scrubIndex < 0 ? 0 : scrubIndex) + d));
        list.positionViewAtIndex(scrubIndex, ListView.Contain);
    }

    readonly property var hours: reading ? W.upcoming(reading, now, 25) : []
    // The hours, with the sunrise and sunset in between: [{ time, kind, label, icon, temp, note }].
    readonly property var items: {
        if (!reading)
            return [];
        const out = [];
        const off = reading.offset;
        hours.forEach((h, i) => out.push({
            time: h.time, kind: "hour", label: i === 0 ? I18n.tr("Now") : W.hourText(h.time, off, twelve),
            icon: W.icon(h.code, !h.day), temp: Weather.temp(i === 0 ? reading.current.tempC : h.tempC),
            note: h.pop > 20 ? h.pop + "%" : "",
            name: (i === 0 ? I18n.tr("Now") : W.hhmm(h.time, off, twelve)) + ", " + Weather.temp(h.tempC) + ", " + Weather.describe(h.code) + (h.pop > 20 ? ", " + I18n.tr("%1% chance of rain", h.pop) : "")
        }));
        const end = hours.length ? hours[hours.length - 1].time : 0;
        for (const d of reading.daily) {
            for (const [kind, t] of [["sunrise", d.sunrise], ["sunset", d.sunset]]) {
                if (t <= now || t >= end)
                    continue;
                const h = hours.find(x => x.time <= t && x.time + 3600000 > t);
                out.push({
                    time: t, kind: kind, label: W.hhmm(t, off, twelve), icon: "wb_twilight",
                    temp: h ? Weather.temp(h.tempC) : "", note: kind === "sunrise" ? I18n.tr("Sunrise") : I18n.tr("Sunset"),
                    name: (kind === "sunrise" ? "Sunrise at " : "Sunset at ") + W.hhmm(t, off, twelve)
                });
            }
        }
        return out.sort((a, b) => a.time - b.time);
    }

    ListView {
        id: list
        parent: root.body
        width: parent.width
        height: Tokens.weatherHour * 2
        orientation: ListView.Horizontal
        interactive: false
        clip: true
        boundsBehavior: Flickable.StopAtBounds
        model: root.items
        spacing: Math.max(0, (width - Tokens.weatherHour * Math.floor(width / Tokens.weatherHour)) / Math.max(1, Math.floor(width / Tokens.weatherHour) - 1))

        delegate: Item {
            id: column
            required property var modelData
            required property int index
            readonly property bool scrubbed: root.scrubIndex === index
            width: Tokens.weatherHour
            height: list.height
            Accessible.role: Accessible.ListItem
            Accessible.name: modelData.name

            Rectangle {
                anchors.fill: parent
                radius: Tokens.pill(width)
                color: Qt.rgba(root.ink.r, root.ink.g, root.ink.b, Tokens.weatherScrubOpacity)
                border.width: 2
                border.color: root.ink
                opacity: column.scrubbed ? 1 : 0
                Behavior on opacity {
                    MotionAnimation { spec: Motion.effectsFast }
                }
            }
            Column {
                anchors.centerIn: parent
                spacing: Tokens.space2
                StyledText {
                    anchors.horizontalCenter: parent.horizontalCenter
                    style: column.modelData.kind === "hour" ? "bodyLg" : "labelLg"
                    color: root.ink
                    text: column.modelData.label
                }
                Icon {
                    anchors.horizontalCenter: parent.horizontalCenter
                    name: column.modelData.icon
                    filled: true
                    size: Tokens.iconLg
                    color: root.ink
                }
                StyledText {
                    anchors.horizontalCenter: parent.horizontalCenter
                    style: "labelMd"
                    color: root.ink
                    text: column.modelData.note
                    height: Tokens.space4
                }
                StyledText {
                    anchors.horizontalCenter: parent.horizontalCenter
                    style: "bodyLg"
                    color: root.ink
                    text: column.modelData.temp
                }
            }
        }

        // Press and drag to preview; the wheel scrolls.
        MouseArea {
            anchors.fill: parent
            preventStealing: true
            cursorShape: Qt.PointingHandCursor
            function pick(mx) {
                const i = list.indexAt(mx + list.contentX, list.height / 2);
                if (i >= 0)
                    root.scrubIndex = i;
                edge.direction = mx < Tokens.weatherHour ? -1 : mx > width - Tokens.weatherHour ? 1 : 0;
            }
            onPressed: mouse => {
                root.forceActiveFocus();
                pick(mouse.x);
            }
            onPositionChanged: mouse => pick(mouse.x)
            onReleased: {
                root.scrubIndex = -1;
                edge.direction = 0;
            }
            onCanceled: {
                root.scrubIndex = -1;
                edge.direction = 0;
            }
            onWheel: wheel => {
                const d = wheel.angleDelta.x !== 0 ? wheel.angleDelta.x : wheel.angleDelta.y;
                list.contentX = Math.max(0, Math.min(list.contentWidth - list.width, list.contentX - d));
            }
        }
        // While scrubbing at an edge, the strip scrolls on.
        Timer {
            id: edge
            property int direction: 0
            interval: 16
            repeat: true
            running: direction !== 0
            onTriggered: {
                list.contentX = Math.max(0, Math.min(list.contentWidth - list.width, list.contentX + direction * Tokens.space2));
                const i = list.indexAt((direction < 0 ? 0 : list.width - 1) + list.contentX, list.height / 2);
                if (i >= 0)
                    root.scrubIndex = i;
            }
        }
    }
}
