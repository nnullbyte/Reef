import QtQuick
import qs.theme
import qs.services
import qs.components
import qs.modules.lock

// Settings → Lock screen (lock.*): a live preview of the locked stage with its two choices
// (the face: clock or Pearl; the password: minimal or windowed), then what the chosen face
// and password show (windowed: the windows themselves, edited in place, LockWindowsEditor), what else the lock screen shows, and when it locks. Your picture and
// name are on the You page. Last, the login screen (SDDM), which mirrors the lock screen
// or picks its own face, password style and wallpaper (services/GreeterExport).
Column {
    id: root

    spacing: Tokens.settingsGap

    readonly property var lock: Config.options.lock
    readonly property var pearl: Config.options.lock.pearl
    readonly property var greeter: Config.options.greeter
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
                source: WallpaperPreview.url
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

    // What sits under the Pearl while locked (PearlCompanion).
    Column {
        visible: !root.clockFace
        width: parent.width
        spacing: Tokens.space2
        StyledText {
            style: "settingsSection"
            text: "Below the Pearl"
        }
        SegmentedButtons {
            width: parent.width
            label: "Below the Pearl"
            options: [
                { value: "none", label: "Nothing" },
                { value: "date", label: "Date" },
                { value: "greeting", label: "Greeting" },
                { value: "weather", label: "Weather" },
                { value: "battery", label: "Battery" },
                { value: "text", label: "Text" }
            ]
            current: root.pearl.companion
            onSelected: v => Config.options.lock.pearl.companion = v
        }
        TextFieldRow {
            visible: root.pearl.companion === "text"
            width: parent.width
            text: "Text"
            placeholder: "Below the Pearl"
            value: root.pearl.companionText
            onCommitted: v => Config.options.lock.pearl.companionText = v
        }
    }

    // ── the windowed password, edited in place: your window's alignment, the side windows ──
    Column {
        visible: root.lock.password === "windowed"
        width: parent.width
        spacing: Tokens.space2
        StyledText {
            style: "settingsSection"
            text: "Windows"
        }
        LockWindowsEditor {
            width: parent.width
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

    // ── the login screen (SDDM) ──
    SettingsSection {
        width: parent.width
        title: "Login screen"
        Column {
            width: parent.width
            spacing: Tokens.space2
            StyledText {
                style: "rowLabel"
                text: "Look"
            }
            SegmentedButtons {
                width: parent.width
                label: "Login screen look"
                options: [{ value: "lock", label: "Same as the lock screen" }, { value: "own", label: "Its own" }]
                current: root.greeter.look
                onSelected: v => Config.options.greeter.look = v
            }
        }
        Column {
            visible: root.greeter.look === "own"
            width: parent.width
            spacing: Tokens.space2
            StyledText {
                style: "rowLabel"
                text: "Locked"
            }
            SegmentedButtons {
                width: parent.width
                label: "Login screen face"
                options: [{ value: "clock", label: "Clock" }, { value: "pearl", label: "Pearl" }]
                current: root.greeter.face
                onSelected: v => Config.options.greeter.face = v
            }
        }
        Column {
            visible: root.greeter.look === "own"
            width: parent.width
            spacing: Tokens.space2
            StyledText {
                style: "rowLabel"
                text: "Password"
            }
            SegmentedButtons {
                width: parent.width
                label: "Login screen password style"
                options: [{ value: "minimal", label: "Minimal" }, { value: "windowed", label: "Windowed" }]
                current: root.greeter.password
                onSelected: v => Config.options.greeter.password = v
            }
        }
        Row {
            visible: root.greeter.look === "own"
            width: parent.width
            spacing: Tokens.space4
            ShapeImage {
                anchors.verticalCenter: parent.verticalCenter
                width: Tokens.settingsOptionGlyph * 2
                height: Tokens.settingsOptionGlyph * 2
                shape: "squircle"
                readonly property string path: root.greeter.wallpaper !== "" ? root.greeter.wallpaper : Config.wallpaperImage
                source: visible && path !== "" ? "file://" + path : ""
                icon: "wallpaper"
                color: Colors.surfaceContainerHighest
            }
            Column {
                anchors.verticalCenter: parent.verticalCenter
                spacing: Tokens.space2
                StyledText {
                    style: "rowLabel"
                    text: root.greeter.wallpaper !== "" ? "Its own wallpaper" : "The desktop's wallpaper"
                }
                Row {
                    spacing: Tokens.space2
                    PillButton {
                        neutralColor: Colors.surfaceContainerHighest
                        text: "Choose wallpaper"
                        onClicked: {
                            const w = root.greeter.wallpaper || Config.wallpaperImage;
                            FilePicker.open({ title: "Choose the login screen's wallpaper", images: true, folder: w ? w.slice(0, w.lastIndexOf("/")) : "" },
                                paths => Config.options.greeter.wallpaper = paths[0]);
                        }
                    }
                    PillButton {
                        visible: root.greeter.wallpaper !== ""
                        neutralColor: Colors.surfaceContainerHighest
                        text: "Use the desktop's"
                        onClicked: Config.options.greeter.wallpaper = ""
                    }
                }
            }
        }
        StyledText {
            visible: !GreeterExport.ready
            width: parent.width
            wrapMode: Text.Wrap
            style: "bodyMd"
            color: Colors.on.surfaceVariant
            text: "SDDM isn't showing Reef's login screen yet: reef install sets it up."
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
}
