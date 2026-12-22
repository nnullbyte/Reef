import QtQuick
import qs.theme
import qs.components
import qs.sdk

// The same timer as a cay: the cup, and the minutes while it runs.
ReefCay {
    id: root

    property real endsAt: 0
    property real now: Date.now()
    readonly property int remaining: endsAt > 0 ? Math.max(0, Math.ceil((endsAt - now) / 1000)) : 0
    // (Reef.now moves once a minute.)
    Timer {
        interval: 500
        repeat: true
        triggeredOnStart: true
        running: root.endsAt > 0
        onTriggered: root.now = Date.now()
    }
    label: endsAt > 0 ? mod.tr("Tea timer, %1 left", face.text) : mod.tr("Tea timer")
    implicitWidth: row.implicitWidth
    implicitHeight: row.implicitHeight

    onRemainingChanged: if (endsAt > 0 && remaining === 0) {
        endsAt = 0;
        mod.notify(mod.tr("Your tea is ready"));
    }
    onActivated: endsAt = endsAt > 0 ? 0 : Date.now() + 4 * 60000

    Row {
        id: row
        spacing: Tokens.space1
        Icon {
            anchors.verticalCenter: parent.verticalCenter
            name: "emoji_food_beverage"
            size: Tokens.iconSm
            color: Colors.on.surface
        }
        StyledText {
            id: face
            visible: root.endsAt > 0
            anchors.verticalCenter: parent.verticalCenter
            style: "barTitle"
            text: Math.floor(root.remaining / 60) + ":" + String(root.remaining % 60).padStart(2, "0")
        }
    }
}
