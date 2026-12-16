import QtQuick
import qs.theme
import qs.services
import qs.components

// Clock → Stopwatch: the time in app-stopwatch (mono, tabular; the hundredths dimmed) in a
// 12-sided cookie on surface-container-high, with the current lap under it and a dot that
// circles once a minute; Lap, Start or Pause (primary) and Reset under it; the laps in a
// card beside it (below it when narrow), newest first, the fastest marked in primary and
// the slowest in error once there are three. Space starts and pauses, L laps.
Item {
    id: root

    readonly property string subtitle: ""
    readonly property string actionText: ""
    function back() {
        return false;
    }

    // Drawn faster than the service ticks, while it runs and this shows.
    property real t: Stopwatch.elapsedNow()
    FrameAnimation {
        running: Stopwatch.running && root.visible
        onTriggered: root.t = Stopwatch.elapsedNow()
    }
    Connections {
        target: Stopwatch
        function onRunningChanged() { root.t = Stopwatch.elapsedNow(); }
        function onElapsedChanged() { if (!Stopwatch.running) root.t = Stopwatch.elapsed; }
    }

    readonly property var laps: Stopwatch.laps
    readonly property real lastSplit: laps.length > 0 ? laps[laps.length - 1] : 0
    readonly property var lapTimes: laps.map((v, i) => v - (i > 0 ? laps[i - 1] : 0))
    readonly property int fastest: lapTimes.length >= 3 ? lapTimes.indexOf(Math.min(...lapTimes)) : -1
    readonly property int slowest: lapTimes.length >= 3 ? lapTimes.indexOf(Math.max(...lapTimes)) : -1

    readonly property bool narrow: width < Tokens.clockStopwatchFace + Tokens.appTimerCard + Tokens.appPagePadding * 2 + Tokens.space6

    // Laps drop in only once the page is showing (not all at once when it opens).
    property bool ready: false
    Component.onCompleted: Qt.callLater(() => root.ready = true)

    focus: true
    Keys.onSpacePressed: Stopwatch.toggle()
    Keys.onPressed: event => {
        if (event.key === Qt.Key_L) {
            Stopwatch.lap();
            event.accepted = true;
        }
    }

    // The face (and the laps beside or under it) centred on the page while it fits; the
    // laps fill the room beside the face once there are any.
    readonly property real room: root.width - Tokens.appPagePadding * 2
    Flickable {
        id: flick
        anchors.fill: parent
        contentHeight: Math.max(height, layout.height + Tokens.appPagePadding)
        clip: true
        boundsBehavior: Flickable.StopAtBounds

        Spring {
            id: layoutY
            spec: Motion.spatialDefault
            target: Math.max(0, (flick.height - Tokens.appPagePadding - layout.height) / 2)
        }
        Grid {
            id: layout
            x: Math.max(Tokens.appPagePadding, (root.width - width) / 2)
            y: layoutY.value
            columns: root.narrow ? 1 : 2
            columnSpacing: Tokens.space6
            rowSpacing: Tokens.appGap

            // ── the face and its buttons ──
            Column {
                width: root.narrow ? root.room : Tokens.clockStopwatchFace
                spacing: Tokens.space6

                Item {
                    anchors.horizontalCenter: parent.horizontalCenter
                    width: Math.min(Tokens.clockStopwatchFace, root.room)
                    height: width

                    ShapeItem {
                        anchors.fill: parent
                        radii: Shapes.sample("cookie12", width, height)
                        color: Colors.surfaceContainerHigh
                    }
                    // Once a minute around the face (still with Reduce motion: it's the time).
                    Item {
                        anchors.fill: parent
                        rotation: (root.t % 60) * 6
                        Rectangle {
                            x: (parent.width - width) / 2
                            y: Tokens.clockStopwatchDot * 1.5
                            width: Tokens.clockStopwatchDot
                            height: width
                            radius: Tokens.pill(width)
                            color: Colors.primary
                        }
                    }
                    Column {
                        anchors.centerIn: parent
                        spacing: Tokens.space1
                        Row {
                            anchors.horizontalCenter: parent.horizontalCenter
                            readonly property string full: Stopwatch.formatPrecise(root.t)
                            Accessible.role: Accessible.StaticText
                            Accessible.name: I18n.tr("Stopwatch %1", full)
                            StyledText {
                                style: "appStopwatch"
                                text: parent.full.slice(0, -3)
                            }
                            StyledText {
                                style: "appStopwatch"
                                color: Colors.on.surfaceVariant
                                text: parent.full.slice(-3)
                            }
                        }
                        StyledText {
                            anchors.horizontalCenter: parent.horizontalCenter
                            visible: root.laps.length > 0
                            style: "monoMd"
                            color: Colors.on.surfaceVariant
                            text: I18n.tr("Lap %1", root.laps.length + 1) + " · " + Stopwatch.formatPrecise(root.t - root.lastSplit)
                        }
                    }
                }

                Row {
                    anchors.horizontalCenter: parent.horizontalCenter
                    spacing: Tokens.space3
                    ToneButton {
                        height: Tokens.appTool + Tokens.space4
                        icon: "flag"
                        text: I18n.tr("Lap")
                        enabled: Stopwatch.running
                        opacity: enabled ? 1 : Tokens.disabledOpacity
                        onClicked: Stopwatch.lap()
                    }
                    ToneButton {
                        height: Tokens.appTool + Tokens.space4
                        icon: Stopwatch.running ? "pause" : "play_arrow"
                        text: Stopwatch.running ? I18n.tr("Pause") : Stopwatch.elapsed > 0 ? I18n.tr("Resume") : I18n.tr("Start")
                        tone: "accent"
                        onClicked: Stopwatch.toggle()
                    }
                    ToneButton {
                        height: Tokens.appTool + Tokens.space4
                        text: I18n.tr("Reset")
                        enabled: Stopwatch.active
                        opacity: enabled ? 1 : Tokens.disabledOpacity
                        onClicked: Stopwatch.reset()
                    }
                }
            }

            // ── laps ──
            Column {
                visible: root.laps.length > 0
                width: root.narrow ? root.room : root.room - Tokens.clockStopwatchFace - layout.columnSpacing
                spacing: Tokens.spaceHalf
                Accessible.role: Accessible.List
                Accessible.name: I18n.tr("Laps")

                Row {
                    x: Tokens.space5
                    bottomPadding: Tokens.space1
                    StyledText { width: Tokens.clockLapNumber; style: "labelLg"; color: Colors.on.surfaceVariant; text: I18n.tr("Lap") }
                    StyledText { width: (parent.parent.width - Tokens.space5 * 2 - Tokens.clockLapNumber) / 2; style: "labelLg"; color: Colors.on.surfaceVariant; text: I18n.tr("Lap time") }
                    StyledText { style: "labelLg"; color: Colors.on.surfaceVariant; text: I18n.tr("Total") }
                }

                Repeater {
                    // Newest first.
                    model: root.laps.length
                    Item {
                        id: lapRow
                        required property int index
                        readonly property int n: root.laps.length - index      // the lap's number
                        readonly property int i: n - 1
                        readonly property bool first: index === 0
                        readonly property bool last: index === root.laps.length - 1
                        width: parent.width
                        height: Tokens.appNavRow + (badge.visible ? Tokens.space2 : 0)
                        clip: true

                        // The newest drops in from the top.
                        Spring {
                            id: drop
                            spec: Motion.spatialBouncy
                            from: root.ready && lapRow.first ? -lapRow.height : 0
                            target: 0
                        }
                        transform: Translate { y: drop.value }

                        Rectangle {
                            anchors.fill: parent
                            color: Colors.surfaceContainerHigh
                            topLeftRadius: lapRow.first ? Tokens.radiusXl : Tokens.radiusXs
                            topRightRadius: topLeftRadius
                            bottomLeftRadius: lapRow.last ? Tokens.radiusXl : Tokens.radiusXs
                            bottomRightRadius: bottomLeftRadius
                        }
                        Row {
                            x: Tokens.space5
                            anchors.verticalCenter: parent.verticalCenter
                            Accessible.role: Accessible.ListItem
                            Accessible.name: I18n.tr("Lap %1", lapRow.n) + ", " + Stopwatch.formatPrecise(root.lapTimes[lapRow.i] ?? 0) + (badge.visible ? ", " + badge.text : "") + ", " + I18n.tr("total %1", Stopwatch.formatPrecise(root.laps[lapRow.i] ?? 0))
                            StyledText {
                                width: Tokens.clockLapNumber
                                anchors.verticalCenter: parent.verticalCenter
                                style: "bodyLg"
                                text: lapRow.n
                            }
                            Column {
                                width: (lapRow.width - Tokens.space5 * 2 - Tokens.clockLapNumber) / 2
                                anchors.verticalCenter: parent.verticalCenter
                                readonly property color tone: lapRow.i === root.fastest ? Colors.primary : lapRow.i === root.slowest ? Colors.error : Colors.on.surface
                                StyledText {
                                    style: "monoMd"
                                    color: parent.tone
                                    text: Stopwatch.formatPrecise(root.lapTimes[lapRow.i] ?? 0)
                                }
                                StyledText {
                                    id: badge
                                    visible: lapRow.i === root.fastest || lapRow.i === root.slowest
                                    style: "labelSm"
                                    color: parent.tone
                                    text: lapRow.i === root.fastest ? I18n.tr("Fastest") : I18n.tr("Slowest")
                                }
                            }
                            StyledText {
                                anchors.verticalCenter: parent.verticalCenter
                                style: "monoMd"
                                text: Stopwatch.formatPrecise(root.laps[lapRow.i] ?? 0)
                            }
                        }
                    }
                }
            }
        }
    }
}
