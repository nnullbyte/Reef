import QtQuick
import qs.theme
import qs.services

// A password field where each typed character appears as the next M3E shape
// (Shapes.passwordSequence; SURFACES.md → Lock screen). A black pill (`island`).
//
//   PasswordField { onSubmitted: text => Lock.submit(text) }
//
// Each new shape pops up from below, spins in and blooms from a circle into its shape with
// spatial-bouncy while the ones already there stay put (only a small hop ripples through
// them, typing or erasing); erasing takes just the last one away. All of them are the
// field's ink color; with `caret` a blinking caret follows them. fail() plays the
// wrong-password moment (MOTION.md): every shape morphs back to a circle, the row shakes
// ±shake-distance with spatial-fast and the field tints error-container for error-tint,
// then it clears. The text itself is never drawn. A focus scope: giving the field focus
// puts the keyboard in its text, never on the arrow button.
FocusScope {
    id: root

    // A primary ring while focused (dialogs, the greeter; the lock screen has none).
    property bool ring: false
    property bool showSubmit: true
    property real submitSize: Tokens.passwordSubmit
    // From the left edge to the first shape.
    property real contentPadding: Tokens.passwordFieldPadding
    // A blinking caret after the shapes while it has focus (the lock screen's).
    property bool caret: false
    // Space between the shapes.
    property real shapeSpacing: Tokens.space2
    // A pill behind the shapes, as tall as the arrow and inset like it (the lock screen's
    // password backdrop); transparent draws none.
    property color backdropColor: "transparent"
    // Its colors: a black pill by default; the lock screen draws it like a bar cay.
    property color fillColor: Colors.island
    property color inkColor: Colors.on.island
    // The arrow button's corners (radius-md; the lock screen's is round like a cay button).
    property real submitRadius: Tokens.radiusMd
    property string label: I18n.tr("Password")
    property string submitLabel: I18n.tr("Unlock")
    // Checking: typing is held until the answer.
    property bool busy: false
    readonly property alias text: input.text
    readonly property bool failing: _failing
    signal submitted(string text)
    // A character typed (erased false) or erased; the lock screen ticks a sound on it.
    signal keystroke(bool erased)

    implicitWidth: Tokens.passwordFieldWidth
    implicitHeight: Tokens.passwordFieldHeight

    function clear() {
        input.text = "";
    }
    function focusField() {
        input.forceActiveFocus();
    }
    // Types `s` where the caret is (the lock screen hands over the key that woke it).
    function type(s) {
        if (!busy && !_failing)
            input.insert(input.cursorPosition, s);
    }
    function submit() {
        if (input.text === "" || busy || _failing)
            return;
        submitted(input.text);
    }
    function fail() {
        _failing = true;
        shake.kick(Tokens.shakeDistance);
        errorTint.restart();
    }

    property bool _failing: false
    // A character was typed (at = its index) or erased (at = the new length).
    signal rippled(int at)
    property int _length: 0

    Timer {
        id: errorTint
        interval: Tokens.errorTint
        onTriggered: {
            root._failing = false;
            input.text = "";
        }
    }

    ColorSpring {
        id: fill
        spec: Motion.effectsDefault
        target: root._failing ? Colors.errorContainer : root.fillColor
    }

    Rectangle {
        anchors.fill: parent
        radius: Tokens.pill(height)
        color: fill.value
        border.width: root.ring && input.activeFocus ? 2 : 0
        border.color: Colors.primary
    }

    Rectangle {
        visible: root.backdropColor.a > 0
        x: (root.height - root.submitSize) / 2
        anchors.verticalCenter: parent.verticalCenter
        width: (submit.visible ? submit.x - Tokens.spaceHalf : root.width - x) - x
        height: root.submitSize
        radius: Tokens.pill(height)
        color: root._failing ? "transparent" : root.backdropColor
    }

    // The shapes. Long passwords scroll so the newest stays in view.
    Item {
        id: area
        anchors.left: parent.left
        anchors.right: submit.visible ? submit.left : parent.right
        anchors.leftMargin: root.contentPadding
        anchors.rightMargin: submit.visible ? Tokens.space2_5 : root.contentPadding
        anchors.top: parent.top
        anchors.bottom: parent.bottom
        // The field's full height, so hops and bounces aren't cut off.
        clip: true

        Spring {
            id: shake
            spec: Motion.spatialFast
            target: 0
        }

        Row {
            x: Math.min(0, area.width - width) + shake.value
            y: (area.height - Tokens.passwordShape) / 2
            spacing: root.shapeSpacing

            // One entry per character, added and taken at the end, so the shapes already
            // there are kept (a count as the model would rebuild the whole row each time).
            Repeater {
                model: ListModel {
                    id: glyphs
                }

                Item {
                    id: glyph
                    required property int index
                    width: Tokens.passwordShape
                    height: Tokens.passwordShape

                    // Arrives alive: pops up from below, spins into place and blooms from a
                    // circle into its shape, all on spatial-bouncy.
                    Spring {
                        id: pop
                        spec: Motion.spatialBouncy
                    }
                    Spring {
                        id: rise
                        spec: Motion.spatialBouncy
                        target: 0
                    }
                    Spring {
                        id: spin
                        spec: Motion.spatialBouncy
                        target: 0
                    }
                    property bool bloomed: false
                    Component.onCompleted: {
                        rise.snap(Tokens.passwordShape);
                        spin.snap(Tokens.passwordSpin);
                        // After the springs are ready, so the changes animate.
                        Qt.callLater(() => {
                            pop.target = 1;
                            rise.target = 0;
                            spin.target = 0;
                            glyph.bloomed = true;
                        });
                    }

                    // A shape typed or erased nearby: hop, less the further away, in a wave.
                    Timer {
                        id: ripple
                        property int distance: 1
                        onTriggered: rise.kick(-Tokens.passwordHop / distance)
                    }
                    Connections {
                        target: root
                        function onRippled(at) {
                            const d = at - glyph.index;
                            if (d < 1 || d > Tokens.staggerMax)
                                return;
                            ripple.distance = d;
                            ripple.interval = Math.max(1, Motion.stagger(d));
                            ripple.restart();
                        }
                    }

                    ShapeMorph {
                        anchors.fill: parent
                        scale: Math.max(0, pop.value)
                        rotation: spin.value
                        transform: Translate {
                            y: rise.value
                        }
                        spec: Motion.spatialBouncy
                        shape: root._failing || !glyph.bloomed ? "circle" : (Shapes.passwordSequence[glyph.index % Shapes.passwordSequence.length] ?? "circle")
                        color: root.inkColor
                    }
                }
            }

            // The caret, after the last shape: it blinks while the field is waiting.
            Rectangle {
                id: caretBar
                anchors.verticalCenter: parent.verticalCenter
                visible: root.caret && input.activeFocus && !root.busy && !root._failing
                width: Tokens.passwordCaret
                height: Tokens.passwordShape
                radius: Tokens.pill(width)
                color: root.inkColor
                property bool on: true
                opacity: on ? 1 : 0
                Behavior on opacity { MotionAnimation { spec: Motion.effectsFast } }
                Timer {
                    running: caretBar.visible && !Motion.reduceMotion
                    interval: Math.max(1, Qt.styleHints.cursorFlashTime / 2)
                    repeat: true
                    onRunningChanged: caretBar.on = true
                    onTriggered: caretBar.on = !caretBar.on
                }
                Connections {
                    target: input
                    function onTextChanged() { caretBar.on = true; }
                }
            }
        }
    }

    // Takes the typing; invisible (the shapes are the only trace of the text).
    TextInput {
        id: input
        anchors.fill: area
        opacity: 0
        focus: true
        echoMode: TextInput.Password
        readOnly: root.busy || root._failing
        inputMethodHints: Qt.ImhSensitiveData | Qt.ImhNoPredictiveText
        onTextChanged: {
            const n = text.length;
            while (glyphs.count > n)
                glyphs.remove(glyphs.count - 1);
            while (glyphs.count < n)
                glyphs.append({});
            if (n > root._length)
                root.rippled(n - 1);
            else if (n < root._length && n > 0)
                root.rippled(n);
            // Typed or erased by hand (not cleared after a wrong password).
            if (n !== root._length && !root._failing && Math.abs(n - root._length) === 1)
                root.keystroke(n < root._length);
            root._length = n;
        }
        Accessible.role: Accessible.EditableText
        Accessible.name: root.label
        Accessible.passwordEdit: true
        Keys.onReturnPressed: root.submit()
        Keys.onEnterPressed: root.submit()
        Keys.onEscapePressed: event => {
            event.accepted = input.text !== "";
            input.text = "";
        }
    }

    MouseArea {
        anchors.fill: area
        cursorShape: Qt.IBeamCursor
        onClicked: input.forceActiveFocus()
    }

    Item {
        id: submit
        visible: root.showSubmit
        width: root.submitSize
        height: root.submitSize
        anchors.right: parent.right
        anchors.rightMargin: (root.height - height) / 2
        anchors.verticalCenter: parent.verticalCenter
        opacity: root.busy ? Tokens.disabledOpacity : 1

        activeFocusOnTab: true
        Accessible.role: Accessible.Button
        Accessible.name: root.submitLabel
        Keys.onReturnPressed: root.submit()
        Keys.onSpacePressed: root.submit()

        Spring {
            id: corner
            spec: Motion.spatialFast
            target: submitMouse.pressed ? Tokens.radiusSm : root.submitRadius
        }

        Rectangle {
            anchors.fill: parent
            radius: corner.value
            color: Colors.primary
            border.width: submit.activeFocus ? 2 : 0
            border.color: Colors.on.primary
        }
        Icon {
            anchors.centerIn: parent
            name: "arrow_forward"
            size: Tokens.iconMd
            color: Colors.on.primary
        }
        MouseArea {
            id: submitMouse
            anchors.fill: parent
            cursorShape: Qt.PointingHandCursor
            onClicked: root.submit()
        }
    }
}
