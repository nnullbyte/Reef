import QtQuick
import Quickshell
import Quickshell.Widgets
import qs.theme
import qs.services
import qs.components

// Settings → Look (screens/Settings): the wallpaper card (preview, seed colors from the
// wallpaper, Change wallpaper, Use static color), the Palette (the wallpaper's colors or a
// classic palette), Colorfulness (wallpaper palette only), then Theme, Transparency and
// Home logo in two columns (one when the window is narrow, as with a large zoom).
Column {
    id: root

    spacing: Tokens.settingsGap

    readonly property var look: Config.options.look
    readonly property string wallpaper: Config.wallpaperImage

    // Seed candidates: the wallpaper's main colors, one per hue family (Scheme reads them),
    // or the reference seed without a wallpaper.
    readonly property var seeds: Scheme.seeds.length > 0 ? Scheme.seeds : [Tokens.seed]
    readonly property bool fromWallpaper: look.palette === "wallpaper"

    function useSeed(hex) {
        Config.options.look.palette = "wallpaper";
        Config.options.look.staticColor = hex;
    }

    // The portal's picker (Nautilus), starting where the current one is.
    function chooseWallpaper() {
        const w = Config.wallpaper;
        FilePicker.open({ title: I18n.tr("Choose a wallpaper"), wallpapers: true, folder: w ? w.slice(0, w.lastIndexOf("/")) : "" },
            paths => Config.options.look.wallpaper = paths[0]);
    }
    function chooseLogo() {
        FilePicker.open({ title: I18n.tr("Choose a logo"), images: true }, paths => {
            Config.options.look.homeLogoPath = paths[0];
            Config.options.look.homeLogo = "custom";
        });
    }

    // ── wallpaper ──
    Rectangle {
        width: parent.width
        height: wallpaperRow.implicitHeight + Tokens.settingsCardPadding * 2
        radius: Tokens.radiusXl
        color: Colors.surfaceContainerHigh

        Row {
            id: wallpaperRow
            x: Tokens.settingsCardPadding
            y: Tokens.settingsCardPadding
            width: parent.width - Tokens.settingsCardPadding * 2
            spacing: Tokens.space5

            ShapeImage {
                anchors.verticalCenter: parent.verticalCenter
                width: Tokens.settingsPreviewWidth
                height: Tokens.settingsPreviewHeight
                shape: "squircle"
                source: root.wallpaper !== "" ? WallpaperPreview.url : ""
                color: Colors.surfaceContainerHighest
                icon: "wallpaper"
                iconSize: Tokens.settingsOptionGlyph
                iconColor: Colors.on.surfaceVariant

                // The Island, to scale.
                Rectangle {
                    readonly property real k: parent.width / (Quickshell.screens[0]?.width ?? parent.width)
                    anchors.horizontalCenter: parent.horizontalCenter
                    y: Tokens.space2 * k
                    width: Tokens.islandCollapsedWidth * k
                    height: Tokens.islandCollapsedHeight * k
                    radius: Tokens.pill(height)
                    color: Colors.island
                }
            }

            Column {
                anchors.verticalCenter: parent.verticalCenter
                width: parent.width - Tokens.settingsPreviewWidth - parent.spacing
                spacing: Tokens.space3

                StyledText {
                    style: "settingsSection"
                    text: I18n.tr("Wallpaper")
                }

                Row {
                    spacing: Tokens.space2_5
                    Accessible.role: Accessible.Grouping
                    Accessible.name: I18n.tr("Seed color")

                    Repeater {
                        model: root.seeds
                        Item {
                            id: swatch
                            required property string modelData
                            required property int index
                            readonly property bool chosen: root.fromWallpaper && (root.look.staticColor !== "" ? root.look.staticColor.toLowerCase() === modelData.toLowerCase() : index === 0)
                            width: Tokens.settingsSwatch
                            height: Tokens.settingsSwatch

                            activeFocusOnTab: true
                            Accessible.role: Accessible.RadioButton
                            Accessible.name: I18n.tr("Seed color %1", modelData)
                            Accessible.checked: chosen
                            Keys.onReturnPressed: root.useSeed(modelData)
                            Keys.onSpacePressed: root.useSeed(modelData)

                            // The chosen one: a primary ring outside a gap of the card's color.
                            Rectangle {
                                anchors.centerIn: parent
                                width: parent.width + Tokens.space2_5
                                height: width
                                radius: Tokens.pill(width)
                                color: Colors.primary
                                visible: swatch.chosen || swatch.activeFocus
                            }
                            Rectangle {
                                anchors.centerIn: parent
                                width: parent.width + Tokens.cayPaddingTight
                                height: width
                                radius: Tokens.pill(width)
                                color: Colors.surfaceContainerHigh
                                visible: swatch.chosen || swatch.activeFocus
                            }
                            Rectangle {
                                anchors.fill: parent
                                radius: Tokens.pill(width)
                                color: swatch.modelData
                            }
                            MouseArea {
                                anchors.fill: parent
                                cursorShape: Qt.PointingHandCursor
                                onClicked: root.useSeed(swatch.modelData)
                            }
                        }
                    }
                }

                // Wraps onto a second line when the card is narrow (the window's width, Scale).
                Flow {
                    width: parent.width
                    spacing: Tokens.space2
                    PillButton {
                        height: Tokens.settingsButtonHeight
                        accent: true
                        text: I18n.tr("Change wallpaper")
                        onClicked: root.chooseWallpaper()
                    }
                    // Photos' viewer has Set as wallpaper.
                    PillButton {
                        height: Tokens.settingsButtonHeight
                        neutralColor: Colors.surfaceContainerHighest
                        text: I18n.tr("Choose from Photos")
                        onClicked: Photos.open("")
                    }
                    PillButton {
                        height: Tokens.settingsButtonHeight
                        neutralColor: Colors.surfaceContainerHighest
                        text: root.look.staticColor !== "" || !root.fromWallpaper ? I18n.tr("Use wallpaper colors") : I18n.tr("Use static color")
                        onClicked: {
                            const back = root.look.staticColor !== "" || !root.fromWallpaper;
                            Config.options.look.palette = "wallpaper";
                            Config.options.look.staticColor = back ? "" : root.seeds[0];
                        }
                    }
                }
            }
        }
    }

    // ── palette ──
    Column {
        width: parent.width
        spacing: Tokens.space2

        StyledText {
            style: "settingsSection"
            text: I18n.tr("Palette")
        }
        Flow {
            width: parent.width
            spacing: Tokens.space2
            Accessible.role: Accessible.Grouping
            Accessible.name: I18n.tr("Palette")

            // The wallpaper's colors: its seeds as dots.
            OptionCard {
                width: Tokens.settingsPaletteCard
                text: I18n.tr("Wallpaper")
                selected: root.fromWallpaper
                onClicked: Config.options.look.palette = "wallpaper"
                Row {
                    anchors.centerIn: parent
                    spacing: Tokens.spaceHalf
                    Repeater {
                        model: root.seeds.slice(0, 4)
                        Rectangle {
                            required property string modelData
                            width: Tokens.settingsPaletteDot
                            height: width
                            radius: Tokens.pill(width)
                            color: modelData
                        }
                    }
                }
            }
            Repeater {
                model: Tokens.paletteIds
                OptionCard {
                    id: paletteCard
                    required property string modelData
                    readonly property var colors: Tokens.palettes[modelData][Colors.mode]
                    width: Tokens.settingsPaletteCard
                    text: Tokens.palettes[modelData].name
                    selected: root.look.palette === modelData
                    onClicked: Config.options.look.palette = modelData
                    // The palette's own surface with its accents on it.
                    Rectangle {
                        anchors.centerIn: parent
                        width: dots.implicitWidth + Tokens.space2 * 2
                        height: Tokens.settingsPaletteDot + Tokens.space2 * 2
                        radius: Tokens.pill(height)
                        color: paletteCard.colors.surfaceContainer
                        Row {
                            id: dots
                            anchors.centerIn: parent
                            spacing: Tokens.spaceHalf
                            Repeater {
                                model: [paletteCard.colors.primary, paletteCard.colors.secondary, paletteCard.colors.tertiary, paletteCard.colors.onSurface]
                                Rectangle {
                                    required property string modelData
                                    width: Tokens.settingsPaletteDot
                                    height: width
                                    radius: Tokens.pill(width)
                                    color: modelData
                                }
                            }
                        }
                    }
                }
            }
        }
    }

    Column {
        width: parent.width
        spacing: Tokens.space2
        visible: root.fromWallpaper

        StyledText {
            style: "settingsSection"
            text: I18n.tr("Colorfulness")
        }
        SegmentedButtons {
            width: parent.width
            label: I18n.tr("Colorfulness")
            options: [{ value: "monochrome", label: I18n.tr("Mono") }, { value: "neutral", label: I18n.tr("Neutral") }, { value: "tinted", label: I18n.tr("Tinted") }, { value: "vivid", label: I18n.tr("Vivid") }, { value: "deep", label: I18n.tr("Deep") }]
            current: root.look.colorfulness
            onSelected: v => Config.options.look.colorfulness = v
        }
    }

    // ── choices ──
    Grid {
        id: choices
        width: parent.width
        columns: width >= Tokens.settingsTwoColumnMin ? 2 : 1
        columnSpacing: Tokens.settingsGap
        rowSpacing: Tokens.settingsGap
        readonly property real cell: columns === 2 ? (width - columnSpacing) / 2 : width

        component Choice: Column {
            property string title
            width: choices.cell
            spacing: Tokens.space2
            StyledText {
                style: "settingsSection"
                text: parent.title
            }
        }

        Choice {
            title: I18n.tr("Theme")
            SegmentedButtons {
                width: parent.width
                label: I18n.tr("Theme")
                options: [{ value: "auto", label: I18n.tr("Auto") }, { value: "light", label: I18n.tr("Light") }, { value: "dark", label: I18n.tr("Dark") }]
                current: root.look.theme
                onSelected: v => Config.options.look.theme = v
            }
        }
        Choice {
            title: I18n.tr("Transparency")
            SegmentedButtons {
                width: parent.width
                label: I18n.tr("Transparency")
                options: [{ value: "solid", label: I18n.tr("Solid") }, { value: "frosted", label: I18n.tr("Frosted") }]
                current: root.look.transparency
                onSelected: v => Config.options.look.transparency = v
            }
            // Frosted needs the compositor's blur (Power & performance).
            StyledText {
                width: parent.width
                visible: root.look.transparency === "frosted" && !Performance.blur
                style: "bodySm"
                wrapMode: Text.Wrap
                color: Colors.on.surfaceVariant
                text: I18n.tr("Solid while Blur is off in Power & performance.")
            }
        }
        Choice {
            title: I18n.tr("Moving wallpaper")
            visible: Config.wallpaperMoving
            SegmentedButtons {
                width: parent.width
                label: I18n.tr("Pause the moving wallpaper")
                options: [{ value: "windows", label: I18n.tr("With windows open") }, { value: "fullscreen", label: I18n.tr("In fullscreen") }, { value: "never", label: I18n.tr("Never") }]
                current: Config.options.look.motionPause
                onSelected: v => Config.options.look.motionPause = v
            }
        }
        Choice {
            title: I18n.tr("Shape")
            SegmentedButtons {
                width: parent.width
                label: I18n.tr("Shape")
                options: [{ value: "rounded", label: I18n.tr("Rounded") }, { value: "squared", label: I18n.tr("Squared") }]
                current: root.look.shape
                onSelected: v => Config.options.look.shape = v
            }
        }
        Choice {
            title: I18n.tr("Home logo")
            Row {
                width: parent.width
                spacing: Tokens.space2
                readonly property real cell: (width - spacing * 2) / 3

                OptionCard {
                    width: parent.cell
                    text: I18n.tr("Reef")
                    selected: root.look.homeLogo === "reef"
                    onClicked: Config.options.look.homeLogo = "reef"
                    Logo {
                        anchors.centerIn: parent
                        size: Tokens.settingsOptionGlyph
                        color: Colors.on.surface
                    }
                }
                OptionCard {
                    width: parent.cell
                    text: I18n.tr("Distro logo")
                    icon: OsInfo.logoPath === "" ? "deployed_code" : ""
                    selected: root.look.homeLogo === "distro"
                    onClicked: Config.options.look.homeLogo = "distro"
                    IconImage {
                        anchors.centerIn: parent
                        visible: OsInfo.logoPath !== ""
                        implicitSize: Tokens.settingsOptionGlyph
                        source: OsInfo.logoPath
                    }
                }
                OptionCard {
                    width: parent.cell
                    text: I18n.tr("Custom image")
                    icon: "add_photo_alternate"
                    selected: root.look.homeLogo === "custom"
                    onClicked: root.chooseLogo()
                }
            }
        }
    }

    SettingsSection {
        width: parent.width
        SwitchRow {
            width: parent.width
            text: I18n.tr("Draw the wallpaper")
            description: I18n.tr("Turn off when another program draws it.")
            checked: root.look.drawWallpaper
            onToggled: Config.options.look.drawWallpaper = !root.look.drawWallpaper
        }
        SwitchRow {
            width: parent.width
            text: I18n.tr("Color Hyprland's borders")
            description: I18n.tr("Window borders and shadows follow these colors. Needs Reef's Hyprland config.")
            checked: root.look.themeHyprland
            onToggled: Config.options.look.themeHyprland = !root.look.themeHyprland
        }
    }

    SettingsSection {
        width: parent.width
        title: I18n.tr("Font")
        SegmentedButtons {
            width: parent.width
            label: I18n.tr("Font")
            options: Type.choices
            current: Config.options.look.font
            onSelected: v => Config.options.look.font = v
        }
        TextFieldRow {
            width: parent.width
            visible: Config.options.look.font === "custom"
            text: I18n.tr("Font family")
            placeholder: I18n.tr("Inter")
            value: Config.options.look.fontFamily
            onCommitted: v => Config.options.look.fontFamily = v.trim()
        }
        // A line in the chosen font, so the choice shows before anything else changes.
        StyledText {
            width: parent.width
            wrapMode: Text.Wrap
            style: "bodyLg"
            color: Colors.on.surfaceVariant
            text: I18n.tr("The tide carries pearls past the reef · 0123456789")
        }
    }

    SettingsSection {
        width: parent.width
        title: I18n.tr("Apps")
        SwitchRow {
            width: parent.width
            visible: root.look.transparency === "frosted"
            text: I18n.tr("Frosted apps")
            description: I18n.tr("Windows see-through over the blur too.")
            checked: root.look.frostedApps
            onToggled: Config.options.look.frostedApps = !root.look.frostedApps
        }
        SwitchRow {
            width: parent.width
            text: I18n.tr("Color the terminal")
            description: I18n.tr("kitty's background, text and palette follow these colors.")
            checked: Config.options.appTheme.kitty
            onToggled: Config.options.appTheme.kitty = !Config.options.appTheme.kitty
        }
        SliderRow {
            width: parent.width
            visible: Config.options.appTheme.kitty
            text: I18n.tr("Terminal opacity")
            icon: "opacity"
            from: 30
            to: 100
            stepSize: 2
            value: Math.round(AppTheme.opacity * 100)
            format: v => `${v}%`
            onMoved: v => Config.options.appTheme.kittyOpacity = v / 100
        }
        SwitchRow {
            width: parent.width
            text: I18n.tr("Color GTK apps")
            description: I18n.tr("Light or dark, and accents for apps that start after a change.")
            checked: Config.options.appTheme.gtk
            onToggled: Config.options.appTheme.gtk = !Config.options.appTheme.gtk
        }
        Column {
            width: parent.width
            spacing: Tokens.space2
            StyledText {
                style: "rowLabel"
                text: I18n.tr("Terminal logo")
            }
            SegmentedButtons {
                width: parent.width
                label: I18n.tr("Terminal logo")
                options: [{ value: "reef", label: I18n.tr("Reef") }, { value: "distro", label: OsInfo.name !== "" ? OsInfo.name : I18n.tr("Distro") }]
                current: Config.options.appTheme.fastfetchLogo
                onSelected: v => Config.options.appTheme.fastfetchLogo = v
            }
        }
        SwitchRow {
            width: parent.width
            text: I18n.tr("Tint app icons")
            description: I18n.tr("Drawn only in these colors: the dock, search, the switcher, the overview and the apps widget.")
            checked: Config.options.look.tintIcons
            onToggled: Config.options.look.tintIcons = !Config.options.look.tintIcons
        }
    }

    // Right-click menus everywhere (SURFACES.md → Context menus).
    SettingsSection {
        width: parent.width
        title: I18n.tr("Menus")
        SwitchRow {
            width: parent.width
            text: I18n.tr("Icons in menus")
            checked: Config.options.menus.icons
            onToggled: Config.options.menus.icons = !checked
        }
        SwitchRow {
            width: parent.width
            text: I18n.tr("Compact menus")
            checked: Config.options.menus.compact
            onToggled: Config.options.menus.compact = !checked
        }
    }
}
