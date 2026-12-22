pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Hyprland
import qs.theme
import qs.services

// Which Island is expanded (one at a time, on the monitor it was opened on),
// which tab it shows, and the live activities.
Singleton {
    id: root

    property bool expanded: false
    onExpandedChanged: if (expanded) Sounds.play("island")
    property string screenName: ""
    property string tab: "now"
    // The Tools tab's tool: calculator | emoji | color | screenshot | record (kept between opens).
    property string toolsPage: "calculator"

    readonly property var settings: Config.options.island.activities

    // ── activities, in priority order ───────────────────────────
    // Privacy and safety first, then short notices so they're seen, then what you
    // started yourself, then background states.
    readonly property list<Activity> all: [
        // An alarm ringing or a timer done (services/Clock): opens the Island by itself.
        Activity {
            key: "alarm"
            enabled: root.settings.alarm
            live: Clock.ringing !== null
            readonly property bool isTimer: Clock.ringing?.kind === "timer"
            icon: isTimer ? "hourglass_bottom" : "alarm"
            text: isTimer ? I18n.tr("Done") : (Clock.ringing?.time ?? "")
            textMono: !isTimer
            title: isTimer ? I18n.tr("%1 · done", Clock.ringing?.label ?? I18n.tr("Timer")) : (Clock.ringing?.label ?? I18n.tr("Alarm"))
            subtitle: isTimer ? I18n.tr("Timer") : I18n.tr("Alarm · ") + (Clock.ringing?.time ?? "")
            value: isTimer ? "" : (Clock.ringing?.time ?? "")
            actions: [
                { icon: "stop", label: isTimer ? I18n.tr("Stop the timer") : I18n.tr("Stop the alarm"), tone: "accent", run: () => Clock.stop() },
                isTimer ? { icon: "more_time", label: I18n.tr("Add a minute"), tone: "neutral", run: () => Clock.snooze() }
                    : { icon: "snooze", label: I18n.tr("Snooze"), tone: "neutral", run: () => Clock.snooze() }
            ]
        },
        Activity {
            key: "recording"
            enabled: root.settings.recording
            live: Recording.active
            width: Tokens.islandActivityRecordingWidth
            leading: "dot"
            text: Recording.text
            textColor: Colors.on.island
            title: I18n.tr("Recording")
            subtitle: Recording.text
            subtitleMono: true
            value: Recording.text
            actions: [{ icon: "stop", label: I18n.tr("Stop recording"), tone: "error", run: () => Recording.stop() }]
        },
        Activity {
            key: "screenShare"
            enabled: root.settings.screenShare
            live: Privacy.sharing
            icon: "screen_share"
            text: Privacy.screenApps[0] ?? I18n.tr("Sharing")
            textMono: false
            textColor: Colors.on.island
            title: I18n.tr("Sharing your screen")
            subtitle: Privacy.screenApps.join(", ")
        },
        Activity {
            key: "micCamera"
            enabled: root.settings.micCamera
            live: Privacy.micActive || Privacy.cameraActive
            icon: Privacy.cameraActive ? "videocam" : "mic"
            text: (Privacy.cameraActive ? Privacy.cameraApps : Privacy.micApps)[0] ?? I18n.tr("In use")
            textMono: false
            textColor: Colors.on.island
            title: Privacy.cameraActive && Privacy.micActive ? I18n.tr("Camera and microphone in use")
                : Privacy.cameraActive ? I18n.tr("Camera in use") : I18n.tr("Microphone in use")
            subtitle: [...new Set(Privacy.cameraApps.concat(Privacy.micApps))].join(", ")
        },
        Activity {
            key: "batteryLow"
            enabled: root.settings.battery
            live: Battery.low
            icon: "battery_alert"
            iconColor: Colors.error
            text: Battery.percent
            textColor: Colors.error
            title: Battery.critical ? I18n.tr("Battery critically low") : I18n.tr("Battery low")
            subtitle: Battery.percent + (Battery.powerSaver ? " · Power saver on" : "")
            value: Battery.percent
            actions: Battery.powerSaverAvailable && !Battery.powerSaver
                ? [{ icon: "energy_savings_leaf", label: I18n.tr("Turn on power saver"), tone: "accent", run: () => Battery.usePowerSaver() }]
                : []
        },
        Activity {
            key: "charging"
            enabled: root.settings.battery
            notice: true
            live: Battery.chargingNotice
            icon: "bolt"
            text: Battery.percent
            title: I18n.tr("Charging")
            subtitle: Battery.percent
            value: Battery.percent
        },
        Activity {
            key: "bluetooth"
            enabled: root.settings.bluetooth
            notice: true
            live: BluetoothNotice.showing
            icon: BluetoothNotice.icon
            text: BluetoothNotice.hasBattery ? `${Math.round(BluetoothNotice.battery * 100)}%` : I18n.tr("Connected")
            textMono: BluetoothNotice.hasBattery
            textColor: BluetoothNotice.hasBattery ? Colors.islandAccent : Colors.on.island
            title: BluetoothNotice.name
            subtitle: I18n.tr("Connected") + (BluetoothNotice.hasBattery ? ` · ${Math.round(BluetoothNotice.battery * 100)}%` : "")
        },
        Activity {
            key: "event"
            enabled: root.settings.event
            live: Calendar.soon !== null
            icon: "event"
            text: Calendar.soon ? Calendar.startsIn(Calendar.soon) : ""
            textMono: false
            title: Calendar.soon?.title ?? ""
            subtitle: Calendar.soon ? Calendar.startsIn(Calendar.soon) + (Calendar.soon.location ? " · " + Calendar.soon.location : "") : ""
            actions: [{ icon: "calendar_month", label: I18n.tr("Open calendar"), tone: "accent", run: () => Actions.run("calendar") }]
        },
        Activity {
            key: "coral"
            enabled: root.settings.coral
            live: Coral.busy || Coral.unread
            icon: Coral.busy ? "more_horiz" : "chat"
            text: Coral.status === "thinking" ? I18n.tr("Thinking") : Coral.status === "replying" ? I18n.tr("Replying") : I18n.tr("Replied")
            textMono: false
            textColor: Coral.busy ? Colors.on.islandVariant : Colors.islandAccent
            title: "Coral"
            subtitle: {
                const last = Coral.messages[Coral.messages.length - 1];
                return last && last.role === "assistant" && last.text !== "" ? last.text.replace(/\s+/g, " ").slice(0, 80) : text;
            }
            actions: [{ icon: "forum", label: I18n.tr("Open Coral"), tone: "accent", run: () => root.open("coral") }]
        },
        Activity {
            key: "focus"
            enabled: root.settings.focus
            live: Focus.active
            icon: Focus.phase === "focus" ? "self_improvement" : "local_cafe"
            text: Focus.text
            textColor: Focus.paused ? Colors.on.islandVariant : Colors.islandAccent
            title: Focus.phase === "focus" ? I18n.tr("Focus") + (Notifications.dnd ? " · Do not disturb" : "") : I18n.tr("Break")
            subtitle: Focus.text + (Focus.paused ? " · Paused" : "")
            subtitleMono: true
            value: Focus.text
            actions: [
                { icon: Focus.paused ? "play_arrow" : "pause", label: Focus.paused ? I18n.tr("Resume") : I18n.tr("Pause"), tone: "accent", run: () => Focus.toggle() },
                { icon: "stop", label: I18n.tr("End session"), tone: "neutral", run: () => Focus.stop() }
            ]
        },
        Activity {
            key: "progress"
            enabled: root.settings.progress
            live: Notifications.inProgress.length > 0
            readonly property var n: Notifications.inProgress[0] ?? null
            icon: "downloading"
            text: n ? `${Math.round(Number(n.hints.value))}%` : ""
            title: n ? (n.summary || n.appName) : ""
            subtitle: n ? `${n.appName} · ${Math.round(Number(n.hints.value))}%` : ""
            value: text
        },
        Activity {
            key: "timer"
            enabled: root.settings.timer
            live: Countdown.active
            width: Tokens.islandActivityTimerWidth
            icon: "timer"
            // The soonest shows; the others count in a badge.
            badge: Countdown.count > 1 ? "+" + (Countdown.count - 1) : ""
            text: Countdown.text
            textColor: Countdown.paused ? Colors.on.islandVariant : Colors.islandAccent
            title: Countdown.label + (Countdown.count > 1 ? " · " + I18n.tr("%1 more", Countdown.count - 1) : "")
            subtitle: Countdown.text + (Countdown.paused ? " · Paused" : "")
            subtitleMono: true
            value: Countdown.text
            actions: [
                { icon: Countdown.paused ? "play_arrow" : "pause", label: Countdown.paused ? I18n.tr("Resume timer") : I18n.tr("Pause timer"), tone: "accent", run: () => Countdown.toggle() }
            ].concat(Countdown.paused ? [{ icon: "close", label: I18n.tr("Cancel timer"), tone: "neutral", run: () => Countdown.cancel() }] : [])
        },
        Activity {
            key: "stopwatch"
            enabled: root.settings.stopwatch
            live: Stopwatch.active
            icon: "timer_play"
            text: Stopwatch.text
            textColor: Stopwatch.running ? Colors.islandAccent : Colors.on.islandVariant
            title: Stopwatch.laps.length > 0 ? I18n.tr("Stopwatch · Lap %1", Stopwatch.laps.length + 1) : I18n.tr("Stopwatch")
            subtitle: Stopwatch.text + (Stopwatch.running ? "" : " · Paused")
            subtitleMono: true
            value: Stopwatch.text
            actions: (Stopwatch.running
                    ? [{ icon: "pause", label: I18n.tr("Pause stopwatch"), tone: "accent", run: () => Stopwatch.pause() },
                       { icon: "flag", label: I18n.tr("Lap"), tone: "neutral", run: () => Stopwatch.lap() }]
                    : [{ icon: "play_arrow", label: I18n.tr("Resume stopwatch"), tone: "accent", run: () => Stopwatch.start() },
                       { icon: "restart_alt", label: I18n.tr("Reset stopwatch"), tone: "neutral", run: () => Stopwatch.reset() }])
        },
        Activity {
            key: "media"
            enabled: root.settings.media
            live: Media.playing
            width: Tokens.islandActivityMediaWidth
            leading: "art"
            trailing: "waveform"
            title: Media.title
            subtitle: Media.artist
            actions: [{ icon: Media.playing ? "pause" : "play_arrow", label: Media.playing ? I18n.tr("Pause") : I18n.tr("Play"), tone: "accent", run: () => Media.togglePlaying() }]
        },
        // The next alarm, within alarm-soon.
        Activity {
            key: "alarmSoon"
            enabled: root.settings.alarm
            live: Clock.nextAlarm !== null && Clock.nextAlarm.next - Clock.now <= Tokens.alarmSoon && Clock.ringing === null
            icon: "alarm"
            text: Clock.nextAlarm ? Clock.timeText(Clock.nextAlarm.hour, Clock.nextAlarm.minute) : ""
            title: Clock.nextAlarm?.label || I18n.tr("Alarm")
            subtitle: Clock.nextAlarm ? I18n.tr("In ") + Clock.until(Clock.nextAlarm.next) : ""
            actions: [{ icon: "alarm_off", label: I18n.tr("Turn this alarm off"), tone: "neutral", run: () => Clock.setAlarm(Clock.nextAlarm.id, { on: false }) }]
        },
        Activity {
            key: "keepAwake"
            enabled: root.settings.keepAwake
            live: KeepAwake.active
            icon: "coffee"
            text: KeepAwake.text
            textMono: KeepAwake.until > 0
            title: I18n.tr("Keeping awake")
            subtitle: KeepAwake.until > 0 ? I18n.tr("%1 left", KeepAwake.text) : I18n.tr("Until you turn it off")
            value: KeepAwake.until > 0 ? KeepAwake.text : ""
            actions: [{ icon: "close", label: I18n.tr("Stop keeping awake"), tone: "neutral", run: () => KeepAwake.disable() }]
        }
    ]

    // Dev aid: `qs -p ./reef ipc call island simulate <key>` toggles an activity on
    // with whatever values its service has, to check how it looks.
    property var simulated: ({})
    function simulate(key) {
        const s = Object.assign({}, simulated);
        s[key] = !s[key];
        simulated = s;
    }

    readonly property var liveActivities: all.filter(a => a.enabled && (a.live || !!simulated[a.key]))
    // Keys of the live activities, in priority order.
    readonly property var activities: liveActivities.map(a => a.key)

    function byKey(key) {
        return all.find(a => a.key === key) ?? null;
    }
    function isActivity(key) {
        return all.some(a => a.key === key);
    }

    // ── the Island as the Pearl ─────────────────────────────────
    // Each monitor's Island tells where its body is (screen coordinates), so the Pearl
    // can grow out of it (power actions, lock screen) and fold back into it.
    property var _bodies: ({})
    function registerBody(screen, rect) {
        _bodies[screen] = rect;
    }
    function unregisterBody(screen, rect) {
        if (_bodies[screen] === rect)
            delete _bodies[screen];
    }
    // { x, y, w, h }; the resting Island when there's none on that monitor.
    function bodyRect(screen, screenWidth) {
        const f = _bodies[screen];
        return f ? f() : { x: (screenWidth - Tokens.islandCollapsedWidth) / 2, y: Tokens.space2, w: Tokens.islandCollapsedWidth, h: Tokens.islandCollapsedHeight };
    }
    // The monitor whose Island is out being the Pearl (the power actions): it hides there
    // until the Pearl has folded back into it.
    property string pearlScreen: ""

    // ── the Notch in a top bar ──────────────────────────────────
    // A Notch on a monitor whose bar is on top sits in the bar's line: it tells the bar how
    // wide it is at rest (its resting or activity width), and the bar's center zone splits
    // around it (Bar.qml). { screen: width }; missing or 0 = no notch in the bar there.
    // ── the Island in a top bar's line ──────────────────────────
    // Each bar component along the top reports the spans its cays take at rest ([x0, x1],
    // screen coordinates), so the Island can sit in the bar's line where none is in its way.
    property var topSpans: ({})
    function setTopSpans(key, screen, spans) {
        const old = topSpans[key];
        if (old && old.screen === screen && JSON.stringify(old.spans) === JSON.stringify(spans))
            return;
        const all = Object.assign({}, topSpans);
        if (spans.length === 0)
            delete all[key];
        else
            all[key] = { screen: screen, spans: spans };
        topSpans = all;
    }
    function topSpansOn(screen) {
        const out = [];
        for (const k in topSpans)
            if (topSpans[k].screen === screen)
                for (const s of topSpans[k].spans)
                    out.push(s);
        return out;
    }

    property var notchSlots: ({})
    function setNotchSlot(screen, w, place, span) {
        const side = w > 0 && (place === "left" || place === "right") ? { place: place, x0: Math.round(span[0]), x1: Math.round(span[1]) } : null;
        const sw = side ? 0 : w;
        if ((notchSlots[screen] ?? 0) !== sw) {
            const s = Object.assign({}, notchSlots);
            if (sw > 0)
                s[screen] = sw;
            else
                delete s[screen];
            notchSlots = s;
        }
        if (JSON.stringify(notchSides[screen] ?? null) !== JSON.stringify(side)) {
            const s = Object.assign({}, notchSides);
            if (side)
                s[screen] = side;
            else
                delete s[screen];
            notchSides = s;
        }
    }
    // Where each monitor's Island rests (Island placement): { screen: { place, line, below, fallback } }.
    property var places: ({})
    function setPlace(screen, p) {
        if (!screen || JSON.stringify(places[screen] ?? null) === JSON.stringify(p))
            return;
        const s = Object.assign({}, places);
        s[screen] = p;
        places = s;
    }
    // A notch at Left or Right in a top bar: { screen: { place, x0, x1 } } (screen coordinates):
    // that end of the bar's line is its (Bar.qml).
    property var notchSides: ({})

    // The one the user put on the main Island by swapping; forgotten when it ends.
    property string preferred: ""

    // Shown on the main Island: the preferred one if it's live, else the highest priority.
    readonly property string activity: activities.includes(preferred) ? preferred : (activities[0] ?? "")
    // Shown in the pill below it: the next one in priority order.
    readonly property string secondaryActivity: activities.find(a => a !== activity) ?? ""

    // Put the secondary activity on the main Island.
    function swap() {
        if (secondaryActivity !== "")
            preferred = secondaryActivity;
    }

    readonly property var tabs: [
        { id: "now", icon: "graphic_eq", label: I18n.tr("Now") },
        { id: "shelf", icon: "inventory_2", label: I18n.tr("Shelf") },
        { id: "clipboard", icon: "content_paste", label: I18n.tr("Clipboard") },
        { id: "tools", icon: "widgets", label: I18n.tr("Tools") },
        { id: "coral", icon: "", label: "Coral" }
    ]
    // Tabs that exist so far; the others run their (stub) action.
    readonly property var builtTabs: ["now", "shelf", "clipboard", "tools", "coral"]

    // `tab` may also name a tool ("emoji", Super+.): the Tools tab opens on it.
    function open(tab, screen) {
        if (["calculator", "emoji", "color", "screenshot", "record"].includes(tab)) {
            toolsPage = tab;
            tab = "tools";
        }
        if (tab && !builtTabs.includes(tab)) {
            Actions.run(tab);
            return;
        }
        root.tab = tab || "now";
        // On a monitor whose Island is off, the first monitor that shows one.
        screenName = Monitors.showing("island", screen) || screen || Monitors.focused;
        expanded = true;
    }

    function close() {
        expanded = false;
    }

    function toggle(screen) {
        if (expanded)
            close();
        else
            open("now", screen);
    }

    // The monitor it was open on (or the Pearl was out on) was unplugged.
    Connections {
        target: Monitors
        function onNamesChanged() {
            if (root.expanded && !Monitors.has(root.screenName))
                root.close();
            if (root.pearlScreen !== "" && !Monitors.has(root.pearlScreen))
                root.pearlScreen = "";
        }
    }

    Connections {
        target: Actions
        // Super+I toggles; Super+V / Super+. close only when already on that tab.
        function onIslandRequested(tab) {
            const same = tab === "now" || tab === root.tab || (tab === root.toolsPage && root.tab === "tools");
            root.expanded && same ? root.close() : root.open(tab);
        }
        function onIslandSwapRequested() {
            root.swap();
        }
    }
    // A ringing alarm or timer opens the Island on the focused monitor, and closes it again
    // when it stops (if the Island was opened for it).
    property bool _openedForRing: false
    Connections {
        target: Clock
        function onRingOpened() {
            if (!root.expanded) {
                root.open("now", Monitors.focused);
                root._openedForRing = true;
            }
        }
        function onRingingChanged() {
            if (Clock.ringing === null && root._openedForRing && root.expanded)
                root.close();
            if (Clock.ringing === null)
                root._openedForRing = false;
        }
    }

    // A color was picked from the Tools tab: show it there.
    Connections {
        target: ColorPicker
        function onPicked(c) {
            root.open("color");
            Toasts.show({ text: I18n.tr("%1 copied", ColorPicker.hex(c)), icon: "colorize" });
        }
    }
}
