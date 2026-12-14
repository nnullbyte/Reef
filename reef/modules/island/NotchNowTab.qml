import QtQuick
import Quickshell
import qs.theme
import qs.services
import qs.components

// The expanded Notch's Now tab (Island style → Notch): a wide row across the notch.
//   • Media: the artwork (with the player's app as a badge on its corner), the track, a wavy
//     progress line and previous / play / next. Nothing playing: a placeholder and the name.
//   • Shortcuts: island.notchShortcuts (two of the shell's actions) as stacked pills.
//   • Coral: a round glance tile that starts talking to Coral.
// Rules separate the three; the other live activities sit under them in the notch.
Item {
    id: root

    // As tall as the artwork (the track and controls are laid out to fit beside it), or the
    // shortcuts if they're taller.
    implicitHeight: Math.max(Tokens.notchArt, info.implicitHeight, shortcutColumn.implicitHeight)

    // Icons for the actions the shortcut pills offer (their names come from Actions).
    readonly property var shortcutIcons: ({
            screenshot: "screenshot_region",
            screenshotScreen: "screenshot_monitor",
            screenshotWindow: "select_window",
            colorPicker: "colorize",
            record: "screen_record",
            emoji: "mood",
            clipboard: "content_paste",
            calculator: "calculate",
            dnd: "do_not_disturb_on",
            nightLight: "nightlight",
            micMute: "mic_off",
            keepAwake: "coffee",
            lock: "lock",
            overview: "grid_view",
            search: "search",
            controlCenter: "tune"
        })
    readonly property var shortcutNames: ({
            screenshot: I18n.tr("Screenshot"),
            screenshotScreen: I18n.tr("Whole screen"),
            screenshotWindow: I18n.tr("Window shot"),
            colorPicker: I18n.tr("Color picker"),
            record: I18n.tr("Record"),
            emoji: I18n.tr("Emoji"),
            clipboard: I18n.tr("Clipboard"),
            calculator: I18n.tr("Calculator"),
            dnd: I18n.tr("Do not disturb"),
            nightLight: I18n.tr("Night light"),
            micMute: I18n.tr("Mute mic"),
            keepAwake: I18n.tr("Keep awake"),
            lock: I18n.tr("Lock"),
            overview: I18n.tr("Overview"),
            search: I18n.tr("Search"),
            controlCenter: I18n.tr("Controls")
        })
    readonly property var shortcuts: Array.from(Config.options.island.notchShortcuts).filter(s => shortcutIcons[s] !== undefined).slice(0, 2)

    // An action from the notch: the Island closes first so a screenshot or picker sees the
    // screen, not the notch.
    function runShortcut(name) {
        IslandState.close();
        if (["emoji", "clipboard", "calculator"].includes(name))
            IslandState.open(name === "calculator" ? "calculator" : name);
        else
            Actions.run(name);
    }

    readonly property real ruleGap: Tokens.space4
    // What the media part gets: the row less the shortcuts, the glance and the rules.
    readonly property real mediaWidth: width - (shortcuts.length > 0 ? Tokens.notchShortcutWidth + ruleGap * 2 + 1 : 0) - Tokens.notchGlance - ruleGap * 2 - 1

    Row {
        height: parent.height
        spacing: root.ruleGap

        // ── media ───────────────────────────────────────────────
        Item {
            width: root.mediaWidth
            height: parent.height

            Item {
                id: artBox
                width: Tokens.notchArt
                height: Tokens.notchArt

                ShapeImage {
                    anchors.fill: parent
                    shape: "squircle"
                    source: Media.artUrl
                    color: Colors.islandContainerHigh
                    icon: "music_note"
                    iconSize: Tokens.iconLg + Tokens.space1
                    iconColor: Colors.on.islandVariant
                }
                // The player's app, on the artwork's corner.
                Rectangle {
                    readonly property string appIcon: {
                        const p = Media.player;
                        const e = p ? DesktopEntries.heuristicLookup(p.desktopEntry || p.identity || "") : null;
                        return e?.icon ? Quickshell.iconPath(e.icon, true) : "";
                    }
                    visible: Media.active && appIcon !== ""
                    x: parent.width - width + Tokens.space1
                    y: parent.height - height + Tokens.space1
                    width: Tokens.notchAppBadge
                    height: width
                    radius: Tokens.pill(width)
                    color: Colors.island
                    AppIcon {
                        anchors.centerIn: parent
                        implicitSize: parent.width - Tokens.space1 * 2
                        source: parent.appIcon
                    }
                }
            }

            Column {
                id: info
                x: artBox.width + Tokens.space4
                anchors.verticalCenter: parent.verticalCenter
                width: parent.width - x
                spacing: Tokens.space1

                StyledText {
                    width: parent.width
                    style: "titleMdEmphasized"
                    color: Colors.on.island
                    elide: Text.ElideRight
                    text: Media.active ? Media.title : I18n.tr("Nothing playing")
                }
                StyledText {
                    width: parent.width
                    visible: text !== ""
                    style: "bodyMd"
                    color: Colors.on.islandVariant
                    elide: Text.ElideRight
                    text: [Media.artist, Media.album].filter(t => t).join(" · ")
                }
                WavyProgress {
                    width: parent.width
                    visible: Media.active && Media.length > 0
                    progress: Media.progress
                    playing: Media.playing
                    interactive: Media.canSeek
                    onSeek: f => Media.seekTo(f)
                }
                Row {
                    spacing: Tokens.space3

                    IslandButton {
                        anchors.verticalCenter: parent.verticalCenter
                        width: Tokens.islandControl
                        height: Tokens.islandControl
                        color: "transparent"
                        icon: "skip_previous"
                        enabledState: Media.canGoPrevious
                        label: I18n.tr("Previous")
                        onClicked: Media.previous()
                    }
                    IslandButton {
                        anchors.verticalCenter: parent.verticalCenter
                        width: Tokens.islandPlayWidth
                        height: Tokens.islandControl
                        radius: Tokens.radiusPlay
                        color: Colors.islandAccent
                        contentColor: Colors.on.islandAccent
                        icon: Media.playing ? "pause" : "play_arrow"
                        enabledState: Media.active
                        label: Media.playing ? I18n.tr("Pause") : I18n.tr("Play")
                        onClicked: Media.togglePlaying()
                    }
                    IslandButton {
                        anchors.verticalCenter: parent.verticalCenter
                        width: Tokens.islandControl
                        height: Tokens.islandControl
                        color: "transparent"
                        icon: "skip_next"
                        enabledState: Media.canGoNext
                        label: I18n.tr("Next")
                        onClicked: Media.next()
                    }
                }
            }
        }

        // ── shortcuts ───────────────────────────────────────────
        Rectangle {
            visible: root.shortcuts.length > 0
            anchors.verticalCenter: parent.verticalCenter
            width: 1
            height: parent.height - Tokens.space4 * 2
            color: Colors.islandContainerHigh
        }
        Column {
            id: shortcutColumn
            visible: root.shortcuts.length > 0
            anchors.verticalCenter: parent.verticalCenter
            spacing: Tokens.space2

            Repeater {
                model: root.shortcuts

                Item {
                    id: pill
                    required property string modelData
                    width: Tokens.notchShortcutWidth
                    height: Tokens.notchShortcutHeight

                    activeFocusOnTab: true
                    Accessible.role: Accessible.Button
                    Accessible.name: Actions.actions[modelData]?.[0] ?? root.shortcutNames[modelData]
                    Keys.onReturnPressed: root.runShortcut(modelData)
                    Keys.onSpacePressed: root.runShortcut(modelData)

                    Spring {
                        id: corner
                        spec: Motion.spatialFast
                        target: pillMouse.pressed ? Tokens.radiusMd : Tokens.pill(pill.height)
                    }
                    Rectangle {
                        anchors.fill: parent
                        radius: corner.value
                        color: bg.value
                        border.width: pill.activeFocus ? 2 : 0
                        border.color: Colors.islandAccent
                        ColorSpring {
                            id: bg
                            spec: Motion.effectsFast
                            target: pillMouse.containsMouse ? Colors.islandContainerHigh : Colors.islandContainer
                        }
                    }
                    Row {
                        x: Tokens.space4
                        anchors.verticalCenter: parent.verticalCenter
                        spacing: Tokens.space3
                        Icon {
                            anchors.verticalCenter: parent.verticalCenter
                            name: root.shortcutIcons[pill.modelData]
                            size: Tokens.iconMd
                            color: Colors.islandAccent
                        }
                        StyledText {
                            anchors.verticalCenter: parent.verticalCenter
                            width: pill.width - Tokens.space4 * 2 - Tokens.iconMd - Tokens.space3
                            style: "labelLg"
                            color: Colors.on.island
                            elide: Text.ElideRight
                            text: root.shortcutNames[pill.modelData]
                        }
                    }
                    MouseArea {
                        id: pillMouse
                        anchors.fill: parent
                        hoverEnabled: true
                        cursorShape: Qt.PointingHandCursor
                        onClicked: root.runShortcut(pill.modelData)
                    }
                }
            }
        }

        // ── Coral ───────────────────────────────────────────────
        Rectangle {
            anchors.verticalCenter: parent.verticalCenter
            width: 1
            height: parent.height - Tokens.space4 * 2
            color: Colors.islandContainerHigh
        }
        Item {
            id: glance
            width: Tokens.notchGlance
            height: Tokens.notchGlance

            activeFocusOnTab: true
            Accessible.role: Accessible.Button
            Accessible.name: I18n.tr("Talk to Coral")
            Keys.onReturnPressed: talk()
            Keys.onSpacePressed: talk()
            function talk() {
                IslandState.close();
                CoralVoice.start();
            }

            Spring {
                id: glanceScale
                spec: Motion.spatialFast
                target: glanceMouse.pressed ? 0.92 : 1
            }
            Rectangle {
                anchors.fill: parent
                radius: Tokens.pill(width)
                scale: glanceScale.value
                color: glanceBg.value
                border.width: glance.activeFocus ? 2 : 0
                border.color: Colors.islandAccent
                ColorSpring {
                    id: glanceBg
                    spec: Motion.effectsFast
                    target: glanceMouse.containsMouse ? Colors.islandContainerHigh : Colors.islandContainer
                }

                Column {
                    anchors.centerIn: parent
                    spacing: Tokens.space2
                    // Coral's ring, larger.
                    Rectangle {
                        anchors.horizontalCenter: parent.horizontalCenter
                        width: Tokens.notchCoralRing
                        height: width
                        radius: Tokens.pill(width)
                        color: "transparent"
                        border.width: Tokens.space1
                        border.color: CoralVoice.active ? Colors.islandAccent : Colors.on.island
                    }
                    StyledText {
                        anchors.horizontalCenter: parent.horizontalCenter
                        style: "labelLg"
                        color: Colors.on.island
                        text: "Coral"
                    }
                }
            }
            MouseArea {
                id: glanceMouse
                anchors.fill: parent
                hoverEnabled: true
                cursorShape: Qt.PointingHandCursor
                onClicked: glance.talk()
            }
        }
    }
}
