import QtQuick
import qs.theme
import qs.services
import qs.components
import qs.modules

// Settings → Widgets: the widgets on this monitor's home screen (each one's size, remove,
// add, and Edit home for moving them and their own options), then how the clock looks:
// a live preview, then its shape, numbers, face color, ticks and second hand (home.clock).
Column {
    id: root

    spacing: Tokens.settingsGap

    readonly property var clock: Config.options.home.clock
    readonly property string screen: Monitors.focused
    readonly property var placed: Home.layout(screen)

    // ── on the home screen ──
    SettingsSection {
        width: parent.width
        title: I18n.tr("Home screen")

        Repeater {
            model: root.placed

            Item {
                id: placedRow
                required property var modelData
                width: parent.width
                height: Tokens.editRowHeight

                Row {
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: Tokens.space3
                    Icon {
                        anchors.verticalCenter: parent.verticalCenter
                        name: Home.icons[placedRow.modelData.kind] ?? "widgets"
                        size: Tokens.iconMd
                        color: Colors.primary
                    }
                    StyledText {
                        anchors.verticalCenter: parent.verticalCenter
                        style: "rowLabel"
                        text: Home.labels[placedRow.modelData.kind] ?? placedRow.modelData.kind
                    }
                }
                Row {
                    anchors.right: parent.right
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: Tokens.space2
                    SegmentedButtons {
                        anchors.verticalCenter: parent.verticalCenter
                        width: Tokens.settingsSizePicker
                        label: I18n.tr("Size of %1", Home.labels[placedRow.modelData.kind] ?? "")
                        options: Home.sizesOf(placedRow.modelData.kind).map(v => ({ value: v, label: v[0].toUpperCase() }))
                        current: placedRow.modelData.size ?? "medium"
                        onSelected: v => Home.setSize(root.screen, placedRow.modelData.id, v)
                    }
                    Chip {
                        anchors.verticalCenter: parent.verticalCenter
                        text: I18n.tr("Remove")
                        onClicked: Home.remove(root.screen, placedRow.modelData.id)
                    }
                }
            }
        }

        StyledText {
            style: "rowLabel"
            text: I18n.tr("Add")
        }
        Flow {
            width: parent.width
            spacing: Tokens.space2
            Repeater {
                model: Home.kinds
                Chip {
                    required property string modelData
                    text: Home.labels[modelData]
                    onClicked: Home.place(root.screen, modelData)
                }
            }
        }
        Row {
            spacing: Tokens.space2
            Chip {
                tone: "accent"
                text: I18n.tr("Edit home")
                onClicked: Actions.run("editMode")
            }
            Chip {
                text: I18n.tr("Reset widgets")
                onClicked: Home.reset(root.screen)
            }
        }
    }

    // ── music and lyrics ──
    SettingsSection {
        width: parent.width
        title: I18n.tr("Music and lyrics")
        SwitchRow {
            width: parent.width
            text: I18n.tr("Find lyrics online")
            description: I18n.tr("Songs without lyrics of their own are looked up on lrclib.net by title, artist and album.")
            checked: Config.options.home.lyricsOnline
            onToggled: Config.options.home.lyricsOnline = !checked
        }
    }

    // ── clock ──
    Rectangle {
        width: parent.width
        height: clockRow.implicitHeight + Tokens.settingsCardPadding * 2
        radius: Tokens.radiusXl
        color: Colors.surfaceContainerHigh

        Row {
            id: clockRow
            x: Tokens.settingsCardPadding
            y: Tokens.settingsCardPadding
            width: parent.width - Tokens.settingsCardPadding * 2
            spacing: Tokens.space5

            AnalogClock {
                anchors.verticalCenter: parent.verticalCenter
                size: Tokens.settingsClockPreview
                shape: root.clock.shape
                numbers: root.clock.numbers
                ticks: root.clock.ticks
                seconds: root.clock.seconds
                date: root.clock.date
                tone: root.clock.color
            }

            Column {
                anchors.verticalCenter: parent.verticalCenter
                width: parent.width - Tokens.settingsClockPreview - parent.spacing
                spacing: Tokens.settingsCardGap

                StyledText {
                    style: "settingsSection"
                    text: I18n.tr("Clock")
                    Accessible.role: Accessible.Heading
                }
                SwitchRow {
                    width: parent.width
                    text: I18n.tr("Hour ticks")
                    checked: root.clock.ticks
                    onToggled: Config.options.home.clock.ticks = !root.clock.ticks
                }
                SwitchRow {
                    width: parent.width
                    text: I18n.tr("Second hand")
                    checked: root.clock.seconds
                    onToggled: Config.options.home.clock.seconds = !root.clock.seconds
                }
                SwitchRow {
                    width: parent.width
                    text: I18n.tr("Date")
                    checked: root.clock.date
                    onToggled: Config.options.home.clock.date = !root.clock.date
                }
            }
        }
    }

    Column {
        width: parent.width
        spacing: Tokens.space2
        StyledText {
            style: "settingsSection"
            text: I18n.tr("Numbers")
        }
        SegmentedButtons {
            width: parent.width
            label: I18n.tr("Clock numbers")
            options: [{ value: "none", label: I18n.tr("None") }, { value: "quarters", label: "12 3 6 9" }, { value: "all", label: I18n.tr("All") }, { value: "hour", label: I18n.tr("Big hour") }]
            current: root.clock.numbers
            onSelected: v => Config.options.home.clock.numbers = v
        }
    }

    Column {
        width: parent.width
        spacing: Tokens.space2
        StyledText {
            style: "settingsSection"
            text: I18n.tr("Face color")
        }
        SegmentedButtons {
            width: parent.width
            label: I18n.tr("Clock face color")
            options: [{ value: "surface", label: I18n.tr("Surface") }, { value: "primary", label: I18n.tr("Primary") }, { value: "secondary", label: I18n.tr("Secondary") }, { value: "tertiary", label: I18n.tr("Tertiary") }]
            current: root.clock.color
            onSelected: v => Config.options.home.clock.color = v
        }
    }

    Column {
        width: parent.width
        spacing: Tokens.space2
        StyledText {
            style: "settingsSection"
            text: I18n.tr("Shape")
        }
        Flow {
            width: parent.width
            spacing: Tokens.space2
            Accessible.role: Accessible.Grouping
            Accessible.name: I18n.tr("Clock shape")

            Repeater {
                model: Shapes.choices
                OptionCard {
                    id: shapeCard
                    required property var modelData
                    width: Tokens.settingsPaletteCard
                    text: modelData.label
                    selected: root.clock.shape === modelData.value
                    onClicked: Config.options.home.clock.shape = modelData.value
                    ShapeItem {
                        anchors.centerIn: parent
                        width: Tokens.settingsOptionGlyph
                        height: Tokens.settingsOptionGlyph
                        radii: Shapes.sample(shapeCard.modelData.value, width, height)
                        color: shapeCard.selected ? Colors.primary : Colors.on.surfaceVariant
                    }
                }
            }
        }
    }

    // Editing the home screen (from Bar & Island before it was split).
    SettingsSection {
        width: parent.width
        title: I18n.tr("Home")
        Row {
            spacing: Tokens.space2
            PillButton {
                height: Tokens.settingsButtonHeight
                accent: true
                text: I18n.tr("Edit home")
                onClicked: PanelState.open("editMode")
            }
            PillButton {
                height: Tokens.settingsButtonHeight
                neutralColor: Colors.surfaceContainerHighest
                text: I18n.tr("Reset widgets")
                onClicked: Home.reset(Monitors.focused)
            }
        }
        SwitchRow {
            width: parent.width
            text: I18n.tr("Wiggle while editing")
            checked: Config.options.home.wiggle
            onToggled: Config.options.home.wiggle = !checked
        }
        // The weather's cities live in Settings → Apps → Weather (Open-Meteo has no location guess).
        ToneButton {
            icon: "location_on"
            text: I18n.tr("Weather cities")
            onClicked: SettingsState.show("apps")
        }
        SegmentedButtons {
            width: parent.width
            label: I18n.tr("Temperature unit")
            options: [{ value: "c", label: I18n.tr("Celsius") }, { value: "f", label: I18n.tr("Fahrenheit") }]
            current: Config.options.home.temperatureUnit
            onSelected: v => Config.options.home.temperatureUnit = v
        }
    }

    SettingsSection {
        width: parent.width
        title: I18n.tr("Visualizer")
        SwitchRow {
            width: parent.width
            text: I18n.tr("Under the bar")
            description: I18n.tr("A strip of see-through bars along the main bar while music plays")
            checked: Config.options.visualizer.underBar
            onToggled: Config.options.visualizer.underBar = !checked
        }
        SegmentedButtons {
            width: parent.width
            visible: Config.options.visualizer.underBar
            label: I18n.tr("Strip layer")
            options: [{ value: "desktop", label: I18n.tr("Behind windows") }, { value: "above", label: I18n.tr("Over windows") }]
            current: Config.options.visualizer.layer
            onSelected: v => Config.options.visualizer.layer = v
        }
        SegmentedButtons {
            width: parent.width
            visible: Config.options.visualizer.underBar
            label: I18n.tr("Strip style")
            options: [{ value: "bars", label: I18n.tr("Bars") }, { value: "mirror", label: I18n.tr("Mirror") }, { value: "wave", label: I18n.tr("Wave") }]
            current: Config.options.visualizer.style
            onSelected: v => Config.options.visualizer.style = v
        }
        SegmentedButtons {
            width: parent.width
            visible: Config.options.visualizer.underBar
            label: I18n.tr("Strip color")
            options: [{ value: "primary", label: I18n.tr("Primary") }, { value: "secondary", label: I18n.tr("Secondary") }, { value: "tertiary", label: I18n.tr("Tertiary") }, { value: "surface", label: I18n.tr("Light") }, { value: "artwork", label: I18n.tr("Artwork") }]
            current: Config.options.visualizer.color
            onSelected: v => Config.options.visualizer.color = v
        }
        SliderRow {
            width: parent.width
            visible: Config.options.visualizer.underBar
            text: I18n.tr("Strip opacity")
            icon: "opacity"
            from: 20
            to: 100
            stepSize: 5
            value: Math.round(Config.options.visualizer.opacity * 100)
            format: v => `${v}%`
            onMoved: v => Config.options.visualizer.opacity = v / 100
        }
    }
}
