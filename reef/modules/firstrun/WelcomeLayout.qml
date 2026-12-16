import QtQuick
import qs.theme
import qs.services
import qs.components

// Welcome → Your layout: Rounded or Squared (look.shape), the main bar as one of BarLayout's
// presets (Bar, Menu Bar, Dock, Panel; each a little picture of the screen) and the Island on
// or off (island.enabled). Each applies at once, on the desktop behind the card.
Column {
    id: root
    spacing: Tokens.space2

    StyledText {
        style: "headlineSm"
        text: I18n.tr("Your layout")
        Accessible.role: Accessible.Heading
    }
    StyledText {
        width: parent.width
        wrapMode: Text.Wrap
        style: "bodyLg"
        color: Colors.on.surfaceVariant
        text: KeyBinds.of("editMode") !== "" ? I18n.tr("Where things sit. Edit mode (%1) changes any of it later.", KeyBinds.of("editMode"))
            : I18n.tr("Where things sit. Edit mode changes any of it later.")
    }

    Label { text: I18n.tr("Shape") }
    SegmentedButtons {
        width: parent.width / 2
        label: I18n.tr("Shape")
        options: [{ value: "rounded", label: I18n.tr("Rounded") }, { value: "squared", label: I18n.tr("Squared") }]
        current: Config.options.look.shape
        onSelected: v => Config.options.look.shape = v
    }

    Label { text: I18n.tr("Bar") }
    Row {
        width: parent.width
        spacing: Tokens.space4
        Repeater {
            model: ["bar", "menubar", "dock", "panel"]
            Rectangle {
                id: tile
                required property string modelData
                readonly property var p: BarLayout.presets[modelData]
                readonly property bool chosen: (BarLayout.main?.preset ?? "bar") === modelData
                width: (parent.width - parent.spacing * 3) / 4
                height: preview.height + name.implicitHeight + Tokens.space4 * 2 + Tokens.space2
                radius: Tokens.radiusXl
                color: chosen ? Colors.primaryContainer : pick.containsMouse || activeFocus ? Colors.surfaceContainerHigh : Colors.surfaceContainer
                activeFocusOnTab: true
                Accessible.role: Accessible.RadioButton
                Accessible.name: name.text
                Accessible.checked: chosen
                Keys.onReturnPressed: FirstRun.useLayout(modelData)
                Keys.onSpacePressed: FirstRun.useLayout(modelData)

                // The screen, with the bar where this preset puts it and the Island on top.
                Rectangle {
                    id: preview
                    x: Tokens.space4
                    y: Tokens.space4
                    width: parent.width - Tokens.space4 * 2
                    height: Tokens.welcomeLayoutPreview
                    radius: Tokens.radiusMd
                    color: Colors.surfaceContainerLowest
                    clip: true
                    readonly property real line: Tokens.space3
                    readonly property bool atTop: tile.p.edge === "top"
                    readonly property bool fit: tile.p.width === "fit"
                    readonly property bool attached: tile.p.attach === "attached"
                    Rectangle {
                        readonly property real inset: preview.attached ? 0 : Tokens.space2
                        x: preview.fit ? preview.width * 0.3 : inset
                        width: preview.fit ? preview.width * 0.4 : preview.width - inset * 2
                        height: preview.line
                        y: preview.atTop ? inset : preview.height - height - inset
                        radius: preview.attached ? 0 : Tokens.pill(height)
                        color: tile.chosen ? Colors.primary : Colors.surfaceContainerHighest
                    }
                    Rectangle {
                        anchors.horizontalCenter: parent.horizontalCenter
                        y: Tokens.space1
                        width: preview.width * 0.22
                        height: Tokens.space2
                        radius: Tokens.pill(height)
                        color: Colors.island
                        visible: Config.options.island.enabled && !preview.atTop
                    }
                }
                StyledText {
                    id: name
                    x: Tokens.space4
                    anchors.top: preview.bottom
                    anchors.topMargin: Tokens.space2
                    style: "labelLg"
                    color: tile.chosen ? Colors.on.primaryContainer : Colors.on.surface
                    text: ({ bar: I18n.tr("Floating bar"), menubar: I18n.tr("Menu bar"), dock: I18n.tr("Dock"), panel: I18n.tr("Panel") })[tile.modelData]
                }
                MouseArea {
                    id: pick
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: FirstRun.useLayout(tile.modelData)
                }
            }
        }
    }

    Label { text: I18n.tr("The Island") }
    SwitchRow {
        width: parent.width
        text: I18n.tr("Show the Island")
        description: I18n.tr("Music, timers, notifications and Coral at the top of the screen")
        checked: Config.options.island.enabled
        onToggled: Config.options.island.enabled = !checked
    }

    component Label: StyledText {
        topPadding: Tokens.space4
        style: "labelLg"
        color: Colors.on.surfaceVariant
    }
}
