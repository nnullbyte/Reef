import QtQuick
import qs.theme
import qs.services

// Coral's mark, Bloom: one soft shape that opens from a pebble into petals and closes again,
// in a gradient that goes round it (SURFACES.md → Coral → The mark). A shader
// (assets/shaders/coralmark.frag) draws it from the poses in Shapes.bloom.
//
//   CoralMark { size: Tokens.iconSm; busy: CoralAgent.running; level: CoralVoice.level }
//
// It drifts at rest, livens up while `busy`, and its petals deepen with `level` (a voice, 0..1).
// coral.mark.motion: always, busy (it comes to rest when Coral does) or never; Reduce motion
// and Performance mode keep it still. coral.mark.colors: rainbow, coral or scheme (the shell's colors).
// `plain` draws it in one color, `plainColor` (a tab that isn't selected).
Item {
    id: root

    property real size: Tokens.iconSm
    property bool busy: false
    property real level: 0
    property bool plain: false
    property color plainColor: Colors.on.surfaceVariant
    property bool onIsland: false       // black behind it: the shell's colors are the Island's accent
    readonly property var options: Config.options.coral?.mark

    implicitWidth: size
    implicitHeight: size
    Accessible.ignored: true

    readonly property var stops: {
        const mode = options?.colors ?? "rainbow";
        if (mode === "scheme")
            return onIsland ? [Colors.islandAccent, Colors.islandAccent, Colors.islandAccent, Colors.islandAccent, Colors.islandAccent]
                : [Colors.primary, Colors.tertiary, Colors.secondary, Colors.tertiary, Colors.primary];
        return Tokens.coralMark[mode] ?? Tokens.coralMark.rainbow;
    }

    // ── time ────────────────────────────────────────────────────
    // In poses: 2.4 is 40% of the way through the third. It starts, and stays when still, open.
    readonly property int _open: 2
    property real _time: _open
    property real _turned: 0            // degrees, the gradient
    readonly property int _index: Math.floor(_time)
    readonly property real _into: _time - _index
    readonly property bool _resting: _index % Shapes.bloom.length === _open && _into < Tokens.coralMarkRest

    readonly property bool _still: Motion.reduceMotion || !Performance.idleMotion || options?.motion === "never"
    readonly property bool _awake: busy || level > 0 || (options?.motion ?? "always") === "always"
    on_StillChanged: if (_still) _time = _open

    Spring {
        id: rate
        spec: Motion.effectsSlow
        target: root.busy ? Tokens.coralMarkBusy : root.level > 0 ? 1 : Tokens.coralMarkIdle
    }
    Spring {
        id: voice
        spec: Motion.spatialFast
        target: Math.max(0, Math.min(1, root.level))
    }
    Spring {
        id: flat
        spec: Motion.effectsFast
        target: root.plain ? 1 : 0
    }
    FrameAnimation {
        running: root.visible && (root.Window.window?.visible ?? true) && !root._still && (root._awake || !root._resting)
        onTriggered: {
            const s = Math.min(frameTime, 0.05) * Motion.speed * rate.value;
            root._time += s * 1000 / Tokens.coralMarkPose;
            root._turned = (root._turned + s * Tokens.coralMarkTurn) % 360;
        }
    }

    ShaderEffect {
        // It rests, then moves on to the next pose, easing both ways.
        readonly property real moved: Math.max(0, (root._into - Tokens.coralMarkRest) / (1 - Tokens.coralMarkRest))
        readonly property var from: Shapes.bloom[root._index % Shapes.bloom.length]
        readonly property var to: Shapes.bloom[(root._index + 1) % Shapes.bloom.length]

        anchors.fill: parent
        fragmentShader: Qt.resolvedUrl("../assets/shaders/coralmark.frag.qsb")
        property real size: width * (root.Screen.devicePixelRatio || 1)
        property real blend: moved < 0.5 ? 4 * moved * moved * moved : 1 - Math.pow(2 - 2 * moved, 3) / 2
        property real rot: ((root._index + blend) % 12) * Math.PI / 6
        property real turn: root._turned * Math.PI / 180
        property real level: voice.value
        property real plain: flat.value
        property vector4d a: Qt.vector4d(from.petals, from.depth, from.base, 0)
        property vector4d b: Qt.vector4d(to.petals, to.depth, to.base, 0)
        property color tint: root.plainColor
        property color c0: root.stops[0]
        property color c1: root.stops[1]
        property color c2: root.stops[2]
        property color c3: root.stops[3]
        property color c4: root.stops[4]
    }
}
