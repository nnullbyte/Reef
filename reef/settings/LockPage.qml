import QtQuick
import qs.theme
import qs.services
import qs.components
import qs.modules.lock

// Settings → Lock screen (lock.*): a live preview of the locked stage with its two choices
// (the face: clock or Pearl; the password: minimal or windowed), then what the chosen face
// and password show, what else the lock screen shows, and when it locks. Your picture and
// name are on the You page.
Column {
    id: root

    spacing: Tokens.settingsGap

    readonly property var lock: Config.options.lock
    readonly property var pearl: Config.options.lock.pearl
    readonly property bool clockFace: lock.face !== "pearl"
    readonly property real previewSize: Tokens.settingsPearlPreview + (Tokens.pearlRingGap + Tokens.pearlRingWidth + Tokens.space2) * 2

    // ── the locked stage, live, and the two choices ──
    Rectangle {
        width: parent.width
        height: topRow.implicitHeight + Tokens.settingsCardPadding * 2
        radius: Tokens.radiusXl
        color: Colors.surfaceContainerHigh

        Row {
            id: topRow
            x: Tokens.settingsCardPadding
            y: Tokens.settingsCardPadding
            width: parent.width - Tokens.settingsCardPadding * 2
            spacing: Tokens.space5

            // On the wallpaper, as on the lock screen (with room for the Pearl's ring).
            ShapeImage {
                anchors.verticalCenter: parent.verticalCenter
                width: root.previewSize
                height: width
                shape: "squircle"
                source: Config.options.look.wallpaper !== "" ? "file://" + Config.options.look.wallpaper : ""
                color: Colors.surfaceContainerHighest
                clip: true
                Pearl {
                    anchors.centerIn: parent
                    visible: !root.clockFace
                    width: Tokens.settingsPearlPreview
                    height: Tokens.settingsPearlPreview
                    activity: root.lock.activity
                }
                // The lock screen's own clock, shrunk to fit.
                Loader {
                    anchors.centerIn: parent
                    active: root.clockFace
                    sourceComponent: LockClock {
                        style: root.lock.clock.style
                        tone: root.lock.clock.color
                        date: root.lock.clock.date
                        width: implicitWidth
                        height: implicitHeight
                        scale: Math.min(1, (root.previewSize - Tokens.space6 * 2) / Math.max(1, Math.max(implicitWidth, implicitHeight)))
                    }
                }
            }

            Column {
                anchors.verticalCenter: parent.verticalCenter
                width: parent.width - root.previewSize - parent.spacing
                spacing: Tokens.settingsCardGap

                Column {
                    width: parent.width
                    spacing: Tokens.space2
                    StyledText {
                        style: "rowLabel"
                        text: "Locked"
                    }
                    SegmentedButtons {
                        width: parent.width
                        label: "Locked face"
                        options: [{ value: "clock", label: "Clock" }, { value: "pearl", label: "Pearl" }]
                        current: root.clockFace ? "clock" : "pearl"
                        onSelected: v => Config.options.lock.face = v
                    }
                }
                Column {
                    width: parent.width
                    spacing: Tokens.space2
                    StyledText {
                        style: "rowLabel"
                        text: "Password"
                    }
                    SegmentedButtons {
                        width: parent.width
                        label: "Password style"
                        options: [{ value: "minimal", label: "Minimal" }, { value: "windowed", label: "Windowed" }]
                        current: root.lock.password
                        onSelected: v => Config.options.lock.password = v
                    }
                }
                PillButton {
                    accent: true
                    text: "Preview lock screen"
                    onClicked: Lock.showPreview(true)
                }
            }
        }
    }

    // ── the clock ──
    Column {
        visible: root.clockFace
        width: parent.width
        spacing: Tokens.space2
        StyledText {
            style: "settingsSection"
            text: "Clock style"
        }
        SegmentedButtons {
            width: parent.width
            label: "Clock style"
            options: [
                { value: "pixel", label: "Pixel" },
                { value: "inflate", label: "Inflate" },
                { value: "metro", label: "Metro" },
                { value: "overlap", label: "Overlap" },
                { value: "thin", label: "Thin" },
                { value: "line", label: "Line" }
            ]
            current: root.lock.clock.style
            onSelected: v => Config.options.lock.clock.style = v
        }
    }
    Column {
        visible: root.clockFace
        width: parent.width
        spacing: Tokens.space2
        StyledText {
            style: "settingsSection"
            text: "Clock color"
        }
        SegmentedButtons {
            width: parent.width
            label: "Clock color"
            options: [{ value: "primary", label: "Primary" }, { value: "secondary", label: "Secondary" }, { value: "tertiary", label: "Tertiary" }, { value: "neutral", label: "Neutral" }]
            current: root.lock.clock.color
            onSelected: v => Config.options.lock.clock.color = v
        }
    }
    SettingsSection {
        visible: root.clockFace
        width: parent.width
        SwitchRow {
            width: parent.width
            text: "Date"
            description: "Above the time."
            checked: root.lock.clock.date
            onToggled: Config.options.lock.clock.date = !root.lock.clock.date
        }
        SwitchRow {
            width: parent.width
            text: "Show the current activity"
            description: "Music, a timer or a stopwatch, in a pill below the clock."
            checked: root.lock.activity
            onToggled: Config.options.lock.activity = !root.lock.activity
        }
    }

    // ── the Pearl ──
    SettingsSection {
        visible: !root.clockFace
        width: parent.width
        title: "Pearl"
        SwitchRow {
            width: parent.width
            text: "Show the current activity"
            description: "Music plays as a small player."
            checked: root.lock.activity
            onToggled: Config.options.lock.activity = !root.lock.activity
        }
        SwitchRow {
            width: parent.width
            text: "Date"
            checked: root.pearl.date
            onToggled: Config.options.lock.pearl.date = !root.pearl.date
        }
        SwitchRow {
            width: parent.width
            text: "Hop on the minute"
            checked: root.pearl.hop
            onToggled: Config.options.lock.pearl.hop = !root.pearl.hop
        }
    }
    Column {
        visible: !root.clockFace
        width: parent.width
        spacing: Tokens.space2
        StyledText {
            style: "settingsSection"
            text: "Face"
        }
        SegmentedButtons {
            width: parent.width
            label: "Pearl face"
            options: [{ value: "digital", label: "Clock" }, { value: "analog", label: "Analog" }, { value: "stats", label: "System" }]
            current: root.pearl.face
            onSelected: v => Config.options.lock.pearl.face = v
        }
    }
    Column {
        visible: !root.clockFace
        width: parent.width
        spacing: Tokens.space2
        StyledText {
            style: "settingsSection"
            text: "Color"
        }
        SegmentedButtons {
            width: parent.width
            label: "Pearl color"
            options: [{ value: "island", label: "Black" }, { value: "primary", label: "Primary" }, { value: "secondary", label: "Secondary" }, { value: "tertiary", label: "Tertiary" }]
            current: root.pearl.color
            onSelected: v => Config.options.lock.pearl.color = v
        }
    }
    Column {
        visible: !root.clockFace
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
            Accessible.name: "Pearl shape"

            Repeater {
                model: Shapes.choices
                OptionCard {
                    id: shapeCard
                    required property var modelData
                    width: Tokens.settingsPaletteCard
                    text: modelData.label
                    selected: root.pearl.shape === modelData.value
                    onClicked: Config.options.lock.pearl.shape = modelData.value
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

    // ── the windowed password's side windows ──
    Column {
        visible: root.lock.password === "windowed"
        width: parent.width
        spacing: Tokens.space2
        StyledText {
            style: "settingsSection"
            text: "Side windows"
        }
        Row {
            width: parent.width
            spacing: Tokens.settingsGap
            WindowList {
                width: (parent.width - parent.spacing) / 2
                side: "left"
                title: "Left"
            }
            WindowList {
                width: (parent.width - parent.spacing) / 2
                side: "right"
                title: "Right"
            }
        }
    }

    SettingsSection {
        width: parent.width
        title: "Lock screen"
        Column {
            width: parent.width
            spacing: Tokens.space2
            StyledText {
                style: "rowLabel"
                text: "Background"
            }
            SegmentedButtons {
                width: parent.width
                label: "Background"
                options: [{ value: "blur", label: "Blurred desktop" }, { value: "wallpaper", label: "Wallpaper" }]
                current: root.lock.background
                onSelected: v => Config.options.lock.background = v
            }
        }
        SwitchRow {
            width: parent.width
            text: "You"
            description: "Your picture, name and keyboard layout beside the password (minimal)."
            checked: root.lock.user
            onToggled: Config.options.lock.user = !root.lock.user
        }
        SwitchRow {
            width: parent.width
            text: "Weather and battery"
            description: "Bottom left, while locked."
            checked: root.lock.status
            onToggled: Config.options.lock.status = !root.lock.status
        }
        SwitchRow {
            width: parent.width
            text: "Show what notifications say"
            description: "Off: the Notifications widget shows only which app sent each."
            checked: root.lock.notificationContent
            onToggled: Config.options.lock.notificationContent = !root.lock.notificationContent
        }
        SwitchRow {
            width: parent.width
            text: "Power buttons"
            description: "Sleep, Power off and Restart."
            checked: root.lock.powerButtons
            onToggled: Config.options.lock.powerButtons = !root.lock.powerButtons
        }
    }

    SettingsSection {
        width: parent.width
        title: "Locking"
        SwitchRow {
            width: parent.width
            text: "Lock when the lid closes"
            checked: root.lock.onLidClose
            onToggled: Config.options.lock.onLidClose = !root.lock.onLidClose
        }
        SwitchRow {
            width: parent.width
            text: "Lock before sleep"
            checked: Config.options.session.lockBeforeSleep
            onToggled: Config.options.session.lockBeforeSleep = !checked
        }
    }

    // One side window's widgets, in order: each with its size (the ones it allows), move up,
    // down or to the other window, and remove (a photo also picks its picture); below, chips
    // that add each kind. A note says when some don't fit the window's rows.
    component WindowList: Rectangle {
        id: list
        property string side: "left"
        property string title: ""
        readonly property string other: side === "left" ? "right" : "left"
        readonly property var entries: LockWidgets.entries(side)
        readonly property int dropped: LockWidgets.pack(entries).dropped

        function edit(fn) {
            const e = entries.map(x => Object.assign({}, x));
            fn(e);
            LockWidgets.save(side, e);
        }

        height: listColumn.implicitHeight + Tokens.settingsCardPadding * 2
        radius: Tokens.radiusXl
        color: Colors.surfaceContainerHigh
        Accessible.role: Accessible.Grouping
        Accessible.name: title + " window"

        Column {
            id: listColumn
            x: Tokens.settingsCardPadding
            y: Tokens.settingsCardPadding
            width: parent.width - Tokens.settingsCardPadding * 2
            spacing: Tokens.space3

            StyledText {
                style: "rowLabel"
                text: list.title
            }
            StyledText {
                visible: list.entries.length === 0
                style: "bodyMd"
                color: Colors.on.surfaceVariant
                text: "Empty: this window is hidden"
            }
            StyledText {
                visible: list.dropped > 0
                width: parent.width
                wrapMode: Text.Wrap
                style: "bodyMd"
                color: Colors.error
                text: list.dropped === 1 ? "One widget doesn't fit; make some smaller." : list.dropped + " widgets don't fit; make some smaller."
            }
            Repeater {
                model: list.entries
                Column {
                    id: entry
                    required property var modelData
                    required property int index
                    readonly property string label: LockWidgets.labels[modelData.kind] ?? modelData.kind
                    width: listColumn.width
                    spacing: Tokens.space2

                    Item {
                        width: parent.width
                        height: Tokens.listRowHeight
                        ListRow {
                            width: parent.width - buttons.width - Tokens.space2
                            icon: LockWidgets.icons[entry.modelData.kind] ?? "widgets"
                            title: entry.label
                        }
                        Row {
                            id: buttons
                            anchors.right: parent.right
                            anchors.verticalCenter: parent.verticalCenter
                            spacing: Tokens.spaceHalf
                            CayButton {
                                icon: "arrow_upward"
                                label: "Move " + entry.label + " up"
                                filled: false
                                opacity: entry.index > 0 ? 1 : Tokens.disabledOpacity
                                enabled: entry.index > 0
                                onClicked: list.edit(e => [e[entry.index - 1], e[entry.index]] = [e[entry.index], e[entry.index - 1]])
                            }
                            CayButton {
                                icon: "arrow_downward"
                                label: "Move " + entry.label + " down"
                                filled: false
                                opacity: entry.index < list.entries.length - 1 ? 1 : Tokens.disabledOpacity
                                enabled: entry.index < list.entries.length - 1
                                onClicked: list.edit(e => [e[entry.index + 1], e[entry.index]] = [e[entry.index], e[entry.index + 1]])
                            }
                            CayButton {
                                icon: list.side === "left" ? "arrow_forward" : "arrow_back"
                                label: "Move " + entry.label + " to the " + list.other + " window"
                                filled: false
                                onClicked: {
                                    const moved = entry.modelData;
                                    list.edit(e => e.splice(entry.index, 1));
                                    LockWidgets.save(list.other, LockWidgets.entries(list.other).concat([moved]));
                                }
                            }
                            CayButton {
                                icon: "close"
                                label: "Remove " + entry.label
                                filled: false
                                onClicked: list.edit(e => e.splice(entry.index, 1))
                            }
                        }
                    }
                    SegmentedButtons {
                        visible: (LockWidgets.allowed[entry.modelData.kind] ?? []).length > 1
                        width: parent.width
                        label: entry.label + " size"
                        options: (LockWidgets.allowed[entry.modelData.kind] ?? []).slice()
                            .sort((a, b) => LockWidgets.sizes.indexOf(a) - LockWidgets.sizes.indexOf(b))
                            .map(v => ({ value: v, label: LockWidgets.sizeLabels[v] }))
                        current: entry.modelData.size
                        onSelected: v => list.edit(e => e[entry.index].size = v)
                    }
                    PillButton {
                        visible: entry.modelData.kind === "photo"
                        text: entry.modelData.options?.path ? "Change picture" : "Choose picture"
                        onClicked: FilePicker.open({ title: "Choose a picture", images: true },
                            paths => list.edit(e => e[entry.index].options = Object.assign({}, e[entry.index].options, { path: paths[0] })))
                    }
                }
            }
            Flow {
                width: parent.width
                spacing: Tokens.space2
                topPadding: Tokens.space1
                Repeater {
                    model: LockWidgets.kinds
                    Chip {
                        required property string modelData
                        text: "+ " + (LockWidgets.labels[modelData] ?? modelData)
                        onClicked: list.edit(e => e.push({ kind: modelData }))
                    }
                }
            }
        }
    }
}
