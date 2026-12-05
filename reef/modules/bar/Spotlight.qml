import QtQuick
import Quickshell.Widgets
import qs.theme
import qs.services
import qs.components
import qs.modules

// Spotlight cay (SURFACES.md → Bar): the special widget. It shows the first live thing,
// in this order (each can be turned off in Settings → Bar & Island → Spotlight):
//   media (artwork, title, artist, play/pause) · a timer (remaining, pause/resume) ·
//   the stopwatch (elapsed, pause/resume) · today's next calendar event (title, when).
// With none of them, it shows its default widget: the weather, the system (CPU, memory and
// GPU side by side, each with its icon: their use, or the CPU and GPU temperatures, a
// setting), or nothing (then it folds away). Off entirely with Show Spotlight cay.
// On the left (`vertical`) it's just the tile over its button, or the stats stacked.
Cay {
    id: root

    readonly property var settings: Config.options.bar.spotlight
    readonly property date today: Time.now
    readonly property var event: {
        const e = Calendar.next;
        if (!e || e.allDay)
            return null;
        const s = e.start;
        return s.getFullYear() === today.getFullYear() && s.getMonth() === today.getMonth() && s.getDate() === today.getDate() || s.getTime() <= Date.now() ? e : null;
    }
    // In the Island slot (bar on top) the Island already shows its activity: skip that one.
    property string skip: ""
    // Sonar shows the system already: the System default hides while it's in the bar.
    property bool noSystem: false
    readonly property string kind: settings.media && Media.active && skip !== "media" ? "media"
        : settings.timers && Countdown.active && skip !== "timer" ? "timer"
        : settings.timers && Stopwatch.active && skip !== "stopwatch" ? "stopwatch"
        : settings.events && event && skip !== "event" ? "event"
        : settings.fallback === "weather" ? "weather"
        : settings.fallback === "system" && !noSystem ? "system"
        : ""
    readonly property bool shown: kind !== ""

    // The default widgets read their data only while shown.
    property bool _holdsWeather: false
    property bool _holdsStats: false
    function _hold() {
        const w = kind === "weather", s = kind === "system";
        if (w !== _holdsWeather) {
            w ? Weather.hold() : Weather.release();
            _holdsWeather = w;
        }
        if (s !== _holdsStats) {
            s ? SystemStats.hold() : SystemStats.release();
            _holdsStats = s;
        }
    }
    onKindChanged: _hold()
    Component.onCompleted: _hold()
    Component.onDestruction: {
        if (_holdsWeather)
            Weather.release();
        if (_holdsStats)
            SystemStats.release();
    }

    // What the tile, the two lines and the button show for each kind.
    readonly property string icon: ({
            media: "music_note", timer: "timer", stopwatch: "avg_pace", event: "event",
            weather: Weather.ready ? Weather.icon : "cloud", system: "memory"
        })[kind] ?? ""
    readonly property string title: ({
            media: Media.title,
            timer: Countdown.text,
            stopwatch: Stopwatch.text,
            event: event?.title ?? "",
            weather: Weather.ready ? Weather.temperature : "Weather",
            system: `CPU ${SystemStats.cpuText}`
        })[kind] ?? ""
    readonly property string subtitle: ({
            media: Media.artist,
            timer: Countdown.paused ? "Paused" : Countdown.label,
            stopwatch: Stopwatch.running ? "Stopwatch" : "Paused",
            event: event ? (Calendar.startsIn(event) === "Now" || event.start.getTime() - Date.now() <= Tokens.eventSoon ? Calendar.startsIn(event) : Qt.formatTime(event.start, Config.options.bar.clockFormat)) : "",
            weather: Weather.ready ? Weather.description : Weather.error,
            system: `RAM ${SystemStats.memText}`
        })[kind] ?? ""
    readonly property bool hasButton: ["media", "timer", "stopwatch"].includes(kind)
    // The system view: CPU, memory and GPU, each with its icon. The list only changes when
    // a GPU appears, so its rows aren't rebuilt on every reading.
    readonly property bool temps: settings.system === "temperature"
    readonly property var stats: kind !== "system" ? [] : SystemStats.hasGpu ? ["cpu", "mem", "gpu"] : ["cpu", "mem"]
    readonly property var statIcons: ({ cpu: "memory", mem: "memory_alt", gpu: "developer_board" })
    readonly property var statLabels: ({ cpu: "CPU", mem: "Memory", gpu: "GPU" })
    function statValue(id) {
        if (id === "cpu")
            return temps && SystemStats.hasCpuTemp ? SystemStats.cpuTempText : SystemStats.cpuText;
        if (id === "mem")
            return SystemStats.memPercentText;
        return !temps && SystemStats.hasGpuUsage ? SystemStats.gpuUsageText : SystemStats.gpuText;
    }
    readonly property bool buttonPlaying: kind === "media" ? Media.playing : kind === "timer" ? !Countdown.paused : Stopwatch.running
    function pressButton() {
        if (kind === "media")
            Media.togglePlaying();
        else if (kind === "timer")
            Countdown.toggle();
        else if (kind === "stopwatch")
            Stopwatch.toggle();
    }
    // A click elsewhere on the cay opens what it's about.
    function open() {
        if (kind === "media" || kind === "timer" || kind === "stopwatch")
            Actions.run("island");
        else if (kind === "event")
            PanelState.toggle("calendar");
    }

    leftPadding: !shown ? 0 : Tokens.cayPaddingTight
    // The play button's hit area is wider than its glyph; keep the glyph cay-padding from the
    // edge. The system view starts with an icon circle cay-padding-tight from the edge and
    // ends with text, which gets the same visual gap plus the circle's own rim (space-2-5),
    // so the two ends look even.
    rightPadding: !shown ? 0 : vertical ? Tokens.cayPaddingTight
        : kind === "system" ? Tokens.space2_5
        : hasButton ? Tokens.cayPadding - (Tokens.cayItemSm - Tokens.iconSm) / 2 : Tokens.cayPadding
    // The visible children's extent: a Grid's implicit size keeps one trailing gap for its
    // hidden children (the system view hides the art, the text and the button).
    // Whole pixels, so a reading that's a fraction of a pixel wider doesn't set the bar's
    // springs going.
    contentWidth: shown ? Math.ceil(row.childrenRect.width) : 0
    contentHeight: shown ? Math.ceil(row.childrenRect.height) : 0
    visible: width > 0.5
    folded: !shown
    opacity: fade.value

    Spring {
        id: fade
        spec: Motion.effectsDefault
        target: root.shown ? 1 : 0
    }

    Accessible.role: Accessible.Button
    Accessible.name: kind === "system" ? "System: " + stats.map(id => `${statLabels[id]} ${statValue(id)}`).join(", ")
        : `Spotlight: ${root.title}${root.subtitle ? ", " + root.subtitle : ""}`

    MouseArea {
        anchors.fill: parent
        enabled: root.kind !== "weather" && root.kind !== "system"
        cursorShape: enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
        onClicked: root.open()
    }

    Grid {
        id: row
        // Centered across the cay by position, not anchors: an anchor released when the bar
        // changes sides would leave it where it was.
        x: root.vertical ? (parent.width - width) / 2 : 0
        y: root.vertical ? 0 : (parent.height - height) / 2
        columns: root.vertical ? 1 : 99   // one row, or one column on the left
        spacing: root.kind === "system" ? Tokens.space3 : Tokens.space2
        verticalItemAlignment: Grid.AlignVCenter
        horizontalItemAlignment: Grid.AlignHCenter

        // ── system: each stat with its own icon ──
        Repeater {
            model: root.stats

            Grid {
                id: stat
                required property string modelData
                columns: root.vertical ? 1 : 2
                spacing: root.vertical ? Tokens.spaceHalf : Tokens.space1
                verticalItemAlignment: Grid.AlignVCenter
                horizontalItemAlignment: Grid.AlignHCenter

                Rectangle {
                    width: Tokens.cayItemSm
                    height: Tokens.cayItemSm
                    radius: width / 2
                    color: Colors.secondaryContainer
                    Icon {
                        anchors.centerIn: parent
                        name: root.statIcons[stat.modelData]
                        size: Tokens.iconXs
                        filled: true
                        color: Colors.on.secondaryContainer
                    }
                }
                StyledText {
                    style: root.vertical ? "barSubtitle" : "barTitle"
                    // Tabular figures: a new reading every stats-refresh keeps its width, so
                    // the cays don't slide about every two seconds.
                    font.features: ({ tnum: 1 })
                    text: root.statValue(stat.modelData)
                }
            }
        }

        ClippingRectangle {
            id: art
            visible: root.kind !== "system"
            width: Tokens.cayItemSm
            height: Tokens.cayItemSm
            radius: Tokens.radiusArtSm
            color: root.kind === "system" ? Colors.secondaryContainer
                : root.kind === "event" ? Colors.primaryContainer : Colors.tertiaryContainer

            Icon {
                anchors.centerIn: parent
                visible: !(root.kind === "media" && cover.status === Image.Ready)
                name: root.icon
                size: Tokens.iconXs
                filled: true
                color: root.kind === "system" ? Colors.on.secondaryContainer
                    : root.kind === "event" ? Colors.on.primaryContainer : Colors.on.tertiaryContainer
            }

            Image {
                id: cover
                anchors.fill: parent
                source: root.kind === "media" ? Media.artUrl : ""
                fillMode: Image.PreserveAspectCrop
                asynchronous: true
                sourceSize.width: Tokens.cayItemSm * 2
                sourceSize.height: Tokens.cayItemSm * 2
                visible: root.kind === "media" && status === Image.Ready
            }
        }

        Column {
            visible: !root.vertical && root.kind !== "system"
            width: Math.min(Tokens.spotlightTextMax, Math.max(titleText.implicitWidth, subtitleText.implicitWidth))

            StyledText {
                id: titleText
                width: parent.width
                style: "barTitle"
                elide: Text.ElideRight
                text: root.title
            }
            StyledText {
                id: subtitleText
                width: parent.width
                visible: text !== ""
                style: "barSubtitle"
                color: Colors.on.surfaceVariant
                elide: Text.ElideRight
                text: root.subtitle
            }
        }

        CayButton {
            visible: root.hasButton
            size: Tokens.cayItemSm
            icon: root.buttonPlaying ? "pause" : "play_arrow"
            iconSize: Tokens.iconSm
            filled: true
            contentColor: Colors.on.surface
            label: root.buttonPlaying ? "Pause" : root.kind === "media" ? "Play" : "Resume"
            onClicked: root.pressButton()
        }
    }
}
