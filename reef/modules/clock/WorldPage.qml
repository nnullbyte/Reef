import QtQuick
import Quickshell
import qs.theme
import qs.services
import qs.components

// Clock → World clock: a card per city, this computer's first: the city, how far ahead or
// behind it is ("Tomorrow · +4 h"), its time in app-numeral, and a day bar (night, day,
// night across its 24 h, from its real sunrise and sunset, a dot at now). Add city, in the
// header, grows into a search (Open-Meteo's places, the same as Weather), its places in a
// card under it; a city's card can be removed.
Item {
    id: root

    readonly property string subtitle: ""
    readonly property string actionText: I18n.tr("Add city")
    function action() {
        adding = true;
    }
    function back() {
        if (!adding)
            return false;
        adding = false;
        Clock.results = [];
        return true;
    }

    property bool adding: false
    property string query: ""
    onQueryChanged: debounce.restart()
    Timer {
        id: debounce
        interval: Tokens.searchFileDelay
        onTriggered: Clock.search(root.query)
    }

    // The header's tool (ClockApp): Add city, which grows into the search field.
    readonly property Component tool: Component {
        Item {
            id: morph
            readonly property bool open: root.adding
            width: grow.value
            height: Tokens.appTool
            activeFocusOnTab: !open
            Accessible.role: open ? Accessible.Grouping : Accessible.Button
            Accessible.name: open ? I18n.tr("Search for a city") : I18n.tr("Add city")
            Keys.onReturnPressed: root.action()
            Keys.onSpacePressed: root.action()

            Spring {
                id: grow
                spec: Motion.spatialDefault
                target: morph.open ? Math.min(Tokens.clockCitySearch, root.width / 2) : buttonFace.implicitWidth + Tokens.space3_5 * 2
            }
            ColorSpring {
                id: fill
                spec: Motion.effectsDefault
                target: morph.open ? Colors.surfaceContainerHighest : Colors.primary
            }
            Spring {
                id: reveal
                spec: Motion.effectsDefault
                target: morph.open ? 1 : 0
            }
            Connections {
                target: root
                function onAddingChanged() {
                    if (root.adding)
                        input.forceActiveFocus();
                    else
                        input.text = "";
                }
            }

            Rectangle {
                anchors.fill: parent
                radius: Tokens.pill(height)
                color: fill.value
                border.width: input.activeFocus || (morph.activeFocus && !morph.open) ? 2 : 0
                border.color: Colors.primary
                Rectangle {
                    anchors.fill: parent
                    radius: parent.radius
                    color: Colors.on.primary
                    opacity: !morph.open && (buttonMouse.pressed ? Tokens.statePressedOpacity : buttonMouse.containsMouse ? Tokens.stateHoverOpacity : 0) || 0
                }
            }

            // Add city
            Row {
                id: buttonFace
                anchors.centerIn: parent
                visible: opacity > 0
                opacity: 1 - reveal.value
                spacing: Tokens.space2
                Icon {
                    name: "add"
                    size: Tokens.iconMd
                    filled: true
                    color: Colors.on.primary
                }
                StyledText {
                    anchors.verticalCenter: parent.verticalCenter
                    style: "labelMd"
                    color: Colors.on.primary
                    text: I18n.tr("Add city")
                }
            }
            MouseArea {
                id: buttonMouse
                anchors.fill: parent
                enabled: !morph.open
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: root.action()
            }

            // The search
            Item {
                anchors.fill: parent
                visible: reveal.value > 0
                opacity: reveal.value
                clip: true
                Icon {
                    id: searchIcon
                    x: Tokens.space3
                    anchors.verticalCenter: parent.verticalCenter
                    name: "search"
                    size: Tokens.iconMd
                    color: Colors.on.surfaceVariant
                }
                TextInput {
                    TypingSounds {}
                    id: input
                    anchors.left: searchIcon.right
                    anchors.leftMargin: Tokens.space2
                    anchors.right: closeSearch.left
                    anchors.verticalCenter: parent.verticalCenter
                    enabled: morph.open
                    font: Type.font("bodyLg", undefined, QsWindow.window?.textScale ?? 1)
                    color: Colors.on.surface
                    selectionColor: Colors.primary
                    selectedTextColor: Colors.on.primary
                    clip: true
                    Accessible.role: Accessible.EditableText
                    Accessible.name: I18n.tr("Search for a city")
                    onTextChanged: root.query = text
                    Keys.onReturnPressed: if (Clock.results.length > 0) root.pick(Clock.results[0])
                    Keys.onDownPressed: places.itemAt(0)?.forceActiveFocus()
                    StyledText {
                        anchors.verticalCenter: parent.verticalCenter
                        width: parent.width
                        elide: Text.ElideRight
                        visible: parent.text === ""
                        style: "bodyLg"
                        color: Colors.on.surfaceVariant
                        text: I18n.tr("Search for a city")
                    }
                }
                CayButton {
                    id: closeSearch
                    anchors.right: parent.right
                    anchors.rightMargin: Tokens.spaceHalf
                    anchors.verticalCenter: parent.verticalCenter
                    enabled: morph.open
                    icon: "close"
                    label: I18n.tr("Stop adding a city")
                    onClicked: root.back()
                }
            }

            // The places, in a card under the field, over the page.
            Rectangle {
                readonly property bool none: root.query.trim().length >= 2 && !Clock.searching && Clock.results.length === 0
                visible: morph.open && (Clock.results.length > 0 || none)
                anchors.top: parent.bottom
                anchors.topMargin: Tokens.space2
                anchors.right: parent.right
                width: parent.width
                height: placesColumn.implicitHeight + Tokens.space2 * 2
                radius: Tokens.radiusXl
                color: Colors.surfaceContainerHighest
                opacity: reveal.value

                Column {
                    id: placesColumn
                    x: Tokens.space2
                    y: Tokens.space2
                    width: parent.width - Tokens.space2 * 2

                    StyledText {
                        visible: parent.parent.none
                        leftPadding: Tokens.space3
                        topPadding: Tokens.space2
                        bottomPadding: Tokens.space2
                        style: "bodyMd"
                        color: Colors.on.surfaceVariant
                        text: I18n.tr("No places found")
                    }
                    Repeater {
                        id: places
                        model: Clock.results
                        Item {
                            id: result
                            required property var modelData
                            required property int index
                            width: placesColumn.width
                            height: Tokens.appNavRow
                            activeFocusOnTab: true
                            Accessible.role: Accessible.Button
                            Accessible.name: I18n.tr("Add %1", modelData.name + ", " + modelData.region)
                            Keys.onReturnPressed: root.pick(modelData)
                            Keys.onSpacePressed: root.pick(modelData)
                            Keys.onUpPressed: index > 0 ? places.itemAt(index - 1).forceActiveFocus() : input.forceActiveFocus()
                            Keys.onDownPressed: places.itemAt(index + 1)?.forceActiveFocus()
                            Rectangle {
                                anchors.fill: parent
                                radius: Tokens.pill(height)
                                color: Colors.on.surface
                                opacity: resultMouse.containsMouse ? Tokens.stateHoverOpacity : 0
                                border.width: result.activeFocus ? 2 : 0
                                border.color: Colors.primary
                            }
                            Row {
                                x: Tokens.space3
                                width: parent.width - Tokens.space3 * 2
                                anchors.verticalCenter: parent.verticalCenter
                                spacing: Tokens.space2
                                StyledText {
                                    id: placeName
                                    width: Math.min(implicitWidth, parent.width)
                                    elide: Text.ElideRight
                                    style: "bodyLg"
                                    text: result.modelData.name
                                }
                                StyledText {
                                    anchors.baseline: placeName.baseline
                                    width: parent.width - placeName.width - parent.spacing
                                    elide: Text.ElideRight
                                    style: "bodyMd"
                                    color: Colors.on.surfaceVariant
                                    text: result.modelData.region
                                }
                            }
                            MouseArea {
                                id: resultMouse
                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor
                                onClicked: root.pick(result.modelData)
                            }
                        }
                    }
                }
            }
        }
    }

    Component.onCompleted: {
        Clock.findHere();
        Clock.readOffsets();
    }
    // Daylight saving moves the offsets: read them again on the hour.
    readonly property int hour: Time.now.getHours()
    onHourChanged: Clock.readOffsets()

    readonly property real nowMs: Time.now.getTime()
    readonly property var cards: [{ name: Clock.here?.name ?? (Clock.localZone.split("/").pop().replace(/_/g, " ") || I18n.tr("This computer")), timezone: "", lat: Clock.here?.lat, lon: Clock.here?.lon, local: true }]
        .concat(Clock.cities.map((c, i) => Object.assign({ index: i }, c)))

    Flickable {
        anchors.fill: parent
        contentHeight: column.height + Tokens.appPagePadding
        clip: true
        boundsBehavior: Flickable.StopAtBounds

        Column {
            id: column
            x: Tokens.appPagePadding
            width: root.width - Tokens.appPagePadding * 2
            spacing: Tokens.appGap

            // ── the cities ──
            Grid {
                id: grid
                width: parent.width
                spacing: Tokens.space4
                columns: Math.max(1, Math.floor((width + spacing) / (Tokens.appTimerCard + spacing)))
                readonly property real cell: (width - spacing * (columns - 1)) / columns

                Repeater {
                    model: root.cards
                    Item {
                        id: card
                        required property var modelData
                        readonly property bool local: !!modelData.local
                        // Minutes east of UTC, and the time there.
                        readonly property int offset: local ? -new Date(root.nowMs).getTimezoneOffset() : (Clock.offsets[modelData.timezone] ?? NaN)
                        readonly property var time: local ? Time.now : Clock.cityTime(modelData.timezone, root.nowMs)
                        readonly property int diff: local ? 0 : offset + new Date(root.nowMs).getTimezoneOffset()
                        readonly property string relation: {
                            if (local || !time)
                                return local ? I18n.tr("This computer") : "";
                            const a = new Date(time.getFullYear(), time.getMonth(), time.getDate());
                            const b = new Date(Time.now.getFullYear(), Time.now.getMonth(), Time.now.getDate());
                            const day = a > b ? I18n.tr("Tomorrow") : a < b ? I18n.tr("Yesterday") : "";
                            const h = Math.floor(Math.abs(diff) / 60), m = Math.abs(diff) % 60;
                            const d = diff === 0 ? I18n.tr("Same time") : (diff > 0 ? "+" : "−") + h + (m ? ":" + (m < 10 ? "0" : "") + m : "") + " h";
                            return day ? day + " · " + d : d;
                        }
                        readonly property var sun: isNaN(offset) ? null : Clock.sunHours(modelData.lat, modelData.lon, offset, time ?? undefined)
                        readonly property real hourNow: time ? time.getHours() + time.getMinutes() / 60 : 0

                        width: grid.cell
                        height: cardColumn.implicitHeight + Tokens.appCardPadding * 2
                        activeFocusOnTab: true
                        Accessible.role: Accessible.StaticText
                        Accessible.name: modelData.name + ", " + (time ? I18n.date(time, Clock.twelveHour ? "h:mm AP" : "hh:mm") : "") + ", " + relation
                        Keys.onDeletePressed: if (!local) Clock.removeCity(modelData.index)

                        HoverHandler {
                            id: hover
                        }
                        Rectangle {
                            anchors.fill: parent
                            radius: Tokens.radiusXl
                            color: Colors.surfaceContainerHigh
                            border.width: card.activeFocus ? 2 : 0
                            border.color: Colors.primary
                        }

                        Column {
                            id: cardColumn
                            x: Tokens.appCardPadding
                            y: Tokens.appCardPadding
                            width: parent.width - Tokens.appCardPadding * 2
                            spacing: Tokens.space2

                            Item {
                                width: parent.width
                                height: Math.max(cityName.implicitHeight, remove.height)
                                StyledText {
                                    id: cityName
                                    anchors.verticalCenter: parent.verticalCenter
                                    width: Math.min(implicitWidth, parent.width - relationText.implicitWidth - Tokens.space2)
                                    elide: Text.ElideRight
                                    style: "titleMd"
                                    text: card.modelData.name
                                }
                                StyledText {
                                    id: relationText
                                    anchors.right: parent.right
                                    anchors.verticalCenter: parent.verticalCenter
                                    visible: !remove.visible
                                    style: "bodyMd"
                                    color: Colors.on.surfaceVariant
                                    text: card.relation
                                }
                                CayButton {
                                    id: remove
                                    anchors.right: parent.right
                                    anchors.verticalCenter: parent.verticalCenter
                                    visible: !card.local && (hover.hovered || card.activeFocus || activeFocus)
                                    icon: "close"
                                    label: I18n.tr("Remove %1", card.modelData.name)
                                    iconSize: Tokens.iconSm
                                    onClicked: Clock.removeCity(card.modelData.index)
                                }
                            }
                            StyledText {
                                style: "appNumeral"
                                text: card.time ? I18n.date(card.time, Clock.twelveHour ? "h:mm AP" : "hh:mm") : "–"
                            }

                            // Night, day, night across 24 h, and a dot at now.
                            Item {
                                width: parent.width
                                height: Tokens.clockStopwatchDot
                                Rectangle {
                                    id: track
                                    anchors.verticalCenter: parent.verticalCenter
                                    x: Tokens.clockStopwatchDot / 2
                                    width: parent.width - Tokens.clockStopwatchDot
                                    height: Tokens.clockDayBar
                                    radius: Tokens.pill(height)
                                    color: Colors.surfaceContainerHighest
                                    clip: true
                                    // Day (two pieces when it wraps past midnight).
                                    Repeater {
                                        model: {
                                            const s = card.sun;
                                            if (!s)
                                                return [];
                                            return s.rise < s.set ? [[s.rise, s.set]] : [[0, s.set], [s.rise, 24]];
                                        }
                                        Rectangle {
                                            required property var modelData
                                            x: track.width * modelData[0] / 24
                                            width: track.width * (modelData[1] - modelData[0]) / 24
                                            height: track.height
                                            radius: Tokens.pill(height)
                                            color: Colors.secondaryContainer
                                        }
                                    }
                                }
                                Rectangle {
                                    visible: card.time !== null
                                    anchors.verticalCenter: parent.verticalCenter
                                    x: track.x + track.width * card.hourNow / 24 - width / 2
                                    width: Tokens.clockStopwatchDot
                                    height: width
                                    radius: Tokens.pill(width)
                                    color: Colors.primary
                                    border.width: Tokens.spaceHalf + Tokens.spaceHalf / 2
                                    border.color: Colors.surfaceContainerHigh
                                }
                            }
                        }
                    }
                }
            }
        }
    }

    function pick(place) {
        Clock.addCity(place);
        adding = false;
        Clock.results = [];
    }
}
