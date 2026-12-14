import QtQuick
import qs.theme
import qs.services
import qs.components

// Battery home widget: a ring on a surface-container-high circle that fills with the charge
// (primary; error when low), the battery icon and the percentage (an option). Without a
// battery it shows a plug and "Plugged in".
Item {
    id: root

    property var options: ({})
    property string size: "medium"
    property bool interactive: true
    readonly property real outlineRadius: Tokens.pill(width)
    readonly property real level: Battery.present ? Battery.level : 1

    implicitWidth: Tokens.widgetBatterySize
    implicitHeight: Tokens.widgetBatterySize

    Accessible.role: Accessible.StaticText
    Accessible.name: Battery.present ? Battery.label : I18n.tr("Plugged in")

    Rectangle {
        anchors.fill: parent
        radius: Tokens.pill(width)
        color: Colors.surfaceContainerHigh
    }

    Spring {
        id: fill
        spec: Motion.effectsDefault
        target: root.level
    }

    Canvas {
        id: ring
        anchors.fill: parent
        anchors.margins: Tokens.space3
        readonly property color track: Colors.surfaceContainerHighest
        readonly property color ink: Battery.low ? Colors.error : Colors.primary
        readonly property real value: fill.value
        onValueChanged: requestPaint()
        onTrackChanged: requestPaint()
        onInkChanged: requestPaint()
        onPaint: {
            const ctx = getContext("2d");
            ctx.reset();
            const w = Tokens.widgetBatteryRing, r = (Math.min(width, height) - w) / 2;
            const cx = width / 2, cy = height / 2, start = -Math.PI / 2;
            ctx.lineCap = "round";
            ctx.lineWidth = w;
            ctx.strokeStyle = track;
            ctx.beginPath();
            ctx.arc(cx, cy, r, 0, Math.PI * 2);
            ctx.stroke();
            if (value > 0.001) {
                ctx.strokeStyle = ink;
                ctx.beginPath();
                ctx.arc(cx, cy, r, start, start + Math.PI * 2 * Math.min(1, value));
                ctx.stroke();
            }
        }
    }

    Column {
        anchors.centerIn: parent

        Icon {
            anchors.horizontalCenter: parent.horizontalCenter
            name: Battery.present ? Battery.icon : "power"
            filled: true
            size: Tokens.widgetWeatherIcon
            color: Battery.low ? Colors.error : Colors.primary
        }
        StyledText {
            anchors.horizontalCenter: parent.horizontalCenter
            visible: root.options.percent !== false || !Battery.present
            style: Battery.present ? "widgetTemperature" : "optionLabel"
            rond: 100
            text: Battery.present ? Battery.percent : I18n.tr("Plugged in")
        }
        StyledText {
            anchors.horizontalCenter: parent.horizontalCenter
            visible: Battery.present && (Battery.charging || Battery.full)
            style: "optionLabel"
            color: Colors.on.surfaceVariant
            text: Battery.full ? I18n.tr("Charged") : I18n.tr("Charging")
        }
    }
}
