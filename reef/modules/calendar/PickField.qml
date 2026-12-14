import QtQuick
import Quickshell
import qs.theme
import qs.services
import qs.components

// A date or a time in the event dialog (apps/Calendar): "Fri 11 Dec" or "12:00" on a
// surface-container-highest field, primary-container while focused. Type it ("11 Dec",
// "2026-12-11", "11/12"; "930", "9:30 pm"), or use Up and Down or the wheel (a day, or
// 15 minutes).
//
//   PickField { mode: "time"; value: start; label: "Start time"; onPicked: d => … }
Item {
    id: root

    property string mode: "date"                 // date | time
    property date value: new Date()
    property string label: ""
    property bool readOnly: false
    signal picked(date value)

    readonly property string shown: mode === "date" ? Qt.formatDate(value, value.getFullYear() === new Date().getFullYear() ? "ddd d MMM" : "ddd d MMM yyyy")
        : Calendar.timeText(value)

    implicitWidth: Math.max(input.contentWidth, metrics.width) + Tokens.space3_5 * 2
    implicitHeight: Tokens.settingsButtonHeight
    opacity: readOnly ? Tokens.disabledOpacity + (1 - Tokens.disabledOpacity) / 2 : 1

    TextMetrics {
        id: metrics
        font: input.font
        text: root.mode === "date" ? I18n.tr("Wed 30 Sep") : "00:00 AM"
    }

    function step(d) {
        const v = new Date(value);
        if (mode === "date")
            v.setDate(v.getDate() + d);
        else {
            const m = v.getHours() * 60 + v.getMinutes();
            const snapped = d > 0 ? Math.floor(m / 15) * 15 + 15 : Math.ceil(m / 15) * 15 - 15;
            v.setHours(0, snapped, 0, 0);
        }
        picked(v);
    }

    function parse(text) {
        const t = text.trim().toLowerCase();
        const v = new Date(value);
        if (mode === "time") {
            const m = t.match(/^(\d{1,2})(?::?(\d{2}))?\s*(am|pm|a|p)?$/);
            if (!m)
                return null;
            let h = Number(m[1]);
            const mi = Number(m[2] ?? 0);
            if (m[3]?.startsWith("p") && h < 12)
                h += 12;
            if (m[3]?.startsWith("a") && h === 12)
                h = 0;
            if (h > 23 || mi > 59)
                return null;
            v.setHours(h, mi, 0, 0);
            return v;
        }
        let m = t.match(/^(\d{4})-(\d{1,2})-(\d{1,2})$/);
        if (m)
            return new Date(Number(m[1]), Number(m[2]) - 1, Number(m[3]), v.getHours(), v.getMinutes());
        m = t.match(/^(\d{1,2})[\/.](\d{1,2})(?:[\/.](\d{2,4}))?$/);
        if (m) {
            const y = m[3] ? Number(m[3].length === 2 ? "20" + m[3] : m[3]) : v.getFullYear();
            return new Date(y, Number(m[2]) - 1, Number(m[1]), v.getHours(), v.getMinutes());
        }
        // "11", "11 dec", "fri 11 dec 2027", "dec 11"
        const months = ["jan", "feb", "mar", "apr", "may", "jun", "jul", "aug", "sep", "oct", "nov", "dec"];
        const words = t.replace(/,/g, " ").split(/\s+/).filter(w => w !== "");
        let day = -1, month = v.getMonth(), year = v.getFullYear();
        for (const w of words) {
            const mi = months.indexOf(w.slice(0, 3));
            if (/^\d{4}$/.test(w))
                year = Number(w);
            else if (/^\d{1,2}$/.test(w))
                day = Number(w);
            else if (mi >= 0 && w.length >= 3 && !["mon", "tue", "wed", "thu", "fri", "sat", "sun"].includes(w.slice(0, 3)))
                month = mi;
        }
        if (day < 1 || day > new Date(year, month + 1, 0).getDate())
            return null;
        return new Date(year, month, day, v.getHours(), v.getMinutes());
    }

    Rectangle {
        anchors.fill: parent
        radius: Tokens.radiusMd
        color: input.activeFocus ? Colors.primaryContainer : Colors.surfaceContainerHighest
        border.width: input.activeFocus ? 2 : 0
        border.color: Colors.primary
    }
    TextInput {
        TypingSounds {}
        id: input
        anchors.fill: parent
        anchors.leftMargin: Tokens.space3_5
        anchors.rightMargin: Tokens.space3_5
        verticalAlignment: TextInput.AlignVCenter
        clip: true
        readOnly: root.readOnly
        font: Type.font("bodyLg", undefined, QsWindow.window?.textScale ?? 1)
        color: activeFocus ? Colors.on.primaryContainer : Colors.on.surface
        selectionColor: Colors.primary
        selectedTextColor: Colors.on.primary
        text: root.shown
        activeFocusOnTab: true
        Accessible.role: Accessible.EditableText
        Accessible.name: root.label
        Accessible.description: root.shown
        onActiveFocusChanged: if (activeFocus && !readOnly) selectAll()
        onEditingFinished: {
            const v = root.parse(text);
            if (v && !isNaN(v.getTime()))
                root.picked(v);
            text = Qt.binding(() => root.shown);
        }
        Keys.onUpPressed: if (!readOnly) root.step(1)
        Keys.onDownPressed: if (!readOnly) root.step(-1)
    }
    WheelHandler {
        enabled: !root.readOnly
        acceptedDevices: PointerDevice.Mouse | PointerDevice.TouchPad
        onWheel: event => root.step(event.angleDelta.y > 0 ? 1 : -1)
    }
}
