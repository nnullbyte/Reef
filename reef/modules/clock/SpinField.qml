import QtQuick
import Quickshell
import qs.theme
import qs.components

// An alarm editor's hour or minute (apps/Clock): two digits in app-numeral on a
// surface-container-highest field, primary-container while focused. Type the number, use
// Up and Down, or scroll; it wraps around.
//
//   SpinField { from: 0; to: 23; value: 7; label: "Hour"; onMoved: v => … }
Item {
    id: root

    property int from: 0
    property int to: 59
    property int value: 0
    property string label: ""
    signal moved(int value)

    implicitWidth: Tokens.clockSpinWidth
    implicitHeight: Tokens.clockSpinHeight

    function step(d) {
        const n = to - from + 1;
        moved(from + (((value - from + d) % n) + n) % n);
    }

    Rectangle {
        anchors.fill: parent
        radius: Tokens.radiusLg
        color: input.activeFocus ? Colors.primaryContainer : Colors.surfaceContainerHighest
        border.width: input.activeFocus ? 2 : 0
        border.color: Colors.primary
    }
    TextInput {
        TypingSounds {}
        id: input
        anchors.fill: parent
        horizontalAlignment: TextInput.AlignHCenter
        verticalAlignment: TextInput.AlignVCenter
        font: Type.font("appNumeral", undefined, QsWindow.window?.textScale ?? 1)
        color: activeFocus ? Colors.on.primaryContainer : Colors.on.surface
        selectionColor: Colors.primary
        selectedTextColor: Colors.on.primary
        maximumLength: 2
        inputMethodHints: Qt.ImhDigitsOnly
        validator: IntValidator { bottom: 0; top: 99 }
        text: (root.value < 10 && root.to > 12 ? "0" : "") + root.value
        activeFocusOnTab: true
        Accessible.role: Accessible.SpinBox
        Accessible.name: root.label
        Accessible.description: String(root.value)
        onActiveFocusChanged: if (activeFocus) selectAll()
        onEditingFinished: {
            const v = parseInt(text);
            if (!isNaN(v) && v >= root.from && v <= root.to)
                root.moved(v);
            text = Qt.binding(() => (root.value < 10 && root.to > 12 ? "0" : "") + root.value);
        }
        Keys.onUpPressed: root.step(1)
        Keys.onDownPressed: root.step(-1)
    }
    WheelHandler {
        acceptedDevices: PointerDevice.Mouse | PointerDevice.TouchPad
        onWheel: event => root.step(event.angleDelta.y > 0 ? 1 : -1)
    }
}
