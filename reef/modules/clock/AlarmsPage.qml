import QtQuick
import qs.theme
import qs.services
import qs.components

// Clock → Alarms: the alarms as cards (AlarmCard), the one being edited open in place. The
// header says when the next one rings; its tool adds one (opened in its editor). A note
// at the end says alarms ring only while the computer is on.
Flickable {
    id: root

    readonly property string subtitle: Clock.nextText
    readonly property string actionText: I18n.tr("Add alarm")
    function action() {
        Clock.editing = Clock.addAlarm();
        Qt.callLater(() => root.contentY = Math.max(0, root.contentHeight - root.height));
    }
    // Escape closes the editor.
    function back() {
        if (Clock.editing === "")
            return false;
        Clock.editing = "";
        return true;
    }

    contentHeight: column.height + Tokens.appPagePadding
    clip: true
    boundsBehavior: Flickable.StopAtBounds

    Column {
        id: column
        x: Tokens.appPagePadding
        width: root.width - Tokens.appPagePadding * 2
        spacing: Tokens.space2_5

        Repeater {
            model: Clock.alarms
            AlarmCard {
                required property var modelData
                width: column.width
                alarm: modelData
                open: Clock.editing === modelData.id
                onOpenRequested: Clock.editing = modelData.id
                onCloseRequested: Clock.editing = ""
            }
        }

        StyledText {
            visible: Clock.alarms.length > 0
            width: parent.width
            topPadding: Tokens.space2
            wrapMode: Text.WordWrap
            style: "bodyMd"
            color: Colors.on.surfaceVariant
            text: I18n.tr("Alarms ring only while the computer is on. They don't wake it from sleep.")
        }
    }

    // On the page itself, not in the scrolled content (which is only as tall as the list).
    EmptyState {
        parent: root
        visible: Clock.alarms.length === 0
        anchors.centerIn: parent
        icon: "alarm"
        text: I18n.tr("No alarms")
    }
}
