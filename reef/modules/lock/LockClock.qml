import QtQuick
import Quickshell
import qs.theme
import qs.services
import qs.components

// The locked stage's clock (SURFACES.md → Lock screen → Locked; lock.clock), after the Pixel's
// lock clocks: four digits, each its own item, tucked into each other. Each style is a type
// style in tokens.json (Lock clock) with its arrangement (`clock`: layout grid or line, how
// far the digits tuck into each other, the second row's step, the rows' stagger, a lean, and
// how they're colored), so only the chosen style's font instance is ever built.
//
//   pixel     heavy, softly round, two over two, tucked and staggered, one tone
//   inflate   puffy and fully round, leaning alternately, two tones alternating
//   metro     tall and condensed; the minutes in on-surface
//   overlap   four big see-through digits overlapping, each its own tone
//   thin      hairline and wide; the minutes in on-surface
//   line      one line
//
// Where a digit tucks over another it casts a soft shadow on it (lock-clock-shadow).
//
// It's alive (all on spatial-bouncy, none with Reduce motion):
//   enter()      the digits fall in one after another (lock-clock-drop), squashing as they land
//   a change     the old digit puffs away (effects-fast) as the new one pops up and hops
//                (lock-clock-hop); the others hop a little, less with distance
//   nudge(n)     one digit hops (typing the password: each character nudges the next one)
//   shake()      a wrong password shakes them, alternately
//   grab         0 → 1 pulls them tighter together (lock-clock-grab): the minimal password
//
//   LockClock { style: "inflate"; tone: "tertiary" }
Item {
    id: root

    property string style: "pixel"
    property string tone: "primary"
    property bool date: true
    property real grab: 0

    readonly property color accent: tone === "secondary" ? Colors.secondary
        : tone === "tertiary" ? Colors.tertiary
        : tone === "neutral" ? Colors.on.surface : Colors.primary
    readonly property color ink: Colors.on.surface

    readonly property string typeStyle: ({
            inflate: "lockClockInflate",
            metro: "lockClockMetro",
            overlap: "lockClockOverlap",
            thin: "lockClockThin",
            line: "lockClockLine"
        })[style] ?? "lockClockPixel"
    readonly property var geo: Type.spec(typeStyle).clock ?? ({ layout: "grid", tuck: 0, row: 0.8, stagger: 0, tilt: 0, tones: "one" })
    readonly property bool line: geo.layout === "line"
    // Settings draws its text larger (the window's textScale); StyledText follows it.
    readonly property real windowScale: QsWindow.window?.textScale ?? 1
    readonly property real em: Type.size(typeStyle) * windowScale
    readonly property real lh: Type.lineHeight(typeStyle) * windowScale
    readonly property bool shadows: geo.tones !== "layers" && geo.tuck < 0

    // "09:41" (12-hour times get their leading zero too, as on the Pixel).
    readonly property var parts: Time.time.split(":")
    readonly property string hours: (parts[0] ?? "").trim().padStart(2, "0")
    readonly property string minutes: (parts[1] ?? "").replace(/\D.*$/, "").padStart(2, "0")
    readonly property string digits: hours.slice(-2) + minutes.slice(0, 2)

    function colorOf(i) {
        switch (geo.tones) {
        case "split":
            return i < 2 ? accent : ink;
        case "alternate":
            return i === 0 || i === 3 ? accent : ink;
        case "layers":
            return [accent, Colors.secondary, Colors.tertiary, ink][i];
        }
        return accent;
    }

    Accessible.role: Accessible.StaticText
    Accessible.name: I18n.tr("Time %1", Time.time) + (date ? ", " + I18n.date(Time.now, "dddd d MMMM") : "")

    implicitWidth: Math.max(dateText.visible ? dateText.implicitWidth : 0, face.width)
    implicitHeight: (dateText.visible ? dateText.height + Tokens.space3 : 0) + face.height

    // ── life ──
    function enter() {
        for (let i = 0; i < 4; i++)
            cells.itemAt(i)?.enter(i);
        dateIn.restartFrom(0);
    }
    function nudge(n) {
        cells.itemAt(((n % 4) + 4) % 4)?.hopBy(0.5);
    }
    function shake() {
        for (let i = 0; i < 4; i++)
            cells.itemAt(i)?.shakeBy(i % 2 ? -1 : 1);
    }
    function _ripple(from) {
        for (let i = 0; i < 4; i++)
            if (i !== from)
                cells.itemAt(i)?.hopBy(0.35 / Math.abs(i - from));
    }

    Spring {
        id: grabbed
        spec: Motion.spatialBouncy
        target: root.grab
    }
    Spring {
        id: dateIn
        spec: Motion.effectsDefault
        target: 1
    }

    // One digit's advance (tabular, so every digit is as wide).
    TextMetrics {
        id: metrics
        font: Type.font(root.typeStyle, null, root.windowScale)
        text: "0"
    }
    TextMetrics {
        id: colonMetrics
        font: Type.font(root.typeStyle, null, root.windowScale)
        text: ":"
    }
    readonly property real dw: metrics.advanceWidth
    readonly property real tuck: (geo.tuck - grabbed.value * Tokens.lockClockGrab) * em
    readonly property real stagger: geo.stagger * em
    readonly property real rowStep: geo.row * em
    readonly property real colonW: colonMetrics.advanceWidth

    StyledText {
        id: dateText
        anchors.horizontalCenter: parent.horizontalCenter
        visible: root.date
        style: "lockClockDate"
        color: root.ink
        text: I18n.date(Time.now, "dddd d MMMM")
        opacity: dateIn.value
    }

    Item {
        id: face
        anchors.horizontalCenter: parent.horizontalCenter
        y: dateText.visible ? dateText.height + Tokens.space3 : 0
        width: root.line ? root.dw * 4 + root.colonW + root.tuck * 4 : root.dw * 2 + root.tuck + root.stagger * 2
        height: root.line ? root.lh : root.rowStep + root.lh

        // The colon of the one-line clock, between the hours and the minutes.
        StyledText {
            visible: root.line
            x: root.dw * 2 + root.tuck * 2
            width: root.colonW
            style: root.typeStyle
            color: root.ink
            text: ":"
            opacity: dateIn.value
        }

        Repeater {
            id: cells
            model: 4
            Digit {
                required property int index
                n: index
                ch: root.digits.charAt(index)
                color: root.colorOf(index)
                x: root.line ? index * (root.dw + root.tuck) + (index >= 2 ? root.colonW + root.tuck : 0)
                    : (index < 2 ? root.stagger * 2 : 0) + (index % 2) * (root.dw + root.tuck)
                y: root.line || index < 2 ? 0 : root.rowStep
                lean: root.geo.tilt * (index % 2 ? 1 : -1)
                layerOpacity: root.geo.tones === "layers" ? Tokens.lockClockOverlapOpacity : 1
            }
        }
    }

    // One digit: its shadow on what's under it, the digit, and the one it's replacing.
    component Digit: Item {
        id: d

        property int n: 0
        property string ch: ""
        property color color: root.accent
        property real lean: 0
        property real layerOpacity: 1

        width: root.dw
        height: root.lh
        z: n

        function enter(i) {
            // Further up and later, the later the digit.
            drop.restartFrom(-i * 0.35);
        }
        function hopBy(f) {
            hop.kick(-Tokens.lockClockHop * f);
        }
        function shakeBy(sign) {
            sway.kick(Tokens.shakeDistance * sign);
        }

        Spring {
            id: drop
            spec: Motion.spatialBouncy
            target: 1
        }
        Spring {
            id: hop
            spec: Motion.spatialBouncy
            target: 0
        }
        Spring {
            id: sway
            spec: Motion.spatialFast
            target: 0
        }
        Spring {
            id: pop
            spec: Motion.spatialBouncy
            target: 1
        }
        Spring {
            id: puff
            spec: Motion.effectsFast
            target: 0
        }

        property string _cur: ""
        property string _old: ""
        Component.onCompleted: _cur = ch
        onChChanged: {
            if (_cur !== "" && _cur !== ch) {
                _old = _cur;
                puff.restartFrom(1);
                pop.restartFrom(0.5);
                hopBy(1);
                root._ripple(n);
            }
            _cur = ch;
        }

        readonly property real fall: Tokens.lockClockDrop * root.em
        // Stretched while it moves, squashed as it turns back (volume kept).
        readonly property real squash: Tokens.pearlSquash
            * Math.tanh((hop.velocity + drop.velocity * fall) / (Math.sqrt(Motion.spatialBouncy.stiffness) * Tokens.lockClockHop))

        opacity: Math.max(0, Math.min(1, drop.value * 1.6)) * layerOpacity
        visible: opacity > 0.01
        transform: [
            Translate {
                x: sway.value
                y: hop.value - (1 - drop.value) * d.fall
            },
            Scale {
                origin.x: d.width / 2
                origin.y: d.height
                xScale: 1 / (1 + d.squash)
                yScale: 1 + d.squash
            },
            Rotation {
                origin.x: d.width / 2
                origin.y: d.height / 2
                angle: d.lean
            }
        ]

        StyledText {
            visible: root.shadows
            x: -Tokens.lockClockShadow
            y: -Tokens.lockClockShadow / 2
            style: root.typeStyle
            color: Qt.alpha(Colors.scrim, Tokens.lockClockShadowOpacity)
            text: d.ch
            font.features: ({ tnum: 1 })
            scale: pop.value
        }
        StyledText {
            style: root.typeStyle
            color: d.color
            text: d.ch
            font.features: ({ tnum: 1 })
            scale: pop.value
            transformOrigin: Item.Bottom
        }
        StyledText {
            visible: puff.value > 0.01
            style: root.typeStyle
            color: d.color
            text: d._old
            font.features: ({ tnum: 1 })
            opacity: puff.value
            scale: 1 + (1 - puff.value) * 0.3
        }
    }
}
