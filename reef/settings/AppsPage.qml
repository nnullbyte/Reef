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
