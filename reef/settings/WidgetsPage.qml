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
        title: "Home screen"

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
                        label: "Size of " + (Home.labels[placedRow.modelData.kind] ?? "")
                        options: Home.sizes.map(v => ({ value: v, label: v[0].toUpperCase() }))
                        current: placedRow.modelData.size ?? "medium"
                        onSelected: v => Home.setSize(root.screen, placedRow.modelData.id, v)
                    }
                    Chip {
                        anchors.verticalCenter: parent.verticalCenter
                        text: "Remove"
                        onClicked: Home.remove(root.screen, placedRow.modelData.id)
                    }
                }
            }
        }

        StyledText {
            style: "rowLabel"
            text: "Add"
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
                text: "Edit home"
                onClicked: Actions.run("editMode")
            }
            Chip {
                text: "Reset widgets"
                onClicked: Home.reset(root.screen)
            }
        }
    }

    // ── music and lyrics ──
    SettingsSection {
        width: parent.width
        title: "Music and lyrics"
        SwitchRow {
            width: parent.width
            text: "Find lyrics online"
            description: "Songs without lyrics of their own are looked up on lrclib.net by title, artist and album."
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
                    text: "Clock"
                    Accessible.role: Accessible.Heading
                }
                SwitchRow {
                    width: parent.width
                    text: "Hour ticks"
                    checked: root.clock.ticks
                    onToggled: Config.options.home.clock.ticks = !root.clock.ticks
                }
                SwitchRow {
                    width: parent.width
                    text: "Second hand"
                    checked: root.clock.seconds
                    onToggled: Config.options.home.clock.seconds = !root.clock.seconds
                }
                SwitchRow {
                    width: parent.width
                    text: "Date"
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
            text: "Numbers"
        }
        SegmentedButtons {
            width: parent.width
            label: "Clock numbers"
            options: [{ value: "none", label: "None" }, { value: "quarters", label: "12 3 6 9" }, { value: "all", label: "All" }, { value: "hour", label: "Big hour" }]
            current: root.clock.numbers
            onSelected: v => Config.options.home.clock.numbers = v
        }
    }

    Column {
        width: parent.width
        spacing: Tokens.space2
        StyledText {
            style: "settingsSection"
            text: "Face color"
        }
        SegmentedButtons {
            width: parent.width
            label: "Clock face color"
            options: [{ value: "surface", label: "Surface" }, { value: "primary", label: "Primary" }, { value: "secondary", label: "Secondary" }, { value: "tertiary", label: "Tertiary" }]
            current: root.clock.color
            onSelected: v => Config.options.home.clock.color = v
        }
    }

    Column {
        width: parent.width
        spacing: Tokens.space2
        StyledText {
            style: "settingsSection"
            text: "Shape"
        }
        Flow {
            width: parent.width
            spacing: Tokens.space2
            Accessible.role: Accessible.Grouping
            Accessible.name: "Clock shape"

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
        title: "Home"
        Row {
            spacing: Tokens.space2
            PillButton {
                height: Tokens.settingsButtonHeight
                accent: true
                text: "Edit home"
                onClicked: PanelState.open("editMode")
            }
            PillButton {
                height: Tokens.settingsButtonHeight
                neutralColor: Colors.surfaceContainerHighest
                text: "Reset widgets"
                onClicked: Home.reset(Monitors.focused)
            }
        }
        SwitchRow {
            width: parent.width
            text: "Wiggle while editing"
            checked: Config.options.home.wiggle
            onToggled: Config.options.home.wiggle = !checked
        }
        // The weather's cities live in Settings → Apps → Weather (Open-Meteo has no location guess).
        ToneButton {
            icon: "location_on"
            text: "Weather cities"
            onClicked: SettingsState.show("apps")
        }
        SegmentedButtons {
            width: parent.width
            label: "Temperature unit"
            options: [{ value: "c", label: "Celsius" }, { value: "f", label: "Fahrenheit" }]
            current: Config.options.home.temperatureUnit
            onSelected: v => Config.options.home.temperatureUnit = v
        }
    }

    SettingsSection {
        width: parent.width
        title: "Visualizer"
        SwitchRow {
            width: parent.width
            text: "Under the bar"
            description: "A strip of see-through bars along the main bar while music plays"
            checked: Config.options.visualizer.underBar
            onToggled: Config.options.visualizer.underBar = !checked
        }
        SegmentedButtons {
            width: parent.width
            visible: Config.options.visualizer.underBar
            label: "Strip layer"
            options: [{ value: "desktop", label: "Behind windows" }, { value: "above", label: "Over windows" }]
            current: Config.options.visualizer.layer
            onSelected: v => Config.options.visualizer.layer = v
        }
        SegmentedButtons {
            width: parent.width
            visible: Config.options.visualizer.underBar
            label: "Strip style"
            options: [{ value: "bars", label: "Bars" }, { value: "mirror", label: "Mirror" }, { value: "wave", label: "Wave" }]
            current: Config.options.visualizer.style
            onSelected: v => Config.options.visualizer.style = v
        }
        SegmentedButtons {
            width: parent.width
            visible: Config.options.visualizer.underBar
            label: "Strip color"
            options: [{ value: "primary", label: "Primary" }, { value: "secondary", label: "Secondary" }, { value: "tertiary", label: "Tertiary" }, { value: "surface", label: "Light" }, { value: "artwork", label: "Artwork" }]
            current: Config.options.visualizer.color
            onSelected: v => Config.options.visualizer.color = v
        }
        SliderRow {
            width: parent.width
            visible: Config.options.visualizer.underBar
            text: "Strip opacity"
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
