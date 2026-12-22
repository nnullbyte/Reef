import QtQuick

// Keeps a window mapped for one more frame after `shown` ends, so the window pictures in it
// (WindowThumb) are freed while it can still draw. Left to the window's destruction they
// crash Quickshell 0.3.2 under the basic render loop: there's no GL context by then.
//
//   FrameHold { id: hold; shown: root.open || fade.value > 0.001 }
//   visible: hold.mapped        and unload the pictures when hold.shown is false
Item {
    id: root

    property bool shown: false
    readonly property bool mapped: shown || _held

    property bool _held: false
    onShownChanged: if (shown) _held = true
    Connections {
        target: root._held && !root.shown ? root.Window.window : null
        function onFrameSwapped() {
            Qt.callLater(() => root._held = root.shown);
        }
    }
}
