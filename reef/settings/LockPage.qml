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
                        text: I18n.tr("Locked")
                    }
                    SegmentedButtons {
                        width: parent.width
                        label: I18n.tr("Locked face")
                        options: [{ value: "clock", label: I18n.tr("Clock") }, { value: "pearl", label: I18n.tr("Pearl") }]
                        current: root.clockFace ? "clock" : "pearl"
                        onSelected: v => Config.options.lock.face = v
                    }
                }
                Column {
                    width: parent.width
                    spacing: Tokens.space2
                    StyledText {
                        style: "rowLabel"
                        text: I18n.tr("Password")
                    }
                    SegmentedButtons {
                        width: parent.width
                        label: I18n.tr("Password style")
                        options: [{ value: "minimal", label: I18n.tr("Minimal") }, { value: "windowed", label: I18n.tr("Windowed") }]
                        current: root.lock.password
                        onSelected: v => Config.options.lock.password = v
                    }
                }
                PillButton {
                    accent: true
                    text: I18n.tr("Preview lock screen")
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
            text: I18n.tr("Clock style")
        }
        SegmentedButtons {
            width: parent.width
            label: I18n.tr("Clock style")
            options: [
                { value: "pixel", label: I18n.tr("Pixel") },
                { value: "inflate", label: I18n.tr("Inflate") },
                { value: "metro", label: I18n.tr("Metro") },
                { value: "overlap", label: I18n.tr("Overlap") },
                { value: "thin", label: I18n.tr("Thin") },
                { value: "line", label: I18n.tr("Line") }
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
            text: I18n.tr("Clock color")
        }
        SegmentedButtons {
            width: parent.width
            label: I18n.tr("Clock color")
            options: [{ value: "primary", label: I18n.tr("Primary") }, { value: "secondary", label: I18n.tr("Secondary") }, { value: "tertiary", label: I18n.tr("Tertiary") }, { value: "neutral", label: I18n.tr("Neutral") }]
            current: root.lock.clock.color
            onSelected: v => Config.options.lock.clock.color = v
        }
    }
    SettingsSection {
        visible: root.clockFace
        width: parent.width
        SwitchRow {
            width: parent.width
            text: I18n.tr("Date")
            description: I18n.tr("Above the time.")
            checked: root.lock.clock.date
            onToggled: Config.options.lock.clock.date = !root.lock.clock.date
        }
        SwitchRow {
            width: parent.width
            text: I18n.tr("Show the current activity")
            description: I18n.tr("Music, a timer or a stopwatch, in a pill below the clock.")
            checked: root.lock.activity
            onToggled: Config.options.lock.activity = !root.lock.activity
        }
    }

    // ── the Pearl ──
    SettingsSection {
        visible: !root.clockFace
        width: parent.width
        title: I18n.tr("Pearl")
        SwitchRow {
            width: parent.width
            text: I18n.tr("Show the current activity")
            description: I18n.tr("Music plays as a small player.")
            checked: root.lock.activity
            onToggled: Config.options.lock.activity = !root.lock.activity
        }
        SwitchRow {
            width: parent.width
            text: I18n.tr("Date")
            checked: root.pearl.date
            onToggled: Config.options.lock.pearl.date = !root.pearl.date
        }
        SwitchRow {
            width: parent.width
            text: I18n.tr("Hop on the minute")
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
            text: I18n.tr("Face")
        }
        SegmentedButtons {
            width: parent.width
            label: I18n.tr("Pearl face")
            options: [{ value: "digital", label: I18n.tr("Clock") }, { value: "analog", label: I18n.tr("Analog") }, { value: "stats", label: I18n.tr("System") }]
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
            text: I18n.tr("Color")
        }
        SegmentedButtons {
            width: parent.width
            label: I18n.tr("Pearl color")
            options: [{ value: "island", label: I18n.tr("Black") }, { value: "primary", label: I18n.tr("Primary") }, { value: "secondary", label: I18n.tr("Secondary") }, { value: "tertiary", label: I18n.tr("Tertiary") }]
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
            text: I18n.tr("Shape")
        }
        Flow {
            width: parent.width
            spacing: Tokens.space2
            Accessible.role: Accessible.Grouping
            Accessible.name: I18n.tr("Pearl shape")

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
            text: I18n.tr("Below the Pearl")
        }
        SegmentedButtons {
            width: parent.width
            label: I18n.tr("Below the Pearl")
            options: [
                { value: "none", label: I18n.tr("Nothing") },
                { value: "date", label: I18n.tr("Date") },
                { value: "greeting", label: I18n.tr("Greeting") },
                { value: "weather", label: I18n.tr("Weather") },
                { value: "battery", label: I18n.tr("Battery") },
                { value: "text", label: I18n.tr("Text") }
            ]
            current: root.pearl.companion
            onSelected: v => Config.options.lock.pearl.companion = v
        }
        TextFieldRow {
            visible: root.pearl.companion === "text"
            width: parent.width
            text: I18n.tr("Text")
            placeholder: I18n.tr("Below the Pearl")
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
            text: I18n.tr("Windows")
        }
        LockWindowsEditor {
            width: parent.width
        }
    }

    SettingsSection {
        width: parent.width
        title: I18n.tr("Lock screen")
        Column {
            width: parent.width
            spacing: Tokens.space2
            StyledText {
                style: "rowLabel"
                text: I18n.tr("Background")
            }
            SegmentedButtons {
                width: parent.width
                label: I18n.tr("Background")
                options: [{ value: "blur", label: I18n.tr("Blurred desktop") }, { value: "wallpaper", label: I18n.tr("Wallpaper") }]
                current: root.lock.background
                onSelected: v => Config.options.lock.background = v
            }
        }
        SwitchRow {
            width: parent.width
            text: I18n.tr("You")
            description: I18n.tr("Your picture, name and keyboard layout beside the password (minimal).")
            checked: root.lock.user
            onToggled: Config.options.lock.user = !root.lock.user
        }
        SwitchRow {
            width: parent.width
            text: I18n.tr("Weather and battery")
            description: I18n.tr("Bottom left, while locked.")
            checked: root.lock.status
            onToggled: Config.options.lock.status = !root.lock.status
        }
        SwitchRow {
            width: parent.width
            text: I18n.tr("Show what notifications say")
            description: I18n.tr("Off: the Notifications widget shows only which app sent each.")
            checked: root.lock.notificationContent
            onToggled: Config.options.lock.notificationContent = !root.lock.notificationContent
        }
        SwitchRow {
            width: parent.width
            text: I18n.tr("Power buttons")
            description: I18n.tr("Sleep, Power off and Restart.")
            checked: root.lock.powerButtons
            onToggled: Config.options.lock.powerButtons = !root.lock.powerButtons
        }
    }

    // ── the login screen (SDDM) ──
    SettingsSection {
        width: parent.width
        title: I18n.tr("Login screen")
        Column {
            width: parent.width
            spacing: Tokens.space2
            StyledText {
                style: "rowLabel"
                text: I18n.tr("Look")
            }
            SegmentedButtons {
                width: parent.width
                label: I18n.tr("Login screen look")
                options: [{ value: "lock", label: I18n.tr("Same as the lock screen") }, { value: "own", label: I18n.tr("Its own") }]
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
                text: I18n.tr("Locked")
            }
            SegmentedButtons {
                width: parent.width
                label: I18n.tr("Login screen face")
                options: [{ value: "clock", label: I18n.tr("Clock") }, { value: "pearl", label: I18n.tr("Pearl") }]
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
                text: I18n.tr("Password")
            }
            SegmentedButtons {
                width: parent.width
                label: I18n.tr("Login screen password style")
                options: [{ value: "minimal", label: I18n.tr("Minimal") }, { value: "windowed", label: I18n.tr("Windowed") }]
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
                    text: root.greeter.wallpaper !== "" ? I18n.tr("Its own wallpaper") : I18n.tr("The desktop's wallpaper")
                }
                Row {
                    spacing: Tokens.space2
                    PillButton {
                        neutralColor: Colors.surfaceContainerHighest
                        text: I18n.tr("Choose wallpaper")
                        onClicked: {
                            const w = root.greeter.wallpaper || Config.wallpaperImage;
                            FilePicker.open({ title: I18n.tr("Choose the login screen's wallpaper"), images: true, folder: w ? w.slice(0, w.lastIndexOf("/")) : "" },
                                paths => Config.options.greeter.wallpaper = paths[0]);
                        }
                    }
                    PillButton {
                        visible: root.greeter.wallpaper !== ""
                        neutralColor: Colors.surfaceContainerHighest
                        text: I18n.tr("Use the desktop's")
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
            text: I18n.tr("SDDM isn't showing Reef's login screen yet: reef install sets it up.")
        }
    }

    SettingsSection {
        width: parent.width
        title: I18n.tr("Locking")
        SwitchRow {
            width: parent.width
            text: I18n.tr("Lock when the lid closes")
            checked: root.lock.onLidClose
            onToggled: Config.options.lock.onLidClose = !root.lock.onLidClose
        }
        SwitchRow {
            width: parent.width
            text: I18n.tr("Lock before sleep")
            checked: Config.options.session.lockBeforeSleep
            onToggled: Config.options.session.lockBeforeSleep = !checked
        }
    }
}
