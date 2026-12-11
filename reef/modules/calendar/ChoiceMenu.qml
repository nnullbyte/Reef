import QtQuick
import qs.theme
import qs.components

// A menu of choices under a button in the event dialog (Repeat, Add a reminder): a context
// menu in choice mode (ContextMenuPopup), the chosen one checked; picking one closes it, as
// do a click outside and Escape. Place it in the dialog's card, with `anchor` its button.
//
//   ChoiceMenu { id: m; anchor: repeatButton; options: [{ value, label, checked }]; onChosen: v => … }
Item {
    id: root

    property Item anchor: null
    property var options: []
    property string label: ""
    readonly property bool open: popup.open
    signal chosen(var value)

    anchors.fill: parent
    z: 20

    function toggle() {
        if (popup.open) {
            popup.hide();
            return;
        }
        popup.show([root.options.map(o => ({ text: o.label, checked: o.checked ? true : undefined, run: () => root.chosen(o.value) }))],
            { beside: root.anchor, side: "below" });
    }

    function close() {
        popup.hide();
    }

    ContextMenuPopup {
        id: popup
        anchors.fill: parent
        Accessible.name: root.label
        onDismissed: root.anchor?.forceActiveFocus()
    }
}
