import QtQuick
import qs.theme
import qs.components

// A small menu under a button in the event dialog (Repeat, Add a reminder): a
// surface-container-highest card of ListRows; a click outside or Escape closes it.
// Place it in the dialog's card, with `anchor` the button it opens under.
//
//   ChoiceMenu { id: m; anchor: repeatButton; options: [{ value, label, checked }]; onChosen: v => … }
Item {
    id: root

    property Item anchor: null
    property var options: []
    property string label: ""
    property bool open: false
    signal chosen(var value)

    anchors.fill: parent
    visible: open
    z: 20

    function toggle() {
        open = !open;
        if (open)
            Qt.callLater(() => rows.itemAt(0)?.forceActiveFocus());
    }

    MouseArea {
        anchors.fill: parent
        onClicked: root.open = false
    }
    Rectangle {
        id: card
        readonly property point at: root.anchor ? root.anchor.mapToItem(root, 0, root.anchor.height + Tokens.spaceHalf * 2) : Qt.point(0, 0)
        x: Math.min(at.x, root.width - width - Tokens.space2)
        y: Math.min(at.y, root.height - height - Tokens.space2)
        width: Math.max(Tokens.calendarDialogWidth / 2, column.implicitWidth)
        height: column.implicitHeight + Tokens.space2 * 2
        radius: Tokens.radiusLg
        color: Colors.surfaceContainerHighest
        Accessible.role: Accessible.PopupMenu
        Accessible.name: root.label
        Keys.onEscapePressed: root.open = false

        Column {
            id: column
            x: Tokens.space2
            y: Tokens.space2
            width: parent.width - Tokens.space2 * 2
            spacing: Tokens.spaceHalf
            Repeater {
                id: rows
                model: root.options
                ListRow {
                    required property var modelData
                    width: column.width
                    icon: modelData.checked ? "check" : ""
                    title: modelData.label
                    activeFocusOnTab: true
                    Keys.onEscapePressed: root.open = false
                    onClicked: {
                        root.open = false;
                        root.chosen(modelData.value);
                    }
                }
            }
        }
    }
}
