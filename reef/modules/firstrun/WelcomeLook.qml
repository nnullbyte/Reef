import QtQuick
import Qt.labs.folderlistmodel
import Quickshell.Widgets
import qs.theme
import qs.services
import qs.components

// Welcome → Your look: a wallpaper (Reef's own, the pictures in the wallpaper's folder, or
// Your own through the file picker), the colors (from the wallpaper, or one of its colors as
// a static seed, as Settings → Look) and Dark or Light. Everything applies at once.
Column {
    id: root
    spacing: Tokens.space2

    readonly property var look: Config.options.look
    readonly property string folder: {
        const set = look.wallpaperFolder;
        if (set)
            return set;
        const w = Config.wallpaper;
        return w.slice(0, w.lastIndexOf("/"));
    }

    StyledText {
        style: "headlineSm"
        text: I18n.tr("Your look")
        Accessible.role: Accessible.Heading
    }
    StyledText {
        width: parent.width
        wrapMode: Text.Wrap
        style: "bodyLg"
        color: Colors.on.surfaceVariant
        text: I18n.tr("Pick a wallpaper. Reef takes its colors from it, or from one you choose.")
    }

    Label { text: I18n.tr("Wallpaper") }
    FolderListModel {
        id: pictures
        folder: "file://" + root.folder
        nameFilters: ["*.png", "*.jpg", "*.jpeg", "*.webp"]
        showDirs: false
        sortField: FolderListModel.Time
    }
    Row {
        spacing: Tokens.space4
        Repeater {
            // Reef's own first, then up to two from the folder.
            model: {
                const list = [Config.defaultWallpaper];
                for (let i = 0; i < pictures.count && list.length < 3; i++) {
                    const p = pictures.get(i, "filePath");
                    if (p !== Config.defaultWallpaper)
                        list.push(p);
                }
                if (Config.wallpaper !== "" && !list.includes(Config.wallpaper) && !Config.wallpaperMoving)
                    list[list.length - 1] = Config.wallpaper;
                return list;
            }
            Item {
                id: thumb
                required property string modelData
                readonly property bool chosen: Config.wallpaper === modelData
                width: Tokens.welcomeThumbWidth
                height: Tokens.welcomeThumbHeight
                activeFocusOnTab: true
                Accessible.role: Accessible.RadioButton
                Accessible.name: I18n.tr("Wallpaper %1", modelData.slice(modelData.lastIndexOf("/") + 1))
                Accessible.checked: chosen
                Keys.onReturnPressed: Config.options.look.wallpaper = modelData
                Keys.onSpacePressed: Config.options.look.wallpaper = modelData
                Rectangle {
                    anchors.fill: parent
                    anchors.margins: -Tokens.coachRingGap - Tokens.coachRing
                    radius: Tokens.radiusLg + Tokens.coachRingGap + Tokens.coachRing
                    color: "transparent"
                    border.width: Tokens.coachRing
                    border.color: Colors.primary
                    visible: thumb.chosen || thumb.activeFocus
                }
                ClippingRectangle {
                    anchors.fill: parent
                    radius: Tokens.radiusLg
                    color: Colors.surfaceContainer
                    Image {
                        anchors.fill: parent
                        fillMode: Image.PreserveAspectCrop
                        asynchronous: true
                        source: "file://" + thumb.modelData
                        sourceSize: Qt.size(Tokens.welcomeThumbWidth * 2, Tokens.welcomeThumbHeight * 2)
                    }
                }
                MouseArea {
                    anchors.fill: parent
                    cursorShape: Qt.PointingHandCursor
                    onClicked: Config.options.look.wallpaper = thumb.modelData
                }
            }
        }
        // Your own: the file picker.
        Rectangle {
            width: Tokens.welcomeThumbWidth
            height: Tokens.welcomeThumbHeight
            radius: Tokens.radiusLg
            color: own.containsMouse || activeFocus ? Colors.surfaceContainerHigh : Colors.surfaceContainer
            activeFocusOnTab: true
            Accessible.role: Accessible.Button
            Accessible.name: I18n.tr("Choose your own wallpaper")
            Keys.onReturnPressed: root.chooseOwn()
            Keys.onSpacePressed: root.chooseOwn()
            Column {
                anchors.centerIn: parent
                spacing: Tokens.space1
                Icon {
                    anchors.horizontalCenter: parent.horizontalCenter
                    name: "add_photo_alternate"
                    size: Tokens.iconLg
                    color: Colors.on.surfaceVariant
                }
                StyledText {
                    anchors.horizontalCenter: parent.horizontalCenter
                    style: "labelLg"
                    color: Colors.on.surfaceVariant
                    text: I18n.tr("Your own")
                }
            }
            MouseArea {
                id: own
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: root.chooseOwn()
            }
        }
    }
    function chooseOwn() {
        FilePicker.open({ title: I18n.tr("Choose a wallpaper"), wallpapers: true, folder: root.folder }, paths => Config.options.look.wallpaper = paths[0]);
    }

    Label { text: I18n.tr("Colors") }
    Item {
        width: parent.width
        height: Tokens.settingsSwatch + Tokens.space2_5
        Row {
            anchors.verticalCenter: parent.verticalCenter
            x: Tokens.space2
            spacing: Tokens.space4
            // From the wallpaper (the scheme's own colors), then its colors one by one.
            Repeater {
                model: [""].concat(Scheme.seeds.slice(0, 5))
                Item {
                    id: swatch
                    required property string modelData
                    required property int index
                    readonly property bool chosen: root.look.palette === "wallpaper" && root.look.staticColor.toLowerCase() === modelData.toLowerCase()
                    anchors.verticalCenter: parent.verticalCenter
                    width: Tokens.settingsSwatch
                    height: width
                    activeFocusOnTab: true
                    Accessible.role: Accessible.RadioButton
                    Accessible.name: modelData === "" ? I18n.tr("Colors from the wallpaper") : I18n.tr("Seed color %1", modelData)
                    Accessible.checked: chosen
                    function pick() {
                        Config.options.look.palette = "wallpaper";
                        Config.options.look.staticColor = modelData;
                    }
                    Keys.onReturnPressed: pick()
                    Keys.onSpacePressed: pick()
                    Rectangle {
                        anchors.centerIn: parent
                        width: parent.width + Tokens.space2_5
                        height: width
                        radius: Tokens.pill(width)
                        color: "transparent"
                        border.width: Tokens.coachRing
                        border.color: Colors.on.surface
                        visible: swatch.chosen || swatch.activeFocus
                    }
                    Rectangle {
                        anchors.fill: parent
                        radius: Tokens.pill(width)
                        color: swatch.modelData === "" ? Colors.primary : swatch.modelData
                        Icon {
                            anchors.centerIn: parent
                            visible: swatch.modelData === ""
                            name: "wallpaper"
                            size: Tokens.iconMd
                            color: Colors.on.primary
                        }
                    }
                    MouseArea {
                        anchors.fill: parent
                        cursorShape: Qt.PointingHandCursor
                        onClicked: swatch.pick()
                    }
                }
            }
        }
        SegmentedButtons {
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            width: Tokens.welcomeThumbWidth * 1.4
            label: I18n.tr("Theme")
            options: [{ value: "dark", label: I18n.tr("Dark") }, { value: "light", label: I18n.tr("Light") }]
            current: root.look.theme === "light" ? "light" : "dark"
            onSelected: v => Config.options.look.theme = v
        }
    }

    component Label: StyledText {
        topPadding: Tokens.space4
        style: "labelLg"
        color: Colors.on.surfaceVariant
    }
}
