import QtQuick
import qs.theme
import qs.services
import qs.components

// A meter lock widget (cpu, memory, temperature, storage, battery): its icon and name at the
// top, and a fill rising from the bottom as high as the reading (springing to each new one),
// the reading in lock-tile-value at the bottom right. Wide and tall ones add a second line
// (the GPU, the amounts, the state).
LockTile {
    id: root

    property string kind: "cpu"

    // Reads only while it shows.
    readonly property bool reading: live && kind !== "battery"
    property bool _held: false
    function _sync() {
        if (reading === _held)
            return;
        _held = reading;
        reading ? SystemStats.hold() : SystemStats.release();
    }
    onReadingChanged: _sync()
    Component.onCompleted: _sync()
    Component.onDestruction: if (_held) SystemStats.release()

    readonly property var info: {
        switch (kind) {
        case "memory":
            return { label: I18n.tr("RAM"), value: SystemStats.mem, text: SystemStats.memPercentText, sub: SystemStats.memText };
        case "temperature":
            return { label: I18n.tr("Temp"), value: SystemStats.hasCpuTemp ? Math.min(1, SystemStats.cpuTemp / 100) : 0, text: SystemStats.hasCpuTemp ? Math.round(SystemStats.cpuTemp) + "°" : "–", sub: SystemStats.hasGpu ? I18n.tr("GPU ") + SystemStats.gpuText : "CPU" };
        case "storage":
            return { label: I18n.tr("Disk"), value: SystemStats.disk, text: Math.round(SystemStats.disk * 100) + "%", sub: SystemStats.size(SystemStats.diskUsed) + " / " + SystemStats.size(SystemStats.diskTotal) };
        case "battery":
            return Battery.present
                ? { label: I18n.tr("Battery"), value: Battery.level, text: Battery.percent, sub: Battery.charging ? I18n.tr("Charging") : Battery.full ? I18n.tr("Full") : I18n.tr("On battery") }
                : { label: I18n.tr("Battery"), value: 0, text: "–", sub: I18n.tr("No battery") };
        }
        return { label: I18n.tr("CPU"), value: SystemStats.cpu, text: SystemStats.cpuText, sub: SystemStats.hasGpuUsage ? I18n.tr("GPU ") + SystemStats.gpuUsageText : "" };
    }
    readonly property bool warn: kind === "battery" ? Battery.low : info.value >= 0.9

    Accessible.role: Accessible.ProgressBar
    Accessible.name: info.label + " " + info.text

    Spring {
        id: level
        spec: Motion.spatialDefault
        // Whole pixels: a reading that moves the fill less than one doesn't start an animation.
        readonly property real f: Math.max(0, Math.min(1, root.info.value))
        target: root.height > 0 ? Math.round(f * root.height) / root.height : f
    }
    readonly property real fillH: root.height * level.value
    readonly property color fillColor: warn ? Colors.errorContainer : Colors.primaryContainer
    readonly property color onFill: warn ? Colors.on.errorContainer : Colors.on.primaryContainer
    // The reading sits on the fill once the fill reaches it.
    readonly property bool onIt: fillH > root.pad + valueText.height * 0.6

    // The fill: the tile's own rounded shape, cut flat at the reading, so it never
    // spills past the tile's corners.
    Item {
        anchors.bottom: parent.bottom
        width: parent.width
        height: root.fillH
        clip: true
        Rectangle {
            anchors.bottom: parent.bottom
            width: root.width
            height: root.height
            radius: root.radius
            color: root.fillColor
        }
    }

    Row {
        x: root.pad
        y: root.pad
        spacing: Tokens.space1
        Icon {
            anchors.verticalCenter: parent.verticalCenter
            name: LockWidgets.icons[root.kind] ?? "memory"
            size: Tokens.iconSm
            color: Colors.on.surfaceVariant
        }
        StyledText {
            anchors.verticalCenter: parent.verticalCenter
            style: "labelMd"
            color: Colors.on.surfaceVariant
            text: root.info.label
        }
    }
    StyledText {
        visible: (root.wide || root.tall) && text !== ""
        anchors.right: parent.right
        anchors.rightMargin: root.pad
        y: root.pad
        style: "labelMd"
        color: Colors.on.surfaceVariant
        text: root.info.sub
    }
    StyledText {
        id: valueText
        anchors.right: parent.right
        anchors.rightMargin: root.pad
        anchors.bottom: parent.bottom
        anchors.bottomMargin: root.pad - Tokens.space1
        style: "lockTileValue"
        color: root.onIt ? root.onFill : Colors.on.surface
        text: root.info.text
        font.features: ({ tnum: 1 })
    }
}
