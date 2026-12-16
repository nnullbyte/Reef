import QtQuick
import qs.theme
import qs.services
import qs.components

// The weather lock widget, on tertiary-container: the condition's icon and the temperature
// (lock-tile-big); wide adds the place, the condition and the next hours (time, icon,
// temperature), large adds what it feels like and today's high and low.
LockTile {
    id: root

    color: Colors.tertiaryContainer
    readonly property color ink: Colors.on.tertiaryContainer

    readonly property bool reading: live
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

    Accessible.role: Accessible.StaticText
    Accessible.name: Weather.ready ? I18n.tr("Weather, %1, %2", Weather.temperature, Weather.description) : I18n.tr("Weather")

    Icon {
        x: root.pad
        y: root.pad
        name: Weather.ready ? Weather.icon : "cloud"
        size: Tokens.iconLg
        filled: true
        color: root.ink
    }
    Column {
        x: root.pad
        anchors.bottom: parent.bottom
        anchors.bottomMargin: root.pad
        StyledText {
            visible: root.size === "large"
            style: "bodySm"
            color: root.ink
            text: I18n.tr("Feels like %1", Weather.feelsLike) + " · " + Weather.high + " / " + Weather.low
        }
        StyledText {
            style: "lockTileBig"
            color: root.ink
            text: Weather.ready ? Weather.temperature : "–"
        }
        StyledText {
            visible: !root.wide
            width: root.innerW
            elide: Text.ElideRight
            style: "labelMd"
            color: root.ink
            text: Weather.description
        }
    }

    // Wide and large: where, what, and the next hours.
    Column {
        visible: root.wide
        anchors.right: parent.right
        anchors.rightMargin: root.pad
        y: root.pad
        StyledText {
            anchors.right: parent.right
            style: "labelLg"
            color: root.ink
            text: Weather.place
        }
        StyledText {
            anchors.right: parent.right
            style: "bodySm"
            color: root.ink
            text: Weather.description
        }
    }
    Row {
        visible: root.wide && Weather.forecast.length > 0
        anchors.right: parent.right
        anchors.rightMargin: root.pad
        anchors.bottom: parent.bottom
        anchors.bottomMargin: root.pad
        spacing: root.size === "large" ? Tokens.space4 : Tokens.space2
        Repeater {
            model: Weather.forecast
            Column {
                required property var modelData
                spacing: Tokens.spaceHalf
                StyledText {
                    anchors.horizontalCenter: parent.horizontalCenter
                    style: "labelMd"
                    color: root.ink
                    text: parent.modelData.temp
                }
                Icon {
                    anchors.horizontalCenter: parent.horizontalCenter
                    name: parent.modelData.icon
                    size: Tokens.iconSm
                    color: root.ink
                }
                StyledText {
                    anchors.horizontalCenter: parent.horizontalCenter
                    style: "labelSm"
                    color: root.ink
                    opacity: Tokens.widgetSecondaryOpacity
                    text: parent.modelData.time
                }
            }
        }
    }
}
