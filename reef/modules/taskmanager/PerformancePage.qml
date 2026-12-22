import QtQuick
import qs.theme
import qs.services
import qs.components

// Task Manager → Performance: the devices on cards down the left (CPU, Memory, Disk,
// Network, GPU when there is one), each with its reading and a small graph; the selected
// one fills the right with a big graph (taskman-history readings) and its details on a
// card under it. Up and Down pick a device.
FocusScope {
    id: root

    readonly property string subtitle: I18n.tr("Up %1", TaskManager.uptimeText(TaskManager.uptime))
    property string device: "cpu"

    readonly property var devices: [
        { id: "cpu", icon: "memory", label: I18n.tr("CPU"), value: Math.round(SystemStats.cpu * 100) + "%" + (SystemStats.hasCpuTemp ? " · " + SystemStats.cpuTempText : ""), values: TaskManager.history.cpu, show: true },
        { id: "memory", icon: "memory_alt", label: I18n.tr("Memory"), value: SystemStats.memText + " (" + SystemStats.memPercentText + ")", values: TaskManager.history.memory, show: true },
        { id: "disk", icon: "hard_drive", label: I18n.tr("Disk"), value: TaskManager.rate(TaskManager.diskRead + TaskManager.diskWrite), values: TaskManager.history.disk, show: true },
        { id: "network", icon: "lan", label: I18n.tr("Network"), value: "↓ " + TaskManager.rate(SystemStats.rxRate) + " ↑ " + TaskManager.rate(SystemStats.txRate), values: TaskManager.history.netRx, second: TaskManager.history.netTx, max: 0, show: true },
        { id: "gpu", icon: "developer_board", label: I18n.tr("GPU"), value: [SystemStats.hasGpuUsage ? SystemStats.gpuUsageText : "", SystemStats.hasGpu ? SystemStats.gpuText : ""].filter(s => s).join(" · "), values: TaskManager.history.gpu, show: SystemStats.hasGpu || SystemStats.hasGpuUsage }
    ].filter(d => d.show)
    readonly property var current: devices.find(d => d.id === device) ?? devices[0]

    function details(id) {
        switch (id) {
        case "cpu": return [
            [I18n.tr("Utilization"), Math.round(SystemStats.cpu * 100) + "%"],
            [I18n.tr("Temperature"), SystemStats.cpuTempText],
            [I18n.tr("Processes"), String(TaskManager.processCount)],
            [I18n.tr("Threads"), String(TaskManager.threadCount)],
            [I18n.tr("Logical processors"), String(TaskManager.cpuThreads || "–")],
            [I18n.tr("Up time"), TaskManager.uptimeText(TaskManager.uptime)]
        ];
        case "memory": return [
            [I18n.tr("In use"), SystemStats.memUsedText],
            [I18n.tr("Available"), ((SystemStats.memTotal - SystemStats.memUsed) / 1048576).toFixed(1) + "G"],
            [I18n.tr("Total"), Math.round(SystemStats.memTotal / 1048576) + "G"],
            [I18n.tr("Used"), SystemStats.memPercentText]
        ];
        case "disk": return [
            [I18n.tr("Read"), TaskManager.rate(TaskManager.diskRead)],
            [I18n.tr("Write"), TaskManager.rate(TaskManager.diskWrite)],
            [I18n.tr("Used"), SystemStats.size(SystemStats.diskUsed)],
            [I18n.tr("Capacity"), SystemStats.size(SystemStats.diskTotal)]
        ];
        case "network": return [
            [I18n.tr("Receive"), TaskManager.rate(SystemStats.rxRate)],
            [I18n.tr("Send"), TaskManager.rate(SystemStats.txRate)]
        ];
        case "gpu": return [
            [I18n.tr("Utilization"), SystemStats.gpuUsageText],
            [I18n.tr("Temperature"), SystemStats.hasGpu ? SystemStats.gpuText : "–"]
        ];
        }
        return [];
    }

    focus: true
    Keys.onUpPressed: {
        const i = devices.findIndex(d => d.id === device);
        if (i > 0) { Sounds.click(); device = devices[i - 1].id; }
    }
    Keys.onDownPressed: {
        const i = devices.findIndex(d => d.id === device);
        if (i < devices.length - 1) { Sounds.click(); device = devices[i + 1].id; }
    }

    Flickable {
        anchors.fill: parent
        contentHeight: Math.max(side.height, main.height) + Tokens.appPagePadding
        clip: true
        boundsBehavior: Flickable.StopAtBounds

        Column {
            id: side
            x: Tokens.appPagePadding
            width: Tokens.taskmanDevice
            spacing: Tokens.space2
            Accessible.role: Accessible.List
            Accessible.name: I18n.tr("Devices")
            Repeater {
                model: root.devices
                Rectangle {
                    id: dev
                    required property var modelData
                    readonly property bool current: root.current.id === modelData.id
                    width: side.width
                    height: devCol.height + Tokens.space3 * 2
                    radius: Tokens.radiusCard
                    color: devFill.value
                    ColorSpring {
                        id: devFill
                        target: dev.current ? Colors.secondaryContainer : devHover.hovered ? Colors.surfaceContainerHigh : Colors.surfaceContainer
                    }
                    activeFocusOnTab: true
                    Accessible.role: Accessible.ListItem
                    Accessible.name: modelData.label + ", " + modelData.value
                    Accessible.selected: current
                    Keys.onReturnPressed: root.device = modelData.id
                    Keys.onSpacePressed: root.device = modelData.id
                    border.width: activeFocus ? 2 : 0
                    border.color: Colors.primary
                    Column {
                        id: devCol
                        x: Tokens.space3_5
                        y: Tokens.space3
                        width: parent.width - x * 2
                        spacing: Tokens.space2
                        Row {
                            spacing: Tokens.space2
                            Icon {
                                anchors.verticalCenter: parent.verticalCenter
                                name: dev.modelData.icon
                                color: dev.current ? Colors.on.secondaryContainer : Colors.primary
                            }
                            StyledText {
                                anchors.verticalCenter: parent.verticalCenter
                                style: "titleMdEmphasized"
                                color: dev.current ? Colors.on.secondaryContainer : Colors.on.surface
                                text: dev.modelData.label
                            }
                        }
                        StyledText {
                            width: parent.width
                            elide: Text.ElideRight
                            style: "monoSm"
                            color: dev.current ? Colors.on.secondaryContainer : Colors.on.surfaceVariant
                            text: dev.modelData.value
                        }
                        LineGraph {
                            width: parent.width
                            height: Tokens.taskmanDeviceSpark
                            values: dev.modelData.values
                            second: dev.modelData.second ?? []
                            maximum: dev.modelData.max ?? 1
                            slots: TaskManager.historyLength
                            lineWidth: 1.5
                            radius: Tokens.radiusSm
                        }
                    }
                    HoverHandler {
                        id: devHover
                    }
                    TapHandler {
                        onTapped: {
                            Sounds.click();
                            root.device = dev.modelData.id;
                        }
                    }
                }
            }
        }

        Column {
            id: main
            x: side.x + side.width + Tokens.space6
            width: root.width - x - Tokens.appPagePadding
            spacing: Tokens.space4

            Item {
                width: parent.width
                height: bigTitle.height
                StyledText {
                    id: bigTitle
                    style: "headlineSm"
                    color: Colors.on.surface
                    text: root.current.label
                }
                StyledText {
                    anchors.right: parent.right
                    anchors.baseline: bigTitle.baseline
                    width: parent.width - bigTitle.width - Tokens.space4
                    horizontalAlignment: Text.AlignRight
                    elide: Text.ElideRight
                    style: "bodyMd"
                    color: Colors.on.surfaceVariant
                    text: root.current.id === "cpu" ? TaskManager.cpuModel : root.current.value
                }
            }
            LineGraph {
                width: parent.width
                height: Tokens.taskmanGraph
                values: root.current.values
                second: root.current.second ?? []
                maximum: root.current.max ?? 1
                slots: TaskManager.historyLength
                radius: Tokens.radiusCard
                Accessible.role: Accessible.Graphic
                Accessible.name: I18n.tr("%1 history, %2", root.current.label, root.current.value)
            }
            Card {
                width: parent.width
                title: I18n.tr("Details")
                Grid {
                    width: parent.width
                    columns: 2
                    rowSpacing: Tokens.space3
                    columnSpacing: Tokens.space6
                    Repeater {
                        model: root.details(root.current.id)
                        Column {
                            required property var modelData
                            width: (main.width - Tokens.space3_5 * 2 - Tokens.space6) / 2
                            Accessible.role: Accessible.StaticText
                            Accessible.name: modelData[0] + " " + modelData[1]
                            StyledText {
                                style: "labelMd"
                                color: Colors.on.surfaceVariant
                                text: modelData[0]
                            }
                            StyledText {
                                width: parent.width
                                elide: Text.ElideRight
                                style: "titleMd"
                                color: Colors.on.surface
                                text: modelData[1]
                            }
                        }
                    }
                }
            }
        }
    }
}
