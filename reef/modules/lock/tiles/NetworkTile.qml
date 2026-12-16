import QtQuick
import qs.theme
import qs.services
import qs.components

// The network lock widget: down and up speeds, over bars of the last stats-history readings
// (down in primary-container, rising from the bottom).
LockTile {
    id: root

    readonly property bool reading: live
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

    readonly property var history: SystemStats.rxHistory
    readonly property real peak: Math.max(1, ...history, ...SystemStats.txHistory)

    Accessible.role: Accessible.StaticText
    Accessible.name: I18n.tr("Network, down %1, up %2", SystemStats.rate(SystemStats.rxRate), SystemStats.rate(SystemStats.txRate))

    // The bars, behind.
    Row {
        anchors.bottom: parent.bottom
        anchors.bottomMargin: root.pad
        x: root.pad
        width: parent.width - root.pad * 2
        height: parent.height * 0.45
        spacing: Tokens.spaceHalf
        Repeater {
            model: Tokens.statsHistory
            Rectangle {
                required property int index
                readonly property real v: root.history[index - (Tokens.statsHistory - root.history.length)] ?? 0
                anchors.bottom: parent.bottom
                width: (parent.width - parent.spacing * (Tokens.statsHistory - 1)) / Tokens.statsHistory
                height: Math.max(width, parent.height * v / root.peak)
                radius: Tokens.pill(width)
                color: Colors.primaryContainer
                Behavior on height {
                    MotionAnimation {
                        spec: Motion.spatialDefault
                    }
                }
            }
        }
    }

    Row {
        x: root.pad
        y: root.pad
        spacing: Tokens.space1
        Icon {
            anchors.verticalCenter: parent.verticalCenter
            name: "swap_vert"
            size: Tokens.iconSm
            color: Colors.on.surfaceVariant
        }
        StyledText {
            anchors.verticalCenter: parent.verticalCenter
            style: "labelMd"
            color: Colors.on.surfaceVariant
            text: I18n.tr("Net")
        }
    }
    // Small: under the name; wide: at the right.
    Column {
        x: root.wide ? root.width - width - root.pad : root.pad
        y: root.wide ? root.pad : root.pad + Tokens.iconSm + Tokens.space1
        spacing: 0
        Speed {
            icon: "arrow_downward"
            rate: SystemStats.rxRate
        }
        Speed {
            icon: "arrow_upward"
            rate: SystemStats.txRate
        }
    }

    component Speed: Row {
        id: speed
        property string icon: ""
        property real rate: 0
        spacing: Tokens.spaceHalf
        Icon {
            anchors.verticalCenter: parent.verticalCenter
            name: speed.icon
            size: Tokens.iconXs
            color: Colors.on.surface
        }
        StyledText {
            anchors.verticalCenter: parent.verticalCenter
            style: root.wide ? "titleMd" : "labelMd"
            text: SystemStats.rate(speed.rate)
            font.features: ({ tnum: 1 })
        }
    }
}
