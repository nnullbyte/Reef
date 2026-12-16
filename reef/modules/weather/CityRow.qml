import QtQuick
import Quickshell.Widgets
import qs.theme
import qs.services
import qs.components
import "../../services/weather.js" as W

// A saved city in the Weather sidebar (SURFACES.md → Weather → Sidebar): a small card of its
// own scene (a still Sky, radius-lg, weather-city-row tall) under its shade, with the city,
// its local time and condition, the temperature (title-md-emphasized) and today's high and
// low. The current one has a primary ring. Hovering or focusing it shows its remove button
// in place of the temperature. Keys: Enter shows it, Up/Down move, Ctrl+Up/Down reorder,
// Delete removes it.
FocusScope {
    id: root

    required property var city
    required property int index
    property bool current: false
    property bool dragging: false
    property bool showSky: true
    readonly property var reading: Weather.readingOf(city)
    readonly property var scene: Weather.sceneOf(city, reading, now)
    readonly property var today: reading ? W.dayOf(reading, Date.now()) : null
    readonly property bool twelve: Clock.twelveHour
    property real now: Date.now()

    signal selected
    signal moveRequested(int to)
    signal removeRequested

    implicitHeight: Tokens.weatherCityRow
    activeFocusOnTab: true
    Accessible.role: Accessible.Button
    Accessible.name: city.name + (reading ? ", " + Weather.temp(reading.current.tempC) + ", " + Weather.sceneName(scene.scene) : "")

    Keys.onReturnPressed: selected()
    Keys.onSpacePressed: selected()
    Keys.onDeletePressed: removeRequested()
    Keys.onUpPressed: event => {
        if (event.modifiers & Qt.ControlModifier)
            moveRequested(index - 1);
        else
            nextItemInFocusChain(false)?.forceActiveFocus();
    }
    Keys.onDownPressed: event => {
        if (event.modifiers & Qt.ControlModifier)
            moveRequested(index + 1);
        else
            nextItemInFocusChain(true)?.forceActiveFocus();
    }

    Timer {
        interval: 30000
        running: root.visible
        repeat: true
        onTriggered: root.now = Date.now()
    }

    ClippingRectangle {
        id: card
        anchors.fill: parent
        radius: Tokens.radiusLg
        color: sky.shade
        scale: root.dragging ? 1.03 : 1

        Sky {
            id: sky
            anchors.fill: parent
            visible: root.showSky
            mini: true
            running: false
            live: false
            lat: root.city.lat
            lon: root.city.lon
            at: root.scene.at
            scene: root.scene.scene
            windKmh: root.scene.windKmh
            windDir: root.scene.windDir
        }
        Rectangle {
            anchors.fill: parent
            color: Qt.rgba(sky.shade.r, sky.shade.g, sky.shade.b, Tokens.weatherCardOpacity * 0.7)
        }

        Column {
            anchors.left: parent.left
            anchors.leftMargin: Tokens.space3_5
            anchors.right: right.left
            anchors.rightMargin: Tokens.space2
            anchors.verticalCenter: parent.verticalCenter
            StyledText {
                width: parent.width
                elide: Text.ElideRight
                style: "titleMdEmphasized"
                color: Tokens.weather.onWeather
                text: root.city.name
            }
            StyledText {
                width: parent.width
                elide: Text.ElideRight
                style: "bodySm"
                color: Tokens.weather.onWeather
                text: root.reading ? W.hhmm(root.now, root.reading.offset, root.twelve) + " · " + Weather.sceneName(root.scene.scene) : root.city.region
            }
        }
        Column {
            id: right
            anchors.right: parent.right
            anchors.rightMargin: Tokens.space3_5
            anchors.verticalCenter: parent.verticalCenter
            opacity: removeButton.shown ? 0 : 1
            visible: root.reading !== null
            StyledText {
                anchors.right: parent.right
                style: "titleMdEmphasized"
                rond: 100
                color: Tokens.weather.onWeather
                text: root.reading ? Weather.temp(root.reading.current.tempC) : ""
            }
            StyledText {
                anchors.right: parent.right
                style: "bodySm"
                color: Tokens.weather.onWeather
                text: root.today ? `H ${Weather.temp(root.today.maxC)} L ${Weather.temp(root.today.minC)}` : ""
            }
        }
    }

    // The current city's ring.
    Rectangle {
        anchors.fill: parent
        anchors.margins: -Tokens.spaceHalf
        radius: Tokens.radiusLg + Tokens.spaceHalf
        color: "transparent"
        border.width: root.current || root.activeFocus ? Tokens.spaceHalf + 1 : 0
        border.color: Colors.primary
        visible: border.width > 0
    }

    // Handlers, not a MouseArea, so the sidebar's drag (a DragHandler) can take over.
    HoverHandler {
        id: mouse
        cursorShape: Qt.PointingHandCursor
    }
    TapHandler {
        onTapped: {
            Sounds.click();
            root.selected();
        }
    }

    Rectangle {
        id: removeButton
        readonly property bool shown: mouse.hovered || root.activeFocus
        anchors.right: parent.right
        anchors.rightMargin: Tokens.space2
        anchors.verticalCenter: parent.verticalCenter
        width: Tokens.settingsClose
        height: width
        radius: Tokens.pill(width)
        color: Qt.rgba(sky.shade.r, sky.shade.g, sky.shade.b, Tokens.weatherCardOpacity)
        opacity: shown ? 1 : 0
        visible: opacity > 0
        Icon {
            anchors.centerIn: parent
            name: "close"
            size: Tokens.iconSm
            color: Tokens.weather.onWeather
        }
        MouseArea {
            id: removeMouse
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            Accessible.role: Accessible.Button
            Accessible.name: I18n.tr("Remove %1", root.city.name)
            onClicked: root.removeRequested()
        }
    }
}
