import QtQuick
import qs.theme
import qs.components
import qs.sdk

// Tea timer: tap to start, the minutes count down, a toast when it's ready.
ReefWidget {
    id: root

    readonly property int minutes: Number(options.minutes ?? 4)
    property real endsAt: 0
    property real now: Date.now()
    readonly property int remaining: endsAt > 0 ? Math.max(0, Math.ceil((endsAt - now) / 1000)) : minutes * 60
    // (Reef.now moves once a minute.)
    Timer {
        interval: 500
        repeat: true
        triggeredOnStart: true
        running: root.endsAt > 0
        onTriggered: root.now = Date.now()
    }

    implicitWidth: Tokens.widgetDateSize
    implicitHeight: Tokens.widgetDateSize
    color: Colors.tertiaryContainer
    Accessible.name: mod.tr("Tea timer, %1 left", label.text)

    onRemainingChanged: if (endsAt > 0 && remaining === 0) {
        endsAt = 0;
        mod.notify(mod.tr("Your tea is ready"));
    }

    Column {
        anchors.centerIn: parent
        Icon {
            anchors.horizontalCenter: parent.horizontalCenter
            name: "emoji_food_beverage"
            filled: root.endsAt > 0
            size: Tokens.iconLg
            color: Colors.on.tertiaryContainer
        }
        StyledText {
            id: label
            anchors.horizontalCenter: parent.horizontalCenter
            style: "headlineSm"
            color: Colors.on.tertiaryContainer
            text: Math.floor(root.remaining / 60) + ":" + String(root.remaining % 60).padStart(2, "0")
        }
    }
    MouseArea {
        anchors.fill: parent
        enabled: root.interactive
        onClicked: root.endsAt = root.endsAt > 0 ? 0 : Date.now() + root.minutes * 60000
    }
}
