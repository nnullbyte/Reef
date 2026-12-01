import QtQuick
import Quickshell
import Quickshell.Wayland
import qs.theme
import qs.services
import qs.components
import qs.modules
import qs.modules.bar

// Edit mode (SURFACES.md → Edit mode; screens/EditMode). A Tide panel on the left edge:
// full height, edit-panel-width wide, surface-container-low, concave fillets on its right
// edge, sliding in with spatial-default and pushing the bar and the home widgets aside.
// Cards: the header with Done; the selected widget (its size and own options); home widget
// thumbnails (click to add, or drag one onto the desktop); the control center (a button
// that opens it in its own edit state); and the bar (move it to the left, unified, the
// Spotlight cay, the bar on other monitors). The cards scroll when they don't fit.
// Done, Escape or Super+Shift+E leave. It holds the keyboard while open; the desktop and the
// Island stay usable beside it.
PanelWindow {
    id: root

    required property ShellScreen modelData
    screen: modelData

    anchors {
        top: true
        bottom: true
        left: true
    }
    exclusionMode: ExclusionMode.Ignore
    color: "transparent"
    WlrLayershell.layer: WlrLayer.Top
    WlrLayershell.namespace: "reef-editmode"
    implicitWidth: Tokens.editPanelWidth + Tokens.radiusXl

    readonly property string screenName: (modelData?.name ?? "")
    readonly property bool open: PanelState.panel === "editMode" && PanelState.screenName === screenName

    Spring {
        id: slide
        spec: Motion.spatialDefault
        target: root.open ? 0 : -root.implicitWidth
    }
    visible: open || slide.value > -root.implicitWidth + 0.5
    mask: Region { item: panel }
    // Frosted: the compositor blurs behind exactly the panel and its fillets.
    BackgroundEffect.blurRegion: Region {
        FrostRegion {
            area: Qt.rect(panel.x + body.x, body.y, body.width, body.height)
        }
        FilletRegion {
            at: Qt.point(panel.x + topFillet.x, topFillet.y)
            corner: topFillet.corner
            size: topFillet.size
        }
        FilletRegion {
            at: Qt.point(panel.x + bottomFillet.x, bottomFillet.y)
            corner: bottomFillet.corner
            size: bottomFillet.size
        }
    }

    WlrLayershell.keyboardFocus: open ? WlrKeyboardFocus.Exclusive : WlrKeyboardFocus.None
    onOpenChanged: if (open) focusFirst.restart()
    Timer {
        id: focusFirst
        interval: 1
        onTriggered: content.item?.focusFirst()
    }
    Shortcut {
        sequence: "Escape"
        enabled: root.open
        onActivated: PanelState.closeAll()
    }

    // ── panel ───────────────────────────────────────────────────
    Item {
        id: panel
        x: slide.value
        width: root.width
        height: root.height

        EdgeFillet {
            id: topFillet
            anchors.top: parent.top
            anchors.left: body.right
            corner: "topLeft"
            color: Colors.chrome(Colors.surfaceContainerLow)
        }
        EdgeFillet {
            id: bottomFillet
            anchors.bottom: parent.bottom
            anchors.left: body.right
            corner: "bottomLeft"
            color: Colors.chrome(Colors.surfaceContainerLow)
        }

        Rectangle {
            id: body
            width: Tokens.editPanelWidth
            height: parent.height
            color: Colors.chrome(Colors.surfaceContainerLow)

            Accessible.role: Accessible.Pane
            Accessible.name: "Edit mode"

            Loader {
                id: content
                anchors.fill: parent
                anchors.margins: Tokens.space3
                // The cards are built while the panel shows (open, or sliding in or out).
                active: root.visible
                sourceComponent: Flickable {
                    id: scroller
                    function focusFirst() {
                        done.forceActiveFocus();
                    }
                    contentHeight: cards.height
                    clip: true
                    boundsBehavior: Flickable.StopAtBounds

                    Column {
                        id: cards
                        width: scroller.width
                        spacing: Tokens.space2_5

                        // ── header ──
                        Card {
                            id: headerCard
                            width: parent.width
                            title: "Edit mode"
                            header: [
                                Chip {
                                    id: done
                                    tone: "accent"
                                    text: "Done"
                                    onClicked: PanelState.closeAll()
                                }
                            ]
                        }

                        // ── the selected widget ──
                        Card {
                            id: widgetCard
                            readonly property var entry: Home.selected(root.screenName)
                            readonly property var opts: Home.optionsOf(entry)
                            visible: entry !== null
                            width: parent.width
                            title: entry ? Home.labels[entry.kind] : ""
                            header: [
                                Chip {
                                    text: "Remove"
                                    onClicked: Home.remove(root.screenName, widgetCard.entry.id)
                                },
                                Chip {
                                    text: "Close"
                                    onClicked: Home.select("", "")
                                }
                            ]

                            SegmentedButtons {
                                width: parent.width
                                label: "Size"
                                options: Home.sizes.map(v => ({ value: v, label: Home.sizeLabels[v] }))
                                current: widgetCard.entry?.size ?? "medium"
                                onSelected: v => Home.setSize(root.screenName, widgetCard.entry.id, v)
                            }

                            Repeater {
                                model: widgetCard.entry ? Home.optionSpecs[widgetCard.entry.kind] ?? [] : []

                                Column {
                                    id: option
                                    required property var modelData
                                    width: parent.width
                                    spacing: Tokens.space1

                                    StyledText {
                                        visible: option.modelData.type !== "switch"
                                        style: "tileSublabel"
                                        color: Colors.on.surfaceVariant
                                        text: option.modelData.label
                                    }
                                    SegmentedButtons {
                                        visible: option.modelData.type === "choice"
                                        width: parent.width
                                        label: option.modelData.label
                                        options: option.modelData.choices ?? []
                                        current: String(widgetCard.opts[option.modelData.key] ?? "")
                                        onSelected: v => Home.setOption(root.screenName, widgetCard.entry.id, option.modelData.key, v)
                                    }
                                    SwitchRow {
                                        visible: option.modelData.type === "switch"
                                        width: parent.width
                                        text: option.modelData.label
                                        checked: widgetCard.opts[option.modelData.key] === true
                                        onToggled: Home.setOption(root.screenName, widgetCard.entry.id, option.modelData.key, !checked)
                                    }
                                    RowButton {
                                        visible: option.modelData.type === "file"
                                        width: parent.width
                                        icon: "image"
                                        trailingIcon: "folder_open"
                                        text: {
                                            const p = String(widgetCard.opts[option.modelData.key] ?? "");
                                            return p !== "" ? p.slice(p.lastIndexOf("/") + 1) : "Choose a picture";
                                        }
                                        onClicked: {
                                            const key = option.modelData.key, screen = root.screenName;
                                            FilePicker.open({ title: "Choose a picture", images: true }, paths => {
                                                const e = Home.selected(screen);
                                                if (e)
                                                    Home.setOption(screen, e.id, key, paths[0]);
                                            });
                                        }
                                    }
                                }
                            }
                        }

                        // ── home widgets ──
                        Card {
                            id: widgetsCard
                            width: parent.width
                            title: "Home widgets"

                            // Two per row; Media takes a row of its own.
                            Flow {
                                id: thumbs
                                width: parent.width
                                spacing: Tokens.space2
                                readonly property real cell: (width - spacing) / 2

                                Repeater {
                                    model: Home.kinds
                                    WidgetThumb {
                                        required property string modelData
                                        kind: modelData
                                        width: modelData === "media" ? thumbs.width : thumbs.cell
                                    }
                                }
                            }
                        }

                        // ── control center: customized in the control center itself ──
                        Card {
                            id: tilesCard
                            width: parent.width
                            title: "Control center"

                            RowButton {
                                width: parent.width
                                icon: "tune"
                                trailingIcon: "arrow_forward"
                                text: "Customize control center"
                                onClicked: PanelState.editControlCenter(root.screenName)
                            }
                        }

                        // ── bar ──
                        Card {
                            id: barCard
                            width: parent.width
                            title: "Bar"

                            readonly property bool barLeft: Config.monitor(root.screenName).barPosition === "left"
                            readonly property var others: Quickshell.screens.map(s => s.name).filter(n => n !== root.screenName)

                            RowButton {
                                width: parent.width
                                icon: barCard.barLeft ? "dock_to_bottom" : "dock_to_left"
                                trailingIcon: barCard.barLeft ? "arrow_downward" : "arrow_back"
                                text: barCard.barLeft ? "Move bar to bottom" : "Move bar to left"
                                onClicked: Config.setMonitor(root.screenName, "barPosition", barCard.barLeft ? "bottom" : "left")
                            }
                            CayOrder {
                                width: parent.width
                            }
                            SwitchRow {
                                width: parent.width
                                text: "Unified bar"
                                checked: Config.options.bar.unified
                                onToggled: Config.options.bar.unified = !checked
                            }
                            SwitchRow {
                                width: parent.width
                                text: "Workspaces in their own cay"
                                checked: Config.options.bar.workspacesCay
                                onToggled: Config.options.bar.workspacesCay = !checked
                            }
                            SwitchRow {
                                width: parent.width
                                text: "Show Spotlight cay"
                                checked: Config.options.bar.showSpotlight
                                onToggled: Config.options.bar.showSpotlight = !Config.options.bar.showSpotlight
                            }
                            SwitchRow {
                                width: parent.width
                                text: "Bar on other monitors"
                                enabled: barCard.others.length > 0
                                checked: barCard.others.length > 0 && barCard.others.every(n => Config.monitor(n).showBar)
                                onToggled: {
                                    const on = !checked;
                                    for (const n of barCard.others)
                                        Config.setMonitor(n, "showBar", on);
                                }
                            }
                        }
                    }
                }
            }
        }
    }


    // ── pieces ──────────────────────────────────────────────────

    // A home widget thumbnail: a small picture of the widget and its name. Click (or
    // Enter) adds it; dragging it onto the desktop adds it there.
    component WidgetThumb: Item {
        id: thumb
        property string kind
        height: Tokens.editThumbHeight

        activeFocusOnTab: true
        Accessible.role: Accessible.Button
        Accessible.name: "Add " + Home.labels[kind] + " widget"
        Keys.onReturnPressed: Home.select(root.screenName, Home.place(root.screenName, kind))
        Keys.onSpacePressed: Home.select(root.screenName, Home.place(root.screenName, kind))

        Drag.dragType: Drag.Automatic
        Drag.supportedActions: Qt.CopyAction
        Drag.mimeData: ({ "application/x-reef-widget": kind })
        Drag.active: thumbDrag.active
        Drag.hotSpot.x: thumbDrag.centroid.pressPosition.x
        Drag.hotSpot.y: thumbDrag.centroid.pressPosition.y
        DragHandler {
            id: thumbDrag
            target: null
            onActiveChanged: if (active) face.grabToImage(r => thumb.Drag.imageSource = r.url)
        }

        Spring {
            id: thumbCorner
            spec: Motion.spatialFast
            target: thumbMouse.pressed ? Tokens.radiusMd : Tokens.radiusTile
        }
        Rectangle {
            id: face
            anchors.fill: parent
            radius: thumbCorner.value
            color: Colors.surfaceContainerHigh
            border.width: thumb.activeFocus ? 2 : 0
            border.color: Colors.primary

            Rectangle {
                anchors.fill: parent
                radius: parent.radius
                color: Colors.on.surface
                opacity: thumbMouse.pressed ? Tokens.statePressedOpacity : thumbMouse.containsMouse ? Tokens.stateHoverOpacity : 0
            }

            Column {
                anchors.centerIn: parent
                spacing: Tokens.cayPaddingTight

                Item {
                    anchors.horizontalCenter: parent.horizontalCenter
                    width: thumb.kind === "media" ? Tokens.editThumbMediaWidth : thumb.kind === "system" ? Tokens.editThumbBarsWidth : Tokens.editThumbGlyph
                    height: thumb.kind === "media" ? Tokens.editThumbMediaHeight : Tokens.editThumbGlyph

                    // clock: the glyph on a circle
                    Rectangle {
                        anchors.fill: parent
                        visible: thumb.kind === "clock"
                        radius: width / 2
                        color: Colors.surfaceContainerHighest
                        Icon {
                            anchors.centerIn: parent
                            name: "schedule"
                            size: Tokens.editThumbIcon
                            color: Colors.primary
                        }
                    }
                    // weather: its cookie
                    ShapeItem {
                        anchors.fill: parent
                        visible: thumb.kind === "weather"
                        radii: Shapes.sample("cookie12", width, height)
                        color: Colors.tertiaryContainer
                    }
                    // media: its pill
                    Rectangle {
                        anchors.fill: parent
                        visible: thumb.kind === "media"
                        radius: height / 2
                        color: Colors.primaryContainer
                    }
                    // system: three meters
                    Column {
                        anchors.verticalCenter: parent.verticalCenter
                        width: parent.width
                        visible: thumb.kind === "system"
                        spacing: Tokens.space1
                        Repeater {
                            model: [0.4, 0.8, 0.6]
                            Rectangle {
                                required property real modelData
                                width: parent.width * modelData
                                height: Tokens.editThumbBar
                                radius: height / 2
                                color: Colors.primary
                            }
                        }
                    }
                    // calendar: the glyph
                    Icon {
                        anchors.centerIn: parent
                        visible: thumb.kind === "calendar"
                        name: "calendar_month"
                        size: Tokens.editThumbCalendarIcon
                        color: Colors.secondary
                    }
                    // the rest: their glyph on a tinted squircle
                    Rectangle {
                        anchors.fill: parent
                        visible: !["clock", "weather", "media", "system", "calendar"].includes(thumb.kind)
                        radius: Tokens.radiusTile
                        color: thumb.kind === "notes" ? Colors.tertiaryContainer : thumb.kind === "date" ? Colors.secondaryContainer : Colors.surfaceContainerHighest
                        Icon {
                            anchors.centerIn: parent
                            name: Home.icons[thumb.kind] ?? "widgets"
                            filled: true
                            size: Tokens.editThumbIcon
                            color: thumb.kind === "notes" ? Colors.on.tertiaryContainer : thumb.kind === "date" ? Colors.on.secondaryContainer : Colors.primary
                        }
                    }
                }
                StyledText {
                    anchors.horizontalCenter: parent.horizontalCenter
                    style: "tileSublabel"
                    color: Colors.on.surfaceVariant
                    text: Home.labels[thumb.kind]
                }
            }
        }
        MouseArea {
            id: thumbMouse
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: Home.select(root.screenName, Home.place(root.screenName, thumb.kind))
        }
    }

    // A full-width pill button with a leading icon (Move bar to left).
    component RowButton: Item {
        id: rowButton
        property string icon
        property string trailingIcon
        property string text
        signal clicked

        implicitHeight: Tokens.editRowHeight
        activeFocusOnTab: true
        Accessible.role: Accessible.Button
        Accessible.name: text
        Keys.onReturnPressed: clicked()
        Keys.onSpacePressed: clicked()

        Spring {
            id: rowCorner
            spec: Motion.spatialFast
            target: rowMouse.pressed ? Tokens.radiusMd : rowButton.height / 2
        }
        Rectangle {
            anchors.fill: parent
            radius: rowCorner.value
            color: Colors.surfaceContainerHigh
            border.width: rowButton.activeFocus ? 2 : 0
            border.color: Colors.primary
            Rectangle {
                anchors.fill: parent
                radius: parent.radius
                color: Colors.on.surface
                opacity: rowMouse.pressed ? Tokens.statePressedOpacity : rowMouse.containsMouse ? Tokens.stateHoverOpacity : 0
            }
        }
        Row {
            x: Tokens.space4
            anchors.verticalCenter: parent.verticalCenter
            width: parent.width - Tokens.space4 * 2
            spacing: Tokens.space2_5
            Icon {
                anchors.verticalCenter: parent.verticalCenter
                name: rowButton.icon
                size: Tokens.iconMd
                color: Colors.primary
            }
            StyledText {
                anchors.verticalCenter: parent.verticalCenter
                width: parent.width - Tokens.iconMd - Tokens.iconSm - parent.spacing * 2
                style: "tileLabel"
                elide: Text.ElideRight
                text: rowButton.text
            }
            Icon {
                anchors.verticalCenter: parent.verticalCenter
                name: rowButton.trailingIcon
                size: Tokens.iconSm
                color: Colors.on.surfaceVariant
            }
        }
        MouseArea {
            id: rowMouse
            anchors.fill: parent
            hoverEnabled: true
            cursorShape: Qt.PointingHandCursor
            onClicked: rowButton.clicked()
        }
    }
}
