import QtQuick
import Quickshell
import Quickshell.Widgets
import qs.theme
import qs.services
import qs.components

// Settings → Apps: default apps (xdg-mime, through DefaultApps), the Dock's pins in order,
// and every installed app with a pin button and a "Show in search" switch.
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
        source: Quickshell.iconPath(entry?.icon ?? "", "application-x-executable")
    }

    // ── default apps ──
    SettingsSection {
        width: parent.width
        title: "Default apps"

        Repeater {
            model: DefaultApps.kinds

            Column {
                id: kindRow
                required property var modelData
                readonly property bool open: root.expanded === modelData.id
                readonly property var chosen: DefaultApps.entryFor(modelData.id)
                width: parent.width
                spacing: Tokens.space2

                // The kind, and the app that opens it now.
                Item {
                    width: parent.width
                    height: Tokens.settingsRowHeight

                    activeFocusOnTab: true
                    Accessible.role: Accessible.Button
                    Accessible.name: kindRow.modelData.label + ", " + (kindRow.chosen?.name ?? "not set")
                    Keys.onReturnPressed: root.expanded = kindRow.open ? "" : kindRow.modelData.id
                    Keys.onSpacePressed: root.expanded = kindRow.open ? "" : kindRow.modelData.id

                    Rectangle {
                        anchors.fill: parent
                        anchors.margins: -Tokens.space2
                        radius: Tokens.radiusLg
                        color: Qt.alpha(Colors.on.surface, kindMouse.containsMouse ? Tokens.stateHoverOpacity : 0)
                        border.width: parent.activeFocus ? 2 : 0
                        border.color: Colors.primary
                    }
                    Row {
                        anchors.verticalCenter: parent.verticalCenter
                        spacing: Tokens.space3
                        Icon {
                            anchors.verticalCenter: parent.verticalCenter
                            name: kindRow.modelData.icon
                            size: Tokens.iconMd
                            color: Colors.on.surfaceVariant
                        }
                        StyledText {
                            anchors.verticalCenter: parent.verticalCenter
                            style: "rowLabel"
                            text: kindRow.modelData.label
                        }
                    }
                    Row {
                        anchors.right: parent.right
                        anchors.verticalCenter: parent.verticalCenter
                        spacing: Tokens.space2
                        EntryIcon {
                            anchors.verticalCenter: parent.verticalCenter
                            visible: kindRow.chosen !== null
                            entry: kindRow.chosen
                            implicitSize: Tokens.iconLg
                        }
                        StyledText {
                            anchors.verticalCenter: parent.verticalCenter
                            style: "segmentLabel"
                            color: Colors.on.surfaceVariant
                            text: kindRow.chosen?.name ?? (DefaultApps.loading ? "" : "Not set")
                        }
                        Icon {
                            anchors.verticalCenter: parent.verticalCenter
                            name: kindRow.open ? "expand_less" : "expand_more"
                            size: Tokens.iconMd
                            color: Colors.on.surfaceVariant
                        }
                    }
                    MouseArea {
                        id: kindMouse
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: root.expanded = kindRow.open ? "" : kindRow.modelData.id
                    }
                }

                // The apps that can open it.
                Flow {
                    width: parent.width
                    visible: kindRow.open
                    spacing: Tokens.space2

                    StyledText {
                        visible: kindRow.open && DefaultApps.candidates(kindRow.modelData.id).length === 0
                        style: "bodyMd"
                        color: Colors.on.surfaceVariant
                        text: "No installed app opens these"
                    }
                    Repeater {
                        model: kindRow.open ? DefaultApps.candidates(kindRow.modelData.id) : []
                        Item {
                            id: choice
                            required property var modelData
                            readonly property bool selected: DefaultApps.current[kindRow.modelData.id] === modelData.id
                            width: choiceRow.implicitWidth + Tokens.space3 * 2
                            height: Tokens.settingsButtonHeight

                            activeFocusOnTab: true
                            Accessible.role: Accessible.RadioButton
                            Accessible.name: modelData.name
                            Accessible.checked: selected
                            Keys.onReturnPressed: DefaultApps.set(kindRow.modelData.id, modelData.id)
                            Keys.onSpacePressed: DefaultApps.set(kindRow.modelData.id, modelData.id)

                            ColorSpring {
                                id: choiceBg
                                spec: Motion.effectsDefault
                                target: choice.selected ? Colors.primaryContainer : Colors.surfaceContainerHighest
                            }
                            Rectangle {
                                anchors.fill: parent
                                radius: height / 2
                                color: choiceBg.value
                                border.width: choice.activeFocus ? 2 : 0
                                border.color: Colors.primary
                            }
                            Row {
                                id: choiceRow
                                anchors.centerIn: parent
                                spacing: Tokens.space2
                                EntryIcon {
                                    anchors.verticalCenter: parent.verticalCenter
                                    entry: choice.modelData
                                    implicitSize: Tokens.iconMd
                                }
                                StyledText {
                                    anchors.verticalCenter: parent.verticalCenter
                                    style: "segmentLabel"
                                    color: choice.selected ? Colors.on.primaryContainer : Colors.on.surface
                                    text: choice.modelData.name
                                }
                            }
                            MouseArea {
                                anchors.fill: parent
                                cursorShape: Qt.PointingHandCursor
                                onClicked: DefaultApps.set(kindRow.modelData.id, choice.modelData.id)
                            }
                        }
                    }
                }
            }
        }
    }

    // ── the Dock ──
    SettingsSection {
        width: parent.width
        title: "Dock"

        StyledText {
            visible: Apps.pinnedIds.length === 0
            style: "bodyMd"
            color: Colors.on.surfaceVariant
            text: "No pinned apps"
        }
        Repeater {
            model: Apps.pinnedIds

            Item {
                id: pinRow
                required property string modelData
                required property int index
                readonly property var entry: DesktopEntries.byId(modelData)
                width: parent.width
                height: Tokens.appRowIcon

                Row {
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: Tokens.space3
                    EntryIcon {
                        anchors.verticalCenter: parent.verticalCenter
                        entry: pinRow.entry
                    }
                    StyledText {
                        anchors.verticalCenter: parent.verticalCenter
                        style: "rowLabel"
                        text: pinRow.entry?.name ?? pinRow.modelData
                    }
                }
                Row {
                    anchors.right: parent.right
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: Tokens.space1
                    CayButton {
                        icon: "arrow_upward"
                        label: "Move " + (pinRow.entry?.name ?? "app") + " earlier"
                        enabled: pinRow.index > 0
                        opacity: enabled ? 1 : Tokens.disabledOpacity
                        onClicked: Apps.movePin(pinRow.modelData, -1)
                    }
                    CayButton {
                        icon: "arrow_downward"
                        label: "Move " + (pinRow.entry?.name ?? "app") + " later"
                        enabled: pinRow.index < Apps.pinnedIds.length - 1
                        opacity: enabled ? 1 : Tokens.disabledOpacity
                        onClicked: Apps.movePin(pinRow.modelData, 1)
                    }
                    CayButton {
                        icon: "keep_off"
                        label: "Unpin " + (pinRow.entry?.name ?? "app")
                        onClicked: Apps.unpin(pinRow.modelData)
                    }
                }
            }
        }
    }

    // ── Dive, the game overlay (services/Dive) ──
    SettingsSection {
        width: parent.width
        title: "Notes"

        StyledText {
            width: parent.width
            wrapMode: Text.Wrap
            style: "bodyMd"
            color: Colors.on.surfaceVariant
            text: "Notes are plain Markdown files in this folder. It can be an Obsidian vault: Reef adds nothing to it."
        }
        Row {
            width: parent.width
            spacing: Tokens.space2
            StyledText {
                anchors.verticalCenter: parent.verticalCenter
                width: parent.width - chooseNotes.width - openNotes.width - parent.spacing * 2
                elide: Text.ElideMiddle
                style: "bodyLg"
                text: Notes.hasFolder ? Notes.folder.replace(Notes.home, "~") : "No folder chosen"
            }
            ToneButton {
                id: chooseNotes
                icon: "folder_open"
                text: Notes.hasFolder ? "Change" : "Choose a folder"
                onClicked: FilePicker.open({ title: "Choose a folder for your notes", directory: true, folder: Notes.home + "/Documents" }, paths => {
                    if (paths.length > 0)
                        Config.options.notes.folder = paths[0];
                })
            }
            ToneButton {
                id: openNotes
                icon: "edit_note"
                text: "Open Notes"
                onClicked: Notes.open("")
            }
        }
        SwitchRow {
            width: parent.width
            text: "Show the note's first line in the list"
            checked: Config.options.notes.firstLine
            onToggled: Config.options.notes.firstLine = !Config.options.notes.firstLine
        }
        StyledText {
            width: parent.width
            style: "labelLg"
            text: "Editor font"
        }
        SegmentedButtons {
            width: parent.width
            label: "Editor font"
            options: [{ value: "sans", label: "Sans" }, { value: "mono", label: "Mono" }]
            current: Config.options.notes.font
            onSelected: v => Config.options.notes.font = v
        }
        StyledText {
            width: parent.width
            style: "labelLg"
            text: "Editor text size"
        }
        SegmentedButtons {
            width: parent.width
            label: "Editor text size"
            options: [{ value: "small", label: "Small" }, { value: "medium", label: "Medium" }, { value: "large", label: "Large" }]
            current: Config.options.notes.size
            onSelected: v => Config.options.notes.size = v
        }
    }

    SettingsSection {
        width: parent.width
        title: "Weather"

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
                text: "Open Weather"
                onClicked: Weather.open("")
            }
            ToneButton {
                icon: "add"
                text: "Add a city"
                onClicked: Weather.openSearch()
            }
        }
        StyledText {
            visible: Weather.cities.length > 0
            width: parent.width
            style: "labelLg"
            text: "Saved cities"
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
                    Accessible.name: "Remove " + modelData.name
                    onClicked: Weather.removeCity(index)
                }
            }
        }
        StyledText {
            visible: Weather.cities.length > 1
            width: parent.width
            style: "labelLg"
            text: "Shown by the widgets and the lock screen"
        }
        SegmentedButtons {
            visible: Weather.cities.length > 1
            width: parent.width
            label: "Shown by the widgets and the lock screen"
            options: Weather.cities.map((c, i) => ({ value: String(i), label: c.name }))
            current: String(Weather.homeIndex)
            onSelected: v => Weather.setHome(Number(v))
        }
        StyledText {
            width: parent.width
            style: "labelLg"
            text: "Temperature"
        }
        SegmentedButtons {
            width: parent.width
            label: "Temperature"
            options: [{ value: "c", label: "°C" }, { value: "f", label: "°F" }]
            current: Config.options.home.temperatureUnit
            onSelected: v => Config.options.home.temperatureUnit = v
        }
        StyledText {
            width: parent.width
            style: "labelLg"
            text: "Wind"
        }
        SegmentedButtons {
            width: parent.width
            label: "Wind"
            options: [{ value: "kmh", label: "km/h" }, { value: "ms", label: "m/s" }, { value: "mph", label: "mph" }, { value: "kn", label: "knots" }]
            current: Config.options.weather.wind
            onSelected: v => Config.options.weather.wind = v
        }
        SwitchRow {
            width: parent.width
            text: "Living sky"
            description: "Clouds, rain and snow move with the weather"
            checked: Config.options.weather.livingSky
            onToggled: Config.options.weather.livingSky = !Config.options.weather.livingSky
        }
        SwitchRow {
            width: parent.width
            text: "Rain and snow on cards"
            checked: Config.options.weather.cardEffects
            onToggled: Config.options.weather.cardEffects = !Config.options.weather.cardEffects
        }
    }

    SettingsSection {
        width: parent.width
        title: "Photos"

        StyledText {
            width: parent.width
            wrapMode: Text.Wrap
            style: "bodyMd"
            color: Colors.on.surfaceVariant
            text: "Albums are the folders inside these. Moving pictures between albums moves the files."
        }
        Row {
            spacing: Tokens.space2
            ToneButton {
                icon: "photo_library"
                text: "Open Photos"
                onClicked: Photos.open("")
            }
            ToneButton {
                icon: "create_new_folder"
                text: "Add a folder"
                onClicked: FilePicker.open({ title: "Choose a folder of pictures", directory: true, folder: Photos.home }, paths => {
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
                    Accessible.name: "Remove " + modelData + " from Photos"
                    onClicked: Config.options.photos.roots = Array.from(Config.options.photos.roots).filter(r => r !== modelData)
                }
            }
        }
        SwitchRow {
            width: parent.width
            text: "Include videos"
            description: "Recordings and other videos, opened in your video player"
            checked: Config.options.photos.videos
            onToggled: Config.options.photos.videos = !Config.options.photos.videos
        }
        SliderRow {
            width: parent.width
            text: "Thumbnail size"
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
            text: "Slideshow"
            icon: "slideshow"
            from: 2
            to: 30
            stepSize: 1
            value: Config.options.photos.slideSeconds
            format: v => Math.round(v) + " s a picture"
            onMoved: v => Config.options.photos.slideSeconds = Math.round(v)
        }
        SwitchRow {
            width: parent.width
            text: "Save edits as a copy"
            description: "Off: Save over is the default (the original goes to the trash)"
            checked: Config.options.photos.editCopy
            onToggled: Config.options.photos.editCopy = !Config.options.photos.editCopy
        }
    }

    SettingsSection {
        width: parent.width
        title: "Calendar"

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
                text: "Open Calendar"
                onClicked: Calendar.open("", "")
            }
            ToneButton {
                icon: "add"
                text: "Add a calendar file"
                onClicked: FilePicker.open({ title: "Choose a calendar file (.ics) or a folder of them", folder: Calendar.home }, paths => {
                    for (const p of paths)
                        Calendar.addSource(p);
                })
            }
        }
        TextFieldRow {
            width: parent.width
            text: "Link a calendar address"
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
                    radius: width / 2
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
                            radius: width / 2
                            color: modelData.fill
                            border.width: activeFocus || chosen ? 2 : 0
                            border.color: activeFocus ? Colors.primary : Colors.on.surface
                            activeFocusOnTab: true
                            Accessible.role: Accessible.RadioButton
                            Accessible.name: calRow.modelData.name + ", color " + (index + 1)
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
                        label: "Remove " + calRow.modelData.name + " from Reef"
                        onClicked: Calendar.removeSource(calRow.modelData.id)
                    }
                }
            }
        }
        StyledText {
            width: parent.width
            style: "labelLg"
            text: "Opens on"
        }
        SegmentedButtons {
            width: parent.width
            label: "Opens on"
            options: [{ value: "month", label: "Month" }, { value: "week", label: "Week" }, { value: "agenda", label: "Agenda" }]
            current: Config.options.calendar.view
            onSelected: v => Config.options.calendar.view = v
        }
        StyledText {
            width: parent.width
            style: "labelLg"
            text: "First day of the week"
        }
        SegmentedButtons {
            width: parent.width
            label: "First day of the week"
            options: [{ value: "locale", label: "Automatic" }, { value: "monday", label: "Monday" }, { value: "sunday", label: "Sunday" }, { value: "saturday", label: "Saturday" }]
            current: Config.options.calendar.firstDay
            onSelected: v => Config.options.calendar.firstDay = v
        }
        StyledText {
            width: parent.width
            style: "labelLg"
            text: "New events remind you"
        }
        SegmentedButtons {
            width: parent.width
            label: "New events remind you"
            options: [{ value: "-1", label: "Never" }, { value: "0", label: "At start" }, { value: "5", label: "5 min" }, { value: "15", label: "15 min" },
                { value: "30", label: "30 min" }, { value: "60", label: "1 h" }]
            current: String(Config.options.calendar.reminder)
            onSelected: v => Config.options.calendar.reminder = Number(v)
        }
        StyledText {
            width: parent.width
            style: "labelLg"
            text: "New events last"
        }
        SegmentedButtons {
            width: parent.width
            label: "New events last"
            options: [{ value: "15", label: "15 min" }, { value: "30", label: "30 min" }, { value: "45", label: "45 min" }, { value: "60", label: "1 h" }, { value: "120", label: "2 h" }]
            current: String(Config.options.calendar.length)
            onSelected: v => Config.options.calendar.length = Number(v)
        }
        SliderRow {
            width: parent.width
            text: "Week view from"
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
            text: "Week view until"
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
            text: "Reminders come while the computer is on; ones missed while it was off are sent when Reef starts."
        }
    }

    SettingsSection {
        width: parent.width
        title: "Clock"

        StyledText {
            width: parent.width
            wrapMode: Text.Wrap
            style: "bodyMd"
            color: Colors.on.surfaceVariant
            text: "Alarms ring only while the computer is on: they don't wake it from sleep."
        }
        ToneButton {
            icon: "alarm"
            text: "Open Clock"
            onClicked: Clock.open("")
        }
        StyledText {
            width: parent.width
            style: "labelLg"
            text: "Alarm sound"
        }
        SegmentedButtons {
            width: parent.width
            label: "Alarm sound"
            options: Sounds.alarmSounds
            current: Config.options.clock.sound
            onSelected: v => {
                Config.options.clock.sound = v;
                Sounds.playAlarm(v, Config.options.clock.volume);
            }
        }
        SliderRow {
            width: parent.width
            text: "Alarm volume"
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
            text: "Snooze for"
        }
        SegmentedButtons {
            width: parent.width
            label: "Snooze for"
            options: [{ value: "5", label: "5 min" }, { value: "10", label: "10 min" }, { value: "15", label: "15 min" }]
            current: String(Config.options.clock.snoozeMinutes)
            onSelected: v => Config.options.clock.snoozeMinutes = Number(v)
        }
        SliderRow {
            width: parent.width
            text: "Ring for"
            icon: "notifications_active"
            from: 1
            to: 30
            stepSize: 1
            value: Config.options.clock.ringMinutes
            format: v => Math.round(v) + " min"
            onMoved: v => Config.options.clock.ringMinutes = Math.round(v)
        }
        SwitchRow {
            width: parent.width
            text: "Show timers in the Island"
            checked: Config.options.island.activities.timer
            onToggled: Config.options.island.activities.timer = !Config.options.island.activities.timer
        }
        SwitchRow {
            width: parent.width
            text: "Keep the computer awake while an alarm is on"
            description: "So it doesn't go to sleep before an alarm rings"
            checked: Config.options.clock.keepAwake
            onToggled: Config.options.clock.keepAwake = !Config.options.clock.keepAwake
        }
    }

    SettingsSection {
        width: parent.width
        title: "Dive"

        StyledText {
            width: parent.width
            wrapMode: Text.Wrap
            style: "bodyMd"
            color: Colors.on.surfaceVariant
            text: "The game overlay, on Super+G."
        }
        StyledText {
            width: parent.width
            style: "labelLg"
            text: "Cards"
        }
        Flow {
            width: parent.width
            spacing: Tokens.space2
            Repeater {
                model: [["capture", "Capture"], ["audio", "Audio"], ["performance", "Performance"], ["music", "Music"],
                    ["note", "Note"], ["timer", "Timer"], ["coral", "Coral"], ["status", "Status"],
                    ["clips", "Clips"], ["crosshair", "Crosshair"], ["window", "Pin a window"], ["tasks", "Tasks"]]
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
            text: "Put the cards back in their places"
            onClicked: Dive.resetPlaces()
        }
        StyledText {
            width: parent.width
            style: "labelLg"
            text: "Game mode"
        }
        SwitchRow {
            width: parent.width
            text: "Do not disturb"
            checked: Config.options.dive.gameModeDnd
            onToggled: Config.options.dive.gameModeDnd = !Config.options.dive.gameModeDnd
        }
        SwitchRow {
            width: parent.width
            text: "Keep awake"
            checked: Config.options.dive.gameModeKeepAwake
            onToggled: Config.options.dive.gameModeKeepAwake = !Config.options.dive.gameModeKeepAwake
        }
        SwitchRow {
            width: parent.width
            visible: GameMode.hasPerformanceProfile
            text: "Performance power profile"
            checked: Config.options.dive.gameModePerformance
            onToggled: Config.options.dive.gameModePerformance = !Config.options.dive.gameModePerformance
        }
        SwitchRow {
            width: parent.width
            text: "Turn off animations, blur and shadows"
            checked: Config.options.dive.gameModeEffects
            onToggled: Config.options.dive.gameModeEffects = !Config.options.dive.gameModeEffects
        }
        StyledText {
            width: parent.width
            visible: Object.keys(Config.options.dive.profiles ?? {}).length > 0
            style: "labelLg"
            text: "Game profiles"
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
                    text: "Forget"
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
            text: "Replay buffer"
            description: "Keeps the last moments of the screen in memory so Save the last can keep them"
            checked: Config.options.dive.replay
            onToggled: Config.options.dive.replay = !Config.options.dive.replay
        }
        SliderRow {
            width: parent.width
            visible: Dive.hasReplay && Config.options.dive.replay
            text: "Replay length"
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
            text: "Record with sound"
            description: "Record in Dive includes what the speakers play"
            checked: Config.options.dive.recordSound
            onToggled: Config.options.dive.recordSound = !Config.options.dive.recordSound
        }
        SwitchRow {
            width: parent.width
            text: "Break reminder"
            description: "A reminder after a long stretch of one game"
            checked: Config.options.dive.breakReminder
            onToggled: Config.options.dive.breakReminder = !Config.options.dive.breakReminder
        }
        SliderRow {
            width: parent.width
            visible: Config.options.dive.breakReminder
            text: "Remind me every"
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
            text: "Controller"
            description: Dive.pads === 1 ? "1 controller connected" : Dive.pads + " controllers connected"
            checked: Config.options.dive.controller
            onToggled: Config.options.dive.controller = !Config.options.dive.controller
        }
        StyledText {
            width: parent.width
            visible: Config.options.dive.controller
            style: "rowLabel"
            text: "Open Dive with"
        }
        SegmentedButtons {
            width: parent.width
            visible: Config.options.dive.controller
            label: "Open Dive with"
            options: [{ value: "select+start", label: "Select + Start" }, { value: "guide", label: "Guide" }, { value: "select", label: "Select" }, { value: "start", label: "Start" }]
            current: Config.options.dive.padOpen
            onSelected: v => Config.options.dive.padOpen = v
        }
        SwitchRow {
            width: parent.width
            visible: Config.options.dive.controller
            text: "Keep the controller from the game"
            description: "While Dive is open, the game doesn't see the presses"
            checked: Config.options.dive.padGrab
            onToggled: Config.options.dive.padGrab = !Config.options.dive.padGrab
        }
    }

    // ── every app ──
    SettingsSection {
        width: parent.width
        title: "Apps in search"

        // Filter
        Rectangle {
            width: parent.width
            height: Tokens.settingsNavRow
            radius: height / 2
            color: Colors.surfaceContainerHighest
            border.width: filterInput.activeFocus ? 2 : 0
            border.color: Colors.primary

            Icon {
                id: filterIcon
                x: Tokens.space3_5
                anchors.verticalCenter: parent.verticalCenter
                name: "search"
                size: Tokens.iconSm
            }
            TextInput {
                id: filterInput
                anchors.left: filterIcon.right
                anchors.leftMargin: Tokens.space2
                anchors.right: parent.right
                anchors.rightMargin: Tokens.space3_5
                anchors.verticalCenter: parent.verticalCenter
                clip: true
                color: Colors.on.surface
                selectionColor: Colors.primaryContainer
                selectedTextColor: Colors.on.primaryContainer
                font: Type.font("segmentLabel", undefined, QsWindow.window?.textScale ?? 1)
                activeFocusOnTab: true
                Accessible.role: Accessible.EditableText
                Accessible.name: "Filter apps"
                onTextChanged: root.filter = text

                StyledText {
                    anchors.verticalCenter: parent.verticalCenter
                    visible: filterInput.text === ""
                    style: "segmentLabel"
                    color: Colors.on.surfaceVariant
                    text: "Filter apps"
                }
            }
        }

        Repeater {
            model: root.showAll || root.filter !== "" ? root.allApps : root.allApps.slice(0, root.shortList)

            Item {
                id: appRow
                required property var modelData
                readonly property bool pinned: Apps.pinnedIds.includes(modelData.id)
                readonly property bool shown: !Config.options.apps.hidden.includes(modelData.id)
                width: parent.width
                height: Math.max(Tokens.appRowIcon, Tokens.switchHeight)

                Row {
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: Tokens.space3
                    EntryIcon {
                        anchors.verticalCenter: parent.verticalCenter
                        entry: appRow.modelData
                    }
                    StyledText {
                        anchors.verticalCenter: parent.verticalCenter
                        width: appRow.width - Tokens.appRowIcon - Tokens.cayButton - Tokens.switchWidth - Tokens.space3 * 3
                        style: "rowLabel"
                        elide: Text.ElideRight
                        opacity: appRow.shown ? 1 : Tokens.disabledOpacity
                        text: appRow.modelData.name
                    }
                }
                Row {
                    anchors.right: parent.right
                    anchors.verticalCenter: parent.verticalCenter
                    spacing: Tokens.space3
                    CayButton {
                        anchors.verticalCenter: parent.verticalCenter
                        icon: "keep"
                        selected: appRow.pinned
                        label: (appRow.pinned ? "Unpin " : "Pin ") + appRow.modelData.name + (appRow.pinned ? " from the Dock" : " to the Dock")
                        onClicked: Apps.togglePin(appRow.modelData.id)
                    }
                    Switch {
                        anchors.verticalCenter: parent.verticalCenter
                        checked: appRow.shown
                        label: "Show " + appRow.modelData.name + " in search"
                        onToggled: Apps.setHidden(appRow.modelData.id, appRow.shown)
                    }
                }
            }
        }

        PillButton {
            visible: !root.showAll && root.filter === "" && root.allApps.length > root.shortList
            width: parent.width
            height: Tokens.settingsButtonHeight
            neutralColor: Colors.surfaceContainerHighest
            text: `Show all ${root.allApps.length} apps`
            onClicked: root.showAll = true
        }
    }
}
