import QtQuick
import qs.theme
import qs.services
import qs.components
import "../../services/weather.js" as W

// 10 days (SURFACES.md → Weather → 10 days): day, icon, rain chance (over 20%), low, a range
// bar and high. The bars share the ten days' span; each is filled from the day's low to its
// high with the cold-to-warm ramp (tokens.json → weather.range) laid across the whole span,
// so a warm day shows warm colors. Today's has a dot at the temperature now.
GlassCard {
    id: root

    property var reading: null
    property real now: Date.now()

    icon: "calendar_month"
    label: I18n.tr("10 days")
    Accessible.role: Accessible.List
    Accessible.name: I18n.tr("10 days")

    readonly property var days: reading?.daily ?? []
    readonly property real lo: days.length ? Math.min(...days.map(d => d.minC)) : 0
    readonly property real hi: days.length ? Math.max(...days.map(d => d.maxC)) : 1
    readonly property real span: Math.max(1, hi - lo)
    readonly property real rowHeight: Math.max(Tokens.space8, (body.height - Tokens.space1 * 9) / Math.max(1, days.length))
    implicitHeight: padding * 2 + Tokens.iconSm + Tokens.space2 + days.length * (Tokens.space12 + Tokens.space1)

    Column {
        width: parent.width
        spacing: Tokens.space1
        Repeater {
            model: root.days
            Item {
                id: row
                required property var modelData
                required property int index
                readonly property bool today: index === 0
                width: parent.width
                height: Math.min(Tokens.space12, root.rowHeight)
                Accessible.role: Accessible.ListItem
                Accessible.name: I18n.tr("%1, %2, low %3, high %4", day.text, Weather.describe(modelData.code), Weather.temp(modelData.minC), Weather.temp(modelData.maxC)) + (modelData.pop > 20 ? ", " + I18n.tr("%1% chance of rain", modelData.pop) : "")

                readonly property real col: Tokens.weatherHour * 0.75
                StyledText {
                    id: day
                    width: Tokens.weatherHour * 1.25
                    anchors.verticalCenter: parent.verticalCenter
                    style: "bodyLg"
                    color: root.ink
                    text: row.today ? I18n.tr("Today") : I18n.dayName(W.local(row.modelData.time + 43200000, root.reading.offset).getUTCDay(), true)
                }
                Icon {
                    id: dayIcon
                    x: day.width
                    anchors.verticalCenter: parent.verticalCenter
                    name: W.icon(row.modelData.code, false)
                    filled: true
                    size: Tokens.iconMd
                    color: root.ink
                }
                StyledText {
                    id: pop
                    x: dayIcon.x + dayIcon.width + Tokens.space2
                    width: row.col
                    anchors.verticalCenter: parent.verticalCenter
                    style: "labelMd"
                    color: root.ink
                    text: row.modelData.pop > 20 ? row.modelData.pop + "%" : ""
                }
                StyledText {
                    id: low
                    x: pop.x + pop.width
                    width: row.col
                    horizontalAlignment: Text.AlignRight
                    anchors.verticalCenter: parent.verticalCenter
                    style: "bodyLg"
                    color: root.inkVariant
                    text: Weather.temp(row.modelData.minC)
                }
                // The range bar
                Rectangle {
                    id: bar
                    x: low.x + low.width + Tokens.space3
                    width: high.x - x - Tokens.space3
                    height: Tokens.weatherBar
                    radius: Tokens.pill(height)
                    anchors.verticalCenter: parent.verticalCenter
                    color: Qt.rgba(root.ink.r, root.ink.g, root.ink.b, Tokens.weatherTrackOpacity)
                    Item {
                        x: bar.width * (row.modelData.minC - root.lo) / root.span
                        width: Math.max(bar.height, bar.width * (row.modelData.maxC - row.modelData.minC) / root.span)
                        height: bar.height
                        clip: true
                        Rectangle {
                            x: -parent.x
                            width: bar.width
                            height: bar.height
                            radius: Tokens.pill(height)
                            gradient: Gradient {
                                orientation: Gradient.Horizontal
                                GradientStop { position: 0; color: Tokens.weather.range[0] }
                                GradientStop { position: 0.5; color: Tokens.weather.range[1] }
                                GradientStop { position: 1; color: Tokens.weather.range[2] }
                            }
                        }
                    }
                    Rectangle {
                        visible: row.today && root.reading !== null
                        width: Tokens.weatherDot
                        height: width
                        radius: Tokens.pill(width)
                        anchors.verticalCenter: parent.verticalCenter
                        x: bar.width * Math.max(0, Math.min(1, ((root.reading?.current.tempC ?? 0) - root.lo) / root.span)) - width / 2
                        color: root.ink
                        border.width: 2
                        border.color: root.shade
                    }
                }
                StyledText {
                    id: high
                    anchors.right: parent.right
                    width: row.col
                    horizontalAlignment: Text.AlignRight
                    anchors.verticalCenter: parent.verticalCenter
                    style: "bodyLg"
                    color: root.ink
                    text: Weather.temp(row.modelData.maxC)
                }
            }
        }
    }
}
