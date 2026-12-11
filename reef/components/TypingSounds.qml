import QtQuick
import qs.services

// A mechanical key for each character typed into its parent text field (Settings → Sound →
// Typing): put it inside a TextInput or TextEdit. Only edits made while the field has the
// keyboard count, so text the shell sets itself stays quiet; a shorter text is the erase.
//
//   TextInput { TypingSounds {} }
Item {
    id: root

    property Item target: parent
    property int _length: 0
    Component.onCompleted: _length = target?.length ?? 0

    Connections {
        target: root.target
        ignoreUnknownSignals: true
        function onTextChanged() {
            const n = root.target.length;
            if (root.target.activeFocus && !(root.target.readOnly ?? false) && n !== root._length)
                Sounds.keystroke(n < root._length);
            root._length = n;
        }
    }
}
