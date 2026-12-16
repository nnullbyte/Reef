import QtQuick
import QtQuick.Shapes
import Quickshell
import Quickshell.Hyprland
import qs.theme
import qs.services
import qs.components
import "../../services/weather.js" as W

// The Weather app (SURFACES.md → Weather; apps/Weather) on the window Reef's apps share
// (AppWindow): the sidebar searches for places and lists the saved cities (each a small card
// of its own sky), with Open-Meteo's attribution at the bottom; the content is the living sky
// (Sky) under the city, its temperature and condition, and glass cards: the next 24 hours, 10
// days and the details. Loaded only while open (shell.qml).
//
// The sky stops when the window can't be seen (hidden, on a workspace that isn't shown, or
// the screen locked), is a still picture with Reduce motion or Living sky off, and simplifies
// in Performance mode.
AppWindow {
    id: root

    title: I18n.tr("Weather")
    designWidth: Tokens.weatherAppWidth
    searchPlaceholder: I18n.tr("Search for a city")
    closeLabel: I18n.tr("Close Weather")
    closeColor: city ? Qt.rgba(sky.shade.r, sky.shade.g, sky.shade.b, Tokens.weatherCardOpacity) : Colors.surfaceContainerHigh
    closeContentColor: city ? Tokens.weather.onWeather : Colors.on.surfaceVariant

    onClosed: Weather.close()
    onCloseRequested: Weather.close()
    onEscapePressed: {
        if (searchText !== "")
            searchText = "";
        else
            Weather.close();
    }
    onPageRequested: index => {
        if (index < Weather.cities.length)
            Weather.current = index;
    }
    onSearchTextChanged: searchDelay.restart()
    onSearchAccepted: {
        if (Weather.results.length > 0)
            pick(Weather.results[0]);
    }
    Timer {
        id: searchDelay
        interval: Tokens.searchFileDelay
        onTriggered: Weather.search(root.searchText)
    }
    function pick(place) {
        Weather.addCity(place);
        searchText = "";
        contentItem.forceActiveFocus();
    }

    readonly property bool twelve: Clock.twelveHour
    readonly property var city: Weather.currentCity
    readonly property var reading: Weather.readingOf(city)
    property real now: Date.now()
    Timer {
        interval: 60000
        running: true
        repeat: true
        onTriggered: root.now = Date.now()
    }
    readonly property real shownTime: hourly.previewTime > 0 ? hourly.previewTime : now
    readonly property var scene: Weather.sceneOf(city, reading, shownTime)
    readonly property var shown: reading ? W.conditionsAt(reading, shownTime) : null
    readonly property var today: reading ? W.dayOf(reading, shownTime) : null

    // ── can the window be seen? ──
    readonly property var toplevel: {
        const all = Hyprland.toplevels.values.filter(t => t.title === root.title);
        return all.find(t => t.lastIpcObject?.pid === Quickshell.processId) ?? (all.length === 1 ? all[0] : null);
    }
    readonly property bool onScreen: visible && !Lock.locked && (toplevel?.workspace?.active ?? true)
    Component.onCompleted: {
        Hyprland.refreshToplevels();
        if (Weather.cities.length === 0 || Weather.searchPending)
            Qt.callLater(focusSearch);
        Weather.searchPending = false;
    }

    // ── sidebar ──
    navItems: [
        Column {
            width: parent.width
            spacing: Tokens.space2

            // Search results
            Column {
                visible: root.searchText !== ""
                width: parent.width
                spacing: Tokens.spaceHalf
                Accessible.role: Accessible.List
                Accessible.name: I18n.tr("Places")
                StyledText {
                    visible: !Weather.searching && Weather.results.length === 0 && Weather.query.length >= 2
                    leftPadding: Tokens.space3
                    style: "bodyMd"
                    color: Colors.on.surfaceVariant
                    text: I18n.tr("No places found")
                }
                Repeater {
                    model: Weather.results
                    AppNavRow {
                        id: placeRow
                        required property var modelData
                        required property int index
                        width: parent.width
                        icon: "location_on"
                        text: modelData.name
                        tint: "secondary"
                        first: index === 0
                        last: index === Weather.results.length - 1
                        onClicked: root.pick(modelData)
                        StyledText {
                            visible: placeRow.showLabel
                            width: Math.min(implicitWidth, placeRow.width * 0.45)
                            elide: Text.ElideRight
                            style: "labelMd"
                            color: Colors.on.surfaceVariant
                            text: placeRow.modelData.region
                        }
                    }
                }
            }

            // Saved cities
            StyledText {
                visible: root.searchText === "" && Weather.cities.length > 0 && !root.folded
                leftPadding: Tokens.space3
                style: "settingsSection"
                color: Colors.on.surfaceVariant
                text: I18n.tr("Saved cities")
            }
            Item {
                id: cityList
                visible: root.searchText === ""
                width: parent.width
                height: Weather.cities.length * (Tokens.weatherCityRow + Tokens.space2)
                readonly property real step: Tokens.weatherCityRow + Tokens.space2
                Accessible.role: Accessible.List
                Accessible.name: I18n.tr("Saved cities")
                function focusRow(i) {
                    for (const c of children)
                        if (c.city !== undefined && c.index === i)
                            c.forceActiveFocus();
                }
                Repeater {
                    model: Weather.cities
                    CityRow {
                        id: cityRow
                        required property var modelData
                        city: modelData
                        width: cityList.width
                        height: Tokens.weatherCityRow
                        current: index === Weather.current
                        showSky: !root.folded
                        // Dragged rows follow the pointer; the others sit in their slots.
                        y: dragging ? dragY : index * cityList.step
                        z: dragging ? 1 : 0
                        property real dragY: 0
                        onSelected: Weather.current = index
                        onMoveRequested: to => {
                            Weather.moveCity(index, to);
                            Qt.callLater(() => cityList.focusRow(to));
                        }
                        onRemoveRequested: Weather.removeCity(index)
                        DragHandler {
                            target: null
                            yAxis.enabled: true
                            xAxis.enabled: false
                            onActiveChanged: {
                                if (active) {
                                    cityRow.dragY = cityRow.index * cityList.step;
                                    cityRow.dragging = true;
                                } else {
                                    const to = Math.round(cityRow.dragY / cityList.step);
                                    cityRow.dragging = false;
                                    Weather.moveCity(cityRow.index, Math.max(0, Math.min(Weather.cities.length - 1, to)));
                                }
                            }
                            onTranslationChanged: if (active) cityRow.dragY = cityRow.index * cityList.step + translation.y
                        }
                    }
                }
            }
        }
    ]
    navFooter: [
        StyledText {
            width: parent.width
            leftPadding: Tokens.space2
            wrapMode: Text.Wrap
            style: "labelMd"
            color: Colors.on.surfaceVariant
            linkColor: Colors.primary
            textFormat: Text.StyledText
            text: 'Weather data by <a href="https://open-meteo.com/">Open-Meteo.com</a>'
            onLinkActivated: link => Qt.openUrlExternally(link)
            Accessible.role: Accessible.Link
            Accessible.name: I18n.tr("Weather data by Open-Meteo.com")
            HoverHandler {
                cursorShape: parent.hoveredLink !== "" ? Qt.PointingHandCursor : Qt.ArrowCursor
            }
        }
    ]

    // ── the sky ──
    Sky {
        id: sky
        anchors.fill: parent
        visible: root.city !== null
        lat: root.city?.lat ?? 0
        lon: root.city?.lon ?? 0
        at: root.scene.at
        scene: root.scene.scene
        windKmh: root.scene.windKmh
        windDir: root.scene.windDir
        running: root.onScreen
        live: Weather.options.livingSky && !Motion.reduceMotion
        simple: Performance.active
        cardEffects: Weather.options.cardEffects
        scrubbing: hourly.scrubIndex >= 0
        pointer: hover.hovered ? Qt.point(hover.point.position.x / width * 2 - 1, hover.point.position.y / height * 2 - 1) : Qt.point(0, 0)
        overlay: overlay
        cards: root.cardRects
    }
    HoverHandler {
        id: hover
    }

    // The cards' places on the sky, for splashes and settling (refreshed as they move).
    property var cardRects: []
    readonly property var cardItems: [hourly, daily].concat(details.cards)
    function _measure() {
        const out = [];
        for (const c of cardItems) {
            if (!c || !c.visible || c.width <= 0)
                continue;
            const p = c.mapToItem(sky, 0, 0);
            if (p.y + c.height < 0 || p.y > sky.height)
                continue;
            out.push({ x: p.x, y: p.y, w: c.width, h: c.height });
        }
        cardRects = out;
    }
    Timer {
        id: measure
        interval: 0
        onTriggered: root._measure()
    }

    // ── the content ──
    Flickable {
        id: flick
        anchors.fill: parent
        visible: root.city !== null
        contentHeight: column.height + Tokens.space6
        boundsBehavior: Flickable.StopAtBounds
        clip: true
        onContentYChanged: measure.restart()
        onWidthChanged: measure.restart()
        onHeightChanged: measure.restart()

        Column {
            id: column
            x: Tokens.appPagePadding
            y: Tokens.space6
            width: flick.width - Tokens.appPagePadding * 2
            spacing: Tokens.space4
            onHeightChanged: measure.restart()

            // The city, the temperature, the condition, over their weather-text shadow (a
            // twin offset under them: a layer effect here would hide the rain behind it).
            Item {
                id: hero
                width: parent.width
                height: childrenRect.height + Tokens.space2
                readonly property var shadow: Tokens.shadows.weatherText.dark
                readonly property string condition: {
                    if (!root.reading)
                        return Weather.error !== "" ? Weather.error : "";
                    const parts = [Weather.sceneName(root.scene.scene)];
                    if (hourly.previewTime > 0)
                        parts.unshift(W.hhmm(hourly.previewTime, root.reading.offset, root.twelve));
                    if (root.today)
                        parts.push(`H ${Weather.temp(root.today.maxC)} L ${Weather.temp(root.today.minC)}`);
                    return parts.join(" · ");
                }
                Repeater {
                    model: [hero.shadow.color, Tokens.weather.onWeather]
                    Column {
                        id: heroText
                        required property color modelData
                        required property int index
                        x: index === 0 ? hero.shadow.x : 0
                        y: index === 0 ? hero.shadow.y : 0
                        width: hero.width
                        Accessible.ignored: index === 0
                        StyledText {
                            width: parent.width
                            horizontalAlignment: Text.AlignHCenter
                            elide: Text.ElideRight
                            style: "headlineSm"
                            color: heroText.modelData
                            text: root.city?.name ?? ""
                            Accessible.role: Accessible.Heading
                        }
                        StyledText {
                            width: parent.width
                            horizontalAlignment: Text.AlignHCenter
                            style: "weatherTemperature"
                            color: heroText.modelData
                            text: root.shown ? Weather.temp(root.shown.tempC) : "–°"
                        }
                        StyledText {
                            width: parent.width
                            horizontalAlignment: Text.AlignHCenter
                            elide: Text.ElideRight
                            style: "bodyLg"
                            color: heroText.modelData
                            text: hero.condition
                        }
                    }
                }
            }

            HourlyCard {
                id: hourly
                width: parent.width
                height: implicitHeight
                shade: sky.shade
                snow: sky.settled
                reading: root.reading
                twelve: root.twelve
                now: root.now
                visible: root.reading !== null
            }

            // 10 days beside six details (two columns of squares), the rest under them; stacked
            // when narrow.
            Item {
                id: lower
                visible: root.reading !== null
                width: parent.width
                // Wide when the 10 days keep room for their columns beside two squares.
                readonly property bool wide: width - square * 2 - gap * 2 >= Tokens.weatherHour * 7
                readonly property real gap: Tokens.space4
                readonly property real square: Tokens.weatherDetail
                height: wide ? Math.max(daily.height, details.sideHeight) + gap + details.restHeight : daily.height + gap + details.height

                DailyCard {
                    id: daily
                    width: lower.wide ? lower.width - (lower.square * 2 + lower.gap * 2) : lower.width
                    height: lower.wide ? Math.max(implicitHeight, details.sideHeight) : implicitHeight
                    shade: sky.shade
                    snow: sky.settled
                    reading: root.reading
                    now: root.now
                }

                Details {
                    id: details
                    x: lower.wide ? daily.width + lower.gap : 0
                    y: lower.wide ? 0 : daily.height + lower.gap
                    width: lower.wide ? lower.square * 2 + lower.gap : lower.width
                    wide: lower.wide
                    fullWidth: lower.width
                    gap: lower.gap
                    square: lower.square
                    restY: lower.wide ? Math.max(daily.height, sideHeight) + lower.gap : 0
                    shade: sky.shade
                    snow: sky.settled
                    reading: root.reading
                    now: root.now
                    twelve: root.twelve
                    lat: root.city?.lat ?? 0
                    shownTime: root.shownTime
                }
            }
        }
    }

    // Splashes and drips, over the cards.
    Item {
        id: overlay
        anchors.fill: parent
        enabled: false
    }

    EmptyState {
        anchors.centerIn: parent
        visible: Weather.cities.length === 0
        icon: "location_on"
        text: I18n.tr("Add a city")
        tint: "secondary"
        buttonText: I18n.tr("Search for a city")
        onClicked: root.focusSearch()
    }

    Connections {
        target: Weather
        function onSearchRequested() {
            Weather.searchPending = false;
            Qt.callLater(root.focusSearch);
        }
        function onReadingsChanged() { measure.restart(); }
        function onCurrentChanged() { flick.contentY = 0; measure.restart(); }
    }
}
