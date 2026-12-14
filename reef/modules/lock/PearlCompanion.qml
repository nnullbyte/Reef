import QtQuick
import qs.theme
import qs.services
import qs.components

// The line under the locked Pearl (SURFACES.md → Lock screen → Pearl; lock.pearl.companion),
// on the lock screen and the login screen:
//
//   date      "Tuesday 1 December"
//   greeting  "Good morning, <your first name>"
//   weather   the condition's icon, the temperature and the condition
//   battery   the battery's icon, its level and whether it's charging (only with one)
//   text      lock.pearl.companionText
//
// `lock-companion` text in on-surface, a glyph (icon-md) before it when it has one. Reads
// the weather only while it's shown (`live`).
//
//   PearlCompanion { kind: "greeting"; live: visible }
Row {
    id: root

    property string kind: "none"
    property string custom: ""
    property bool live: false

    readonly property string firstName: Lock.displayName.split(" ")[0] ?? ""
    readonly property string greeting: {
        const h = Time.now.getHours();
        const part = h >= 5 && h < 12 ? I18n.tr("Good morning") : h >= 12 && h < 18 ? I18n.tr("Good afternoon") : I18n.tr("Good evening");
        return firstName !== "" ? part + ", " + firstName : part;
    }
    readonly property string icon: kind === "weather" && Weather.ready ? Weather.icon
        : kind === "battery" && Battery.present ? Battery.icon : ""
    readonly property string text: {
        switch (kind) {
        case "date":
            return Time.date;
        case "greeting":
            return greeting;
        case "weather":
            return Weather.ready ? Weather.temperature + (Weather.description !== "" ? " · " + Weather.description : "") : "";
        case "battery":
            return Battery.present ? Battery.percent + (Battery.charging ? " · Charging" : "") : "";
        case "text":
            return custom.trim();
        }
        return "";
    }
    readonly property bool any: text !== ""

    spacing: Tokens.space2
    Accessible.role: Accessible.StaticText
    Accessible.name: kind === "battery" ? Battery.label : text

    // The weather reads only while someone holds it.
    readonly property bool reading: live && kind === "weather"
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

    Icon {
        anchors.verticalCenter: parent.verticalCenter
        visible: root.icon !== ""
        name: root.icon
        size: Tokens.iconMd
        color: root.kind === "battery" && Battery.low ? Colors.error : Colors.on.surface
    }
    StyledText {
        anchors.verticalCenter: parent.verticalCenter
        style: "lockCompanion"
        color: Colors.on.surface
        text: root.text
    }
}
