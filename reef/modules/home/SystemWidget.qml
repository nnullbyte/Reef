import QtQuick
import qs.theme
import qs.services
import qs.components

// System performance home widget (screens/Home): CPU, memory and GPU as mono readouts over
// thin primary meters, on a surface-container-high radius-xl card. Its options pick usage or
// temperature for the CPU and GPU (memory is always its use) and whether the GPU shows.
Rectangle {
    id: root

    readonly property real outlineRadius: radius
    property bool interactive: true
    property var options: ({})
    property string size: "medium"
    readonly property bool temps: options.show === "temperature"
    readonly property bool showGpu: options.gpu !== false && SystemStats.hasGpu

    implicitWidth: Tokens.widgetSystemWidth
    implicitHeight: stats.implicitHeight + Tokens.tilePadding * 2
    radius: Tokens.radiusXl
    color: Colors.surfaceContainerHigh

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

    Accessible.role: Accessible.StaticText
    Accessible.name: I18n.tr("System, CPU %1, memory %2", cpu.value, SystemStats.memText) + (showGpu ? I18n.tr(", GPU %1", gpu.value) : "")

    component Stat: Column {
        id: stat
        property string icon
        property string label
        property string value
        property real fraction
        width: parent.width
        spacing: Tokens.space1

        Item {
            width: parent.width
            height: valueText.implicitHeight
            Row {
                spacing: Tokens.space1
                Icon {
                    anchors.verticalCenter: parent.verticalCenter
                    name: stat.icon
                    size: Tokens.iconXs
                    color: Colors.primary
                }
                StyledText {
                    style: "widgetStat"
                    color: Colors.on.surfaceVariant
                    text: stat.label
                }
            }
            StyledText {
                id: valueText
                anchors.right: parent.right
                style: "widgetStat"
                text: stat.value
            }
        }
        Rectangle {
            id: track
            width: parent.width
            height: Tokens.widgetSystemBar
            radius: Tokens.pill(height)
            color: Colors.surfaceContainerHighest

            Spring {
                id: fill
                spec: Motion.effectsDefault
                // Whole pixels: a reading that moves the fill less than one doesn't
                // start an animation (each start repaints every shell surface).
                readonly property real f: Math.max(0, Math.min(1, stat.fraction))
                target: track.width > 0 ? Math.round(f * track.width) / track.width : f
            }
            Rectangle {
                width: Math.max(height, parent.width * fill.value)
                height: parent.height
                radius: Tokens.pill(height)
                color: Colors.primary
            }
        }
    }

    Column {
        id: stats
        x: Tokens.tilePadding
        // Centered in the footprint (the widget grid may give it more height than it needs).
        y: Math.max(Tokens.tilePadding, (root.height - height) / 2)
        width: parent.width - Tokens.tilePadding * 2
        spacing: Tokens.space3

        Stat {
            id: cpu
            icon: "memory"
            label: I18n.tr("CPU")
            value: root.temps && SystemStats.hasCpuTemp ? SystemStats.cpuTempText : SystemStats.cpuText
            fraction: root.temps && SystemStats.hasCpuTemp ? SystemStats.cpuTemp / 100 : SystemStats.cpu
        }
        Stat {
            icon: "memory_alt"
            label: I18n.tr("RAM")
            value: SystemStats.memText
            fraction: SystemStats.mem
        }
        Stat {
            id: gpu
            visible: root.showGpu
            icon: "developer_board"
            label: I18n.tr("GPU")
            value: !root.temps && SystemStats.hasGpuUsage ? SystemStats.gpuUsageText : SystemStats.gpuText
            fraction: !root.temps && SystemStats.hasGpuUsage ? SystemStats.gpuUsage : SystemStats.gpuTemp / 100
        }
    }
}
