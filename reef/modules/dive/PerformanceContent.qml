import QtQuick
import QtQuick.Shapes
import qs.theme
import qs.services
import qs.components

// Dive's Performance card: CPU, GPU and memory, each a label, a sparkline of the last
// readings (stats-history) and its use with the temperature. The stats are read only while
// it shows (SystemStats.hold).
Column {
    id: root
    property bool live: false
    width: parent?.width ?? 0
    spacing: Tokens.space2

    onLiveChanged: live ? SystemStats.hold() : SystemStats.release()
    Component.onDestruction: if (live) SystemStats.release()

    function deg(t) { return Math.round(t) + "°"; }
    readonly property var rows: [
        { key: "cpu", label: I18n.tr("CPU"), value: SystemStats.cpuText + (SystemStats.hasCpuTemp ? " · " + deg(SystemStats.cpuTemp) : ""), show: true },
        { key: "gpu", label: I18n.tr("GPU"), value: [SystemStats.hasGpuUsage ? SystemStats.gpuUsageText : "", SystemStats.hasGpu ? deg(SystemStats.gpuTemp) : ""].filter(s => s).join(" · "), show: SystemStats.hasGpu || SystemStats.hasGpuUsage },
        { key: "memory", label: I18n.tr("Memory"), value: (SystemStats.memUsed / 1048576).toFixed(1) + " GB", show: true }
    ]

    Repeater {
        model: root.rows.filter(r => r.show)
        Row {
            id: stat
            required property var modelData
            width: root.width
            spacing: Tokens.space2_5
            Accessible.role: Accessible.StaticText
            Accessible.name: modelData.label + " " + modelData.value
            StyledText {
                anchors.verticalCenter: parent.verticalCenter
                width: Tokens.diveStatLabel
                style: "labelMd"
                color: Colors.on.surfaceVariant
                text: stat.modelData.label
            }
            Shape {
                id: spark
                anchors.verticalCenter: parent.verticalCenter
                width: parent.width - Tokens.diveStatLabel - Tokens.diveStatValue - parent.spacing * 2
                height: Tokens.diveSparkHeight
                preferredRendererType: Shape.CurveRenderer
                readonly property var values: SystemStats.history[stat.modelData.key] ?? []
                readonly property int slots: SystemStats.historyLength - 1
                ShapePath {
                    strokeColor: Colors.primary
                    strokeWidth: 2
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
                anchors.verticalCenter: parent.verticalCenter
                width: Tokens.diveStatValue
                horizontalAlignment: Text.AlignRight
                style: "monoSm"
                text: stat.modelData.value
            }
        }
    }
}
