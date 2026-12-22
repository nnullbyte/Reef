import QtQuick
import QtQuick.Shapes
import Quickshell
import qs.theme
import qs.services
import qs.components

// Sonar cay (parts/Cays-New → Sonar): the system's load, one group per metric
// (bar.sonarMetrics: cpu, memory, gpu, temperature), each a mono label, a sparkline of the
// last readings (bar-sonar-spark-*) and the value. On a side edge each is its icon over its
// value. Clicking opens the system monitor: bar.sonarApp, else the first
// known one installed, else the first app in the System + Monitor categories.
// It holds SystemStats while it's built, so the stats are read only while a Sonar is on the
// bar; while it is, the Spotlight's System view stands down (Spotlight.qml).
Cay {
    id: root

    readonly property var metrics: Array.from(Config.options.bar.sonarMetrics).filter(m => m !== "gpu" || SystemStats.hasGpu)
    readonly property var labels: ({ cpu: "CPU", memory: "RAM", gpu: "GPU", temperature: "TEMP" })
    readonly property var spoken: ({ cpu: I18n.tr("Processor"), memory: I18n.tr("Memory"), gpu: I18n.tr("Graphics"), temperature: I18n.tr("Temperature") })
    readonly property var icons: ({ cpu: "memory", memory: "memory_alt", gpu: "developer_board", temperature: "device_thermostat" })
    function value(m) {
        if (m === "cpu")
            return SystemStats.cpuText;
        if (m === "memory")
            return SystemStats.memUsedText;
        if (m === "gpu")
            return SystemStats.hasGpuUsage ? SystemStats.gpuUsageText : SystemStats.gpuText;
        return SystemStats.cpuTempText;
    }

    // The bar reads it as mono text of a steady width, so a digit more or less doesn't resize
    // the cay (a spring, and a repaint of the whole surface each frame).
    function shownValue(m) {
        return vertical ? value(m) : value(m).padStart(m === "memory" || m === "temperature" ? 4 : 3, "\u00a0");
    }

    empty: metrics.length === 0
    leftPadding: vertical ? Tokens.space2_5 : Tokens.cayPadding
    rightPadding: vertical ? Tokens.space2_5 : Tokens.cayPadding
    hoverLayer: true

    // Reads only while it can be seen: not behind the lock (its own tiles read there).
    readonly property bool _reading: !Lock.locked
    property bool _holds: false
    function _syncHold() {
        if (_reading === _holds)
            return;
        _reading ? SystemStats.hold() : SystemStats.release();
        _holds = _reading;
    }
    on_ReadingChanged: _syncHold()
    Component.onCompleted: _syncHold()
    Component.onDestruction: if (_holds) SystemStats.release()

    Grid {
        x: root.vertical ? (parent.width - width) / 2 : 0
        y: root.vertical ? 0 : (parent.height - height) / 2
        columns: root.vertical ? 1 : 99
        spacing: root.vertical ? Tokens.space2_5 : Tokens.space3
        horizontalItemAlignment: Grid.AlignHCenter
        verticalItemAlignment: Grid.AlignVCenter

        Repeater {
            model: root.metrics

            Grid {
                id: metric
                required property string modelData
                columns: root.vertical ? 1 : 3
                spacing: root.vertical ? Tokens.spaceHalf : Tokens.space1
                horizontalItemAlignment: Grid.AlignHCenter
                verticalItemAlignment: Grid.AlignVCenter

                Icon {
                    visible: root.vertical
                    name: root.icons[metric.modelData]
                    size: Tokens.iconXs
                    color: Colors.on.surfaceVariant
                }
                StyledText {
                    visible: !root.vertical
                    style: "monoSm"
                    color: Colors.on.surfaceVariant
                    text: root.labels[metric.modelData]
                }
                // The sparkline: the readings spread across its width, scaled to their own
                // range (at least a tenth) so a quiet line still shows its movement.
                Shape {
                    id: spark
                    visible: !root.vertical
                    width: Tokens.barSonarSparkWidth
                    height: Tokens.barSonarSparkHeight
                    preferredRendererType: Shape.CurveRenderer
                    readonly property var values: SystemStats.history[metric.modelData] ?? []
                    readonly property int slots: SystemStats.historyLength - 1
                    ShapePath {
                        strokeColor: Colors.primary
                        strokeWidth: 1.5
                        fillColor: "transparent"
                        capStyle: ShapePath.RoundCap
                        joinStyle: ShapePath.RoundJoin
                        PathPolyline {
                            path: {
                                const v = spark.values, n = v.length;
                                if (n < 2)
                                    return [Qt.point(0, spark.height - 1), Qt.point(spark.width, spark.height - 1)];
                                const step = spark.width / spark.slots, x0 = spark.width - (n - 1) * step;
                                const hi = Math.max(...v), lo = Math.max(0, Math.min(Math.min(...v), hi - 0.1)), span = Math.max(0.1, hi - lo);
                                return v.map((y, i) => Qt.point(x0 + i * step, 1 + (spark.height - 2) * (1 - (y - lo) / span)));
                            }
                        }
                    }
                }
                StyledText {
                    style: "monoSm"
                    text: root.shownValue(metric.modelData)
                }
            }
        }
    }

    activeFocusOnTab: true
    Accessible.role: Accessible.Button
    Accessible.name: I18n.tr("System monitor. %1", metrics.map(m => spoken[m] + " " + value(m)).join(", "))
    Keys.onReturnPressed: open()
    Keys.onSpacePressed: open()
    // Task Manager's Performance page, unless another monitor is chosen (bar.sonarApp).
    function open() {
        if (Config.options.bar.sonarApp === "") {
            TaskManager.open("performance");
            return;
        }
        const apps = DesktopEntries.applications.values;
        const known = ["io.missioncenter.MissionCenter", "net.nokyan.Resources", "org.gnome.SystemMonitor", "gnome-system-monitor", "org.kde.plasma-systemmonitor", "btop", "htop"];
        const pick = Config.options.bar.sonarApp;
        const e = (pick !== "" ? DesktopEntries.byId(pick) : null)
            ?? known.map(id => DesktopEntries.byId(id)).find(a => a)
            ?? apps.find(a => (a.categories ?? []).includes("Monitor") && (a.categories ?? []).includes("System"));
        if (e)
            Apps.launch(e);
    }

    MouseArea {
        id: mouse
        parent: root
        anchors.fill: parent
        hoverEnabled: true
        cursorShape: Qt.PointingHandCursor
        onClicked: root.open()
    }
}
