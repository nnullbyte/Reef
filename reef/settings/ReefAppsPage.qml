import QtQuick
import Quickshell
import qs.theme
import qs.services
import qs.components

// Settings → Reef apps: Notes, Weather, Photos, Calendar, Clock and Dive.
Column {
    id: root

    spacing: Tokens.settingsGap

    Component.onCompleted: DefaultApps.refresh()

    property string expanded: ""            // the default-app kind whose choices are open
    property string filter: ""
    property bool showAll: false
    readonly property int shortList: 40

    readonly property var allApps: {
        DesktopEntries.applications.values.length;
        const q = filter.trim().toLowerCase();
        return DesktopEntries.applications.values
            .filter(e => !e.noDisplay && (q === "" || e.name.toLowerCase().includes(q) || e.id.toLowerCase().includes(q)))
            .sort((a, b) => a.name.localeCompare(b.name));
    }

    component EntryIcon: AppIcon {
        property var entry: null
        implicitSize: Tokens.appRowIcon
        source: Apps.iconPath(entry, "")
    }

    // ── default apps ──

    // ── the Dock ──

    // ── Dive, the game overlay (services/Dive) ──
    SettingsSection {
        width: parent.width
        title: I18n.tr("Music")
        Row {
            spacing: Tokens.space2
            ToneButton {
                icon: "library_music"
                text: I18n.tr("Open Music")
                onClicked: Media.open("albums")
            }
            ToneButton {
                icon: "create_new_folder"
                text: I18n.tr("Add a folder")
                onClicked: FilePicker.open({ title: I18n.tr("Choose a music folder"), directory: true }, paths => {
                    const home = Quickshell.env("HOME");
                    const have = Array.from(Config.options.music.folders);
                    const add = paths.map(p => p.replace(new RegExp("^" + home + "(?=/|$)"), "~")).filter(p => !have.includes(p));
                    Config.options.music.folders = have.concat(add);
                })
            }
        }
        Flow {
            width: parent.width
            spacing: Tokens.space2
            Repeater {
                model: Array.from(Config.options.music.folders)
                Chip {
                    required property string modelData
                    text: modelData + "  ✕"
                    Accessible.name: I18n.tr("Remove %1 from Music", modelData)
                    onClicked: Config.options.music.folders = Array.from(Config.options.music.folders).filter(r => r !== modelData)
                }
            }
        }
        SwitchRow {
            width: parent.width
            text: I18n.tr("Color from the album art")
            checked: Config.options.music.tinted
            onToggled: Config.options.music.tinted = !checked
        }
        SwitchRow {
            width: parent.width
            text: I18n.tr("Visualizer")
            checked: Config.options.music.visualizer
            onToggled: Config.options.music.visualizer = !checked
        }
    }

    SettingsSection {
        width: parent.width
        title: I18n.tr("Notes")

        StyledText {
            width: parent.width
            wrapMode: Text.Wrap
            style: "bodyMd"
            color: Colors.on.surfaceVariant
            text: I18n.tr("Notes are plain Markdown files in this folder. It can be an Obsidian vault: Reef adds nothing to it.")
        }
        Row {
            width: parent.width
            spacing: Tokens.space2
            StyledText {
                anchors.verticalCenter: parent.verticalCenter
                width: parent.width - chooseNotes.width - openNotes.width - parent.spacing * 2
                elide: Text.ElideMiddle
                style: "bodyLg"
                text: Notes.hasFolder ? Notes.folder.replace(Notes.home, "~") : I18n.tr("No folder chosen")
            }
            ToneButton {
                id: chooseNotes
                icon: "folder_open"
                text: Notes.hasFolder ? I18n.tr("Change") : I18n.tr("Choose a folder")
                onClicked: FilePicker.open({ title: I18n.tr("Choose a folder for your notes"), directory: true, folder: Notes.home + "/Documents" }, paths => {
                    if (paths.length > 0)
                        Config.options.notes.folder = paths[0];
                })
            }
            ToneButton {
                id: openNotes
                icon: "edit_note"
                text: I18n.tr("Open Notes")
                onClicked: Notes.open("")
            }
        }
        SwitchRow {
            width: parent.width
            text: I18n.tr("Show the note's first line in the list")
            checked: Config.options.notes.firstLine
            onToggled: Config.options.notes.firstLine = !Config.options.notes.firstLine
        }
        StyledText {
            width: parent.width
            style: "labelLg"
            text: I18n.tr("Editor font")
        }
        SegmentedButtons {
            width: parent.width
            label: I18n.tr("Editor font")
            options: [{ value: "sans", label: I18n.tr("Sans") }, { value: "mono", label: I18n.tr("Mono") }]
            current: Config.options.notes.font
            onSelected: v => Config.options.notes.font = v
        }
        StyledText {
            width: parent.width
            style: "labelLg"
            text: I18n.tr("Editor text size")
        }
        SegmentedButtons {
            width: parent.width
            label: I18n.tr("Editor text size")
            options: [{ value: "small", label: I18n.tr("Small") }, { value: "medium", label: I18n.tr("Medium") }, { value: "large", label: I18n.tr("Large") }]
            current: Config.options.notes.size
            onSelected: v => Config.options.notes.size = v
        }
        StyledText {
            width: parent.width
            style: "labelLg"
            text: I18n.tr("Open notes in")
        }
        SegmentedButtons {
            width: parent.width
            label: I18n.tr("Open notes in")
            options: [{ value: "edit", label: I18n.tr("Edit") }, { value: "preview", label: I18n.tr("Preview") }, { value: "last", label: I18n.tr("Last used") }]
            current: Config.options.notes.openIn
            onSelected: v => Config.options.notes.openIn = v
        }
    }

    SettingsSection {
        width: parent.width
        title: I18n.tr("Weather")

        StyledText {
            width: parent.width
            wrapMode: Text.Wrap
            style: "bodyMd"
            color: Colors.on.surfaceVariant
            linkColor: Colors.primary
            textFormat: Text.StyledText
            text: 'Weather data by <a href="https://open-meteo.com/">Open-Meteo.com</a>'
            onLinkActivated: link => Qt.openUrlExternally(link)
            HoverHandler {
                cursorShape: parent.hoveredLink !== "" ? Qt.PointingHandCursor : Qt.ArrowCursor
            }
        }
        Row {
            spacing: Tokens.space2
            ToneButton {
                icon: "partly_cloudy_day"
                text: I18n.tr("Open Weather")
                onClicked: Weather.open("")
            }
            ToneButton {
                icon: "add"
                text: I18n.tr("Add a city")
                onClicked: Weather.openSearch()
            }
        }
        StyledText {
            visible: Weather.cities.length > 0
            width: parent.width
            style: "labelLg"
            text: I18n.tr("Saved cities")
        }
        Flow {
            visible: Weather.cities.length > 0
            width: parent.width
            spacing: Tokens.space2
            Repeater {
                model: Weather.cities
                Chip {
                    required property var modelData
                    required property int index
                    text: modelData.name + "  ✕"
                    Accessible.name: I18n.tr("Remove %1", modelData.name)
                    onClicked: Weather.removeCity(index)
                }
            }
        }
        StyledText {
            visible: Weather.cities.length > 1
            width: parent.width
            style: "labelLg"
            text: I18n.tr("Shown by the widgets and the lock screen")
        }
        SegmentedButtons {
            visible: Weather.cities.length > 1
            width: parent.width
            label: I18n.tr("Shown by the widgets and the lock screen")
            options: Weather.cities.map((c, i) => ({ value: String(i), label: c.name }))
            current: String(Weather.homeIndex)
            onSelected: v => Weather.setHome(Number(v))
        }
        StyledText {
            width: parent.width
            style: "labelLg"
            text: I18n.tr("Temperature")
        }
        SegmentedButtons {
            width: parent.width
            label: I18n.tr("Temperature")
            options: [{ value: "c", label: I18n.tr("°C") }, { value: "f", label: I18n.tr("°F") }]
            current: Config.options.home.temperatureUnit
            onSelected: v => Config.options.home.temperatureUnit = v
        }
        StyledText {
            width: parent.width
            style: "labelLg"
            text: I18n.tr("Wind")
        }
        SegmentedButtons {
            width: parent.width
            label: I18n.tr("Wind")
            options: [{ value: "kmh", label: "km/h" }, { value: "ms", label: "m/s" }, { value: "mph", label: "mph" }, { value: "kn", label: "knots" }]
            current: Config.options.weather.wind
            onSelected: v => Config.options.weather.wind = v
        }
        SwitchRow {
            width: parent.width
            text: I18n.tr("Living sky")
            description: I18n.tr("Clouds, rain and snow move with the weather")
            checked: Config.options.weather.livingSky
            onToggled: Config.options.weather.livingSky = !Config.options.weather.livingSky
        }
        SwitchRow {
            width: parent.width
            text: I18n.tr("Rain and snow on cards")
            checked: Config.options.weather.cardEffects
            onToggled: Config.options.weather.cardEffects = !Config.options.weather.cardEffects
        }
    }

    SettingsSection {
        width: parent.width
        title: I18n.tr("Photos")

        StyledText {
            width: parent.width
            wrapMode: Text.Wrap
            style: "bodyMd"
            color: Colors.on.surfaceVariant
            text: I18n.tr("Albums are the folders inside these. Moving pictures between albums moves the files.")
        }
        Row {
            spacing: Tokens.space2
            ToneButton {
                icon: "photo_library"
                text: I18n.tr("Open Photos")
                onClicked: Photos.open("")
            }
            ToneButton {
                icon: "create_new_folder"
                text: I18n.tr("Add a folder")
                onClicked: FilePicker.open({ title: I18n.tr("Choose a folder of pictures"), directory: true, folder: Photos.home }, paths => {
                    const have = Array.from(Config.options.photos.roots);
                    const add = paths.map(p => p.replace(new RegExp("^" + Photos.home + "(?=/|$)"), "~")).filter(p => !have.includes(p));
                    Config.options.photos.roots = have.concat(add);
                })
            }
        }
        Flow {
            width: parent.width
            spacing: Tokens.space2
            Repeater {
                model: Array.from(Config.options.photos.roots)
                Chip {
                    required property string modelData
                    text: modelData + "  ✕"
                    Accessible.name: I18n.tr("Remove %1 from Photos", modelData)
                    onClicked: Config.options.photos.roots = Array.from(Config.options.photos.roots).filter(r => r !== modelData)
                }
            }
        }
        SwitchRow {
            width: parent.width
            text: I18n.tr("Include videos")
            description: I18n.tr("Recordings and other videos, opened in your video player")
            checked: Config.options.photos.videos
            onToggled: Config.options.photos.videos = !Config.options.photos.videos
        }
        SliderRow {
            width: parent.width
            text: I18n.tr("Thumbnail size")
            icon: "photo_size_select_large"
            from: Tokens.photosRowMin / Tokens.zoom
            to: Tokens.photosRowMax / Tokens.zoom
            stepSize: Tokens.photosRowStep / Tokens.zoom
            value: Config.options.photos.row
            format: v => Math.round(v) + " px"
            onMoved: v => Config.options.photos.row = Math.round(v)
        }
        SliderRow {
            width: parent.width
            text: I18n.tr("Slideshow")
            icon: "slideshow"
            from: 2
            to: 30
            stepSize: 1
            value: Config.options.photos.slideSeconds
            format: v => I18n.tr("%1 s a picture", Math.round(v))
            onMoved: v => Config.options.photos.slideSeconds = Math.round(v)
        }
        SwitchRow {
            width: parent.width
            text: I18n.tr("Save edits as a copy")
            description: I18n.tr("Off: Save over is the default (the original goes to the trash)")
            checked: Config.options.photos.editCopy
            onToggled: Config.options.photos.editCopy = !Config.options.photos.editCopy
        }
    }

    SettingsSection {
        width: parent.width
        title: I18n.tr("Calendar")

        StyledText {
            width: parent.width
            wrapMode: Text.Wrap
            style: "bodyMd"
            color: Colors.on.surfaceVariant
            text: "Your events are kept in " + Calendar.personalPath.replace(Calendar.home, "~") + ". Linked calendars are read-only and aren't synced online."
        }
        Row {
            spacing: Tokens.space2
            ToneButton {
                icon: "calendar_month"
                text: I18n.tr("Open Calendar")
                onClicked: Calendar.open("", "")
            }
            ToneButton {
                icon: "add"
                text: I18n.tr("Add a calendar file")
                onClicked: FilePicker.open({ title: I18n.tr("Choose a calendar file (.ics) or a folder of them"), folder: Calendar.home }, paths => {
                    for (const p of paths)
                        Calendar.addSource(p);
                })
            }
        }
        TextFieldRow {
            width: parent.width
            text: I18n.tr("Link a calendar address")
            placeholder: "https://…/basic.ics"
            value: ""
            onCommitted: v => {
                if (/^https?:\/\/\S+$/.test(v.trim()))
                    Calendar.addSource(v.trim());
            }
        }
        Repeater {
            model: Calendar.calendars
            Item {
                id: calRow
                required property var modelData
                width: parent.width
                height: Math.max(Tokens.settingsRowHeight, calText.implicitHeight)
                Rectangle {
                    id: calDot
                    anchors.verticalCenter: parent.verticalCenter
                    width: Tokens.settingsNavIcon
                    height: width
                    radius: Tokens.pill(width)
                    color: (Calendar.palette[calRow.modelData.color] ?? Calendar.palette[0]).fill
                    Icon {
                        anchors.centerIn: parent
                        name: calRow.modelData.icon
                        filled: true
                        color: (Calendar.palette[calRow.modelData.color] ?? Calendar.palette[0]).ink
                    }
                }
                Column {
                    id: calText
                    anchors.left: calDot.right
                    anchors.leftMargin: Tokens.space3
                    anchors.right: calTools.left
                    anchors.rightMargin: Tokens.space2
                    anchors.verticalCenter: parent.verticalCenter
                    StyledText {
                        width: parent.width
                        elide: Text.ElideRight
                        style: "rowLabel"
                        text: calRow.modelData.name + (calRow.modelData.readOnly ? " · read-only" : "")
                    }
                    StyledText {
                        width: parent.width
                        elide: Text.ElideMiddle
                        style: "bodySm"
                        color: calRow.modelData.error ? Colors.error : Colors.on.surfaceVariant
                        text: calRow.modelData.error || calRow.modelData.source.replace(Calendar.home, "~")
                    }
                }
                Row {
                    id: calTools
                    anchors.right: parent.right
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: Tokens.space1
                    Repeater {
                        model: Calendar.palette
                        Rectangle {
                            id: swatch
                            required property var modelData
                            required property int index
                            readonly property bool chosen: calRow.modelData.color === index
                            anchors.verticalCenter: parent.verticalCenter
                            width: Tokens.iconMd + Tokens.space1
                            height: width
                            radius: Tokens.pill(width)
                            color: modelData.fill
                            border.width: activeFocus || chosen ? 2 : 0
                            border.color: activeFocus ? Colors.primary : Colors.on.surface
                            activeFocusOnTab: true
                            Accessible.role: Accessible.RadioButton
                            Accessible.name: calRow.modelData.name + ", " + I18n.tr("color %1", index + 1)
                            Accessible.checked: chosen
                            Keys.onReturnPressed: Calendar.setColor(calRow.modelData.id, index)
                            Keys.onSpacePressed: Calendar.setColor(calRow.modelData.id, index)
                            MouseArea {
                                anchors.fill: parent
                                cursorShape: Qt.PointingHandCursor
                                onClicked: Calendar.setColor(calRow.modelData.id, swatch.index)
                            }
                        }
                    }
                    CayButton {
                        visible: calRow.modelData.readOnly
                        icon: "close"
                        label: I18n.tr("Remove %1 from Reef", calRow.modelData.name)
                        onClicked: Calendar.removeSource(calRow.modelData.id)
                    }
                }
            }
        }
        StyledText {
            width: parent.width
            style: "labelLg"
            text: I18n.tr("Opens on")
        }
        SegmentedButtons {
            width: parent.width
            label: I18n.tr("Opens on")
            options: [{ value: "month", label: I18n.tr("Month") }, { value: "week", label: I18n.tr("Week") }, { value: "agenda", label: I18n.tr("Agenda") }]
            current: Config.options.calendar.view
            onSelected: v => Config.options.calendar.view = v
        }
        StyledText {
            width: parent.width
            style: "labelLg"
            text: I18n.tr("First day of the week")
        }
        SegmentedButtons {
            width: parent.width
            label: I18n.tr("First day of the week")
            options: [{ value: "locale", label: I18n.tr("Automatic") }, { value: "monday", label: I18n.tr("Monday") }, { value: "sunday", label: I18n.tr("Sunday") }, { value: "saturday", label: I18n.tr("Saturday") }]
            current: Config.options.calendar.firstDay
            onSelected: v => Config.options.calendar.firstDay = v
        }
        StyledText {
            width: parent.width
            style: "labelLg"
            text: I18n.tr("New events remind you")
        }
        SegmentedButtons {
            width: parent.width
            label: I18n.tr("New events remind you")
            options: [{ value: "-1", label: I18n.tr("Never") }, { value: "0", label: I18n.tr("At start") }, { value: "5", label: I18n.tr("5 min") }, { value: "15", label: I18n.tr("15 min") },
                { value: "30", label: I18n.tr("30 min") }, { value: "60", label: I18n.tr("1 h") }]
            current: String(Config.options.calendar.reminder)
            onSelected: v => Config.options.calendar.reminder = Number(v)
        }
        StyledText {
            width: parent.width
            style: "labelLg"
            text: I18n.tr("New events last")
        }
        SegmentedButtons {
            width: parent.width
            label: I18n.tr("New events last")
            options: [{ value: "15", label: I18n.tr("15 min") }, { value: "30", label: I18n.tr("30 min") }, { value: "45", label: I18n.tr("45 min") }, { value: "60", label: I18n.tr("1 h") }, { value: "120", label: I18n.tr("2 h") }]
            current: String(Config.options.calendar.length)
            onSelected: v => Config.options.calendar.length = Number(v)
        }
        SliderRow {
            width: parent.width
            text: I18n.tr("Week view from")
            icon: "wb_twilight"
            from: 0
            to: 23
            stepSize: 1
            value: Config.options.calendar.weekFrom
            format: v => ("0" + Math.round(v)).slice(-2) + ":00"
            onMoved: v => {
                Config.options.calendar.weekFrom = Math.round(v);
                if (Config.options.calendar.weekTo <= Math.round(v))
                    Config.options.calendar.weekTo = Math.round(v) + 1;
            }
        }
        SliderRow {
            width: parent.width
            text: I18n.tr("Week view until")
            icon: "bedtime"
            from: 1
            to: 24
            stepSize: 1
            value: Config.options.calendar.weekTo
            format: v => ("0" + Math.round(v)).slice(-2) + ":00"
            onMoved: v => {
                Config.options.calendar.weekTo = Math.round(v);
                if (Config.options.calendar.weekFrom >= Math.round(v))
                    Config.options.calendar.weekFrom = Math.round(v) - 1;
            }
        }
        StyledText {
            width: parent.width
            wrapMode: Text.Wrap
            style: "bodyMd"
            color: Colors.on.surfaceVariant
            text: I18n.tr("Reminders come while the computer is on; ones missed while it was off are sent when Reef starts.")
        }
    }

    SettingsSection {
        width: parent.width
        title: I18n.tr("Clock")

        StyledText {
            width: parent.width
            wrapMode: Text.Wrap
            style: "bodyMd"
            color: Colors.on.surfaceVariant
            text: I18n.tr("Alarms ring only while the computer is on: they don't wake it from sleep.")
        }
        ToneButton {
            icon: "alarm"
            text: I18n.tr("Open Clock")
            onClicked: Clock.open("")
        }
        StyledText {
            width: parent.width
            style: "labelLg"
            text: I18n.tr("Alarm sound")
        }
        SegmentedButtons {
            width: parent.width
            label: I18n.tr("Alarm sound")
            options: Sounds.alarmSounds
            current: Config.options.clock.sound
            onSelected: v => {
                Config.options.clock.sound = v;
                Sounds.playAlarm(v, Config.options.clock.volume);
            }
        }
        SliderRow {
            width: parent.width
            text: I18n.tr("Alarm volume")
            icon: "volume_up"
            from: 0.1
            to: 1
            stepSize: 0.05
            value: Config.options.clock.volume
            format: v => Math.round(v * 100) + "%"
            onMoved: v => Config.options.clock.volume = v
        }
        StyledText {
            width: parent.width
            style: "labelLg"
            text: I18n.tr("Snooze for")
        }
        SegmentedButtons {
            width: parent.width
            label: I18n.tr("Snooze for")
            options: [{ value: "5", label: I18n.tr("5 min") }, { value: "10", label: I18n.tr("10 min") }, { value: "15", label: I18n.tr("15 min") }]
            current: String(Config.options.clock.snoozeMinutes)
            onSelected: v => Config.options.clock.snoozeMinutes = Number(v)
        }
        SliderRow {
            width: parent.width
            text: I18n.tr("Ring for")
            icon: "notifications_active"
            from: 1
            to: 30
            stepSize: 1
            value: Config.options.clock.ringMinutes
            format: v => I18n.tr("%1 min", Math.round(v))
            onMoved: v => Config.options.clock.ringMinutes = Math.round(v)
        }
        SwitchRow {
            width: parent.width
            text: I18n.tr("Show timers in the Island")
            checked: Config.options.island.activities.timer
            onToggled: Config.options.island.activities.timer = !Config.options.island.activities.timer
        }
        SwitchRow {
            width: parent.width
            text: I18n.tr("Keep the computer awake while an alarm is on")
            description: I18n.tr("So it doesn't go to sleep before an alarm rings")
            checked: Config.options.clock.keepAwake
            onToggled: Config.options.clock.keepAwake = !Config.options.clock.keepAwake
        }
    }

    SettingsSection {
        width: parent.width
        title: I18n.tr("Dive")

        StyledText {
            width: parent.width
            wrapMode: Text.Wrap
            style: "bodyMd"
            color: Colors.on.surfaceVariant
            text: KeyBinds.of("dive") !== "" ? I18n.tr("The game overlay, on %1.", KeyBinds.of("dive")) : I18n.tr("The game overlay.")
        }
        StyledText {
            width: parent.width
            style: "labelLg"
            text: I18n.tr("Cards")
        }
        Flow {
            width: parent.width
            spacing: Tokens.space2
            Repeater {
                model: [["capture", I18n.tr("Capture")], ["audio", I18n.tr("Audio")], ["performance", I18n.tr("Performance")], ["music", I18n.tr("Music")],
                    ["note", I18n.tr("Note")], ["timer", I18n.tr("Timer")], ["coral", "Coral"], ["status", I18n.tr("Status")],
                    ["clips", I18n.tr("Clips")], ["crosshair", I18n.tr("Crosshair")], ["window", I18n.tr("Pin a window")], ["tasks", I18n.tr("Tasks")]]
                Chip {
                    required property var modelData
                    readonly property bool on: { Dive.cards; return Dive.card(modelData[0]).on; }
                    text: modelData[1]
                    tone: on ? "accent" : "neutral"
                    neutralColor: Colors.surfaceContainerHighest
                    Accessible.checkable: true
                    Accessible.checked: on
                    onClicked: Dive.toggleCard(modelData[0])
                }
            }
        }
        PillButton {
            width: parent.width
            height: Tokens.settingsButtonHeight
            neutralColor: Colors.surfaceContainerHighest
            text: I18n.tr("Put the cards back in their places")
            onClicked: Dive.resetPlaces()
        }
        StyledText {
            width: parent.width
            style: "labelLg"
            text: I18n.tr("Game mode")
        }
        SwitchRow {
            width: parent.width
            text: I18n.tr("Do not disturb")
            checked: Config.options.dive.gameModeDnd
            onToggled: Config.options.dive.gameModeDnd = !Config.options.dive.gameModeDnd
        }
        SwitchRow {
            width: parent.width
            text: I18n.tr("Keep awake")
            checked: Config.options.dive.gameModeKeepAwake
            onToggled: Config.options.dive.gameModeKeepAwake = !Config.options.dive.gameModeKeepAwake
        }
        SwitchRow {
            width: parent.width
            visible: GameMode.hasPerformanceProfile
            text: I18n.tr("Performance power profile")
            checked: Config.options.dive.gameModePerformance
            onToggled: Config.options.dive.gameModePerformance = !Config.options.dive.gameModePerformance
        }
        SwitchRow {
            width: parent.width
            text: I18n.tr("Turn off animations, blur and shadows")
            checked: Config.options.dive.gameModeEffects
            onToggled: Config.options.dive.gameModeEffects = !Config.options.dive.gameModeEffects
        }
        StyledText {
            width: parent.width
            visible: Object.keys(Config.options.dive.profiles ?? {}).length > 0
            style: "labelLg"
            text: I18n.tr("Game profiles")
        }
        Repeater {
            model: Object.keys(Config.options.dive.profiles ?? {}).sort()
            Item {
                id: profileRow
                required property string modelData
                readonly property var profile: Config.options.dive.profiles[modelData] ?? ({})
                width: parent.width
                height: Tokens.settingsRowHeight
                StyledText {
                    anchors.verticalCenter: parent.verticalCenter
                    width: parent.width - forget.width - Tokens.space3
                    elide: Text.ElideRight
                    style: "rowLabel"
                    text: (profileRow.profile.name || profileRow.modelData) + (profileRow.profile.gameMode ? " · Game mode" : "")
                }
                PillButton {
                    id: forget
                    anchors.right: parent.right
                    anchors.verticalCenter: parent.verticalCenter
                    neutralColor: Colors.surfaceContainerHighest
                    text: I18n.tr("Forget")
                    onClicked: {
                        const all = Object.assign({}, Config.options.dive.profiles);
                        delete all[profileRow.modelData];
                        Config.options.dive.profiles = all;
                    }
                }
            }
        }
        SwitchRow {
            width: parent.width
            visible: Dive.hasReplay
            text: I18n.tr("Replay buffer")
            description: I18n.tr("Keeps the last moments of the screen in memory so Save the last can keep them")
            checked: Config.options.dive.replay
            onToggled: Config.options.dive.replay = !Config.options.dive.replay
        }
        SliderRow {
            width: parent.width
            visible: Dive.hasReplay && Config.options.dive.replay
            text: I18n.tr("Replay length")
            icon: "history"
            from: 10
            to: 120
            stepSize: 5
            value: Config.options.dive.replaySeconds
            format: v => Math.round(v) + " s"
            onMoved: v => Config.options.dive.replaySeconds = Math.round(v)
        }
        SwitchRow {
            width: parent.width
            text: I18n.tr("Record with sound")
            description: I18n.tr("Record in Dive includes what the speakers play")
            checked: Config.options.dive.recordSound
            onToggled: Config.options.dive.recordSound = !Config.options.dive.recordSound
        }
        SwitchRow {
            width: parent.width
            text: I18n.tr("Break reminder")
            description: I18n.tr("A reminder after a long stretch of one game")
            checked: Config.options.dive.breakReminder
            onToggled: Config.options.dive.breakReminder = !Config.options.dive.breakReminder
        }
        SliderRow {
            width: parent.width
            visible: Config.options.dive.breakReminder
            text: I18n.tr("Remind me every")
            icon: "self_improvement"
            from: 30
            to: 240
            stepSize: 15
            value: Config.options.dive.breakMinutes
            format: v => Dive.formatPlayed(Math.round(v) * 60000)
            onMoved: v => Config.options.dive.breakMinutes = Math.round(v)
        }
        SwitchRow {
            width: parent.width
            text: I18n.tr("Controller")
            description: I18n.trn("%1 controller connected", "%1 controllers connected", Dive.pads)
            checked: Config.options.dive.controller
            onToggled: Config.options.dive.controller = !Config.options.dive.controller
        }
        StyledText {
            width: parent.width
            visible: Config.options.dive.controller
            style: "rowLabel"
            text: I18n.tr("Open Dive with")
        }
        SegmentedButtons {
            width: parent.width
            visible: Config.options.dive.controller
            label: I18n.tr("Open Dive with")
            options: [{ value: "select+start", label: I18n.tr("Select + Start") }, { value: "guide", label: I18n.tr("Guide") }, { value: "select", label: I18n.tr("Select") }, { value: "start", label: I18n.tr("Start") }]
            current: Config.options.dive.padOpen
            onSelected: v => Config.options.dive.padOpen = v
        }
        SwitchRow {
            width: parent.width
            visible: Config.options.dive.controller
            text: I18n.tr("Keep the controller from the game")
            description: I18n.tr("While Dive is open, the game doesn't see the presses")
            checked: Config.options.dive.padGrab
            onToggled: Config.options.dive.padGrab = !Config.options.dive.padGrab
        }
    }

    // ── every app ──
}
