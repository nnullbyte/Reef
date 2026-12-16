import QtQuick
import qs.theme
import qs.services

// Waves of light along the inside of a rounded rectangle (screens/Dictation): the screen's
// edges while dictating or talking to Coral, and Settings' preview. A shader
// (assets/shaders/edgewaves.frag) draws a crisp line, a soft band whose inner edge waves and
// a wide glow, in a gradient of the shell's colors (coral.waves.colors: the scheme, which
// follows the palette or the wallpaper; the wallpaper's own colors; or primary alone) that
// turns slowly. The band grows with `level` (the voice, 0..1) when coral.waves.followVoice.
//
//   EdgeWaves { anchors.fill: parent; radius: Tokens.radiusXl; level: Dictation.level; shown: Dictation.active }
//
// `shown` fades it in and out (effects-default); `size` scales the band for a preview.
Item {
    id: root

    property bool shown: true
    property real level: 0
    property real radius: Tokens.radiusXl
    property real size: 1
    readonly property var options: Config.options.coral?.waves

    readonly property bool _visible: fade.value > 0.004
    visible: _visible

    Spring {
        id: fade
        spec: Motion.effectsDefault
        target: root.shown ? 1 : 0
    }
    // The voice, smoothed so the band breathes rather than jitters.
    Spring {
        id: voice
        spec: Motion.spatialFast
        target: (root.options?.followVoice ?? true) ? Math.max(0, Math.min(1, root.level)) : 0.3
    }

    // The colors, as four stops round the screen.
    readonly property var stops: {
        const mode = options?.colors ?? "scheme";
        if (mode === "one")
            return [Colors.primary, Colors.primary, Colors.primary, Colors.primary];
        if (mode === "wallpaper" && Scheme.seeds.length >= 2) {
            const s = Scheme.seeds;
            return [s[0], s[1], s[2 % s.length], s[3 % s.length]].map(c => Qt.color(c));
        }
        return [Colors.primary, Colors.tertiary, Colors.secondary, Colors.primaryContainer];
    }

    // Each stop springs to a new scheme (effects-default), so a wallpaper change glides.
    ColorSpring {
        id: s0
        target: root.stops[0]
    }
    ColorSpring {
        id: s1
        target: root.stops[1]
    }
    ColorSpring {
        id: s2
        target: root.stops[2]
    }
    ColorSpring {
        id: s3
        target: root.stops[3]
    }

    // Time, at the chosen speed; still with Reduce motion (only the voice moves it then).
    property real _time: 0
    FrameAnimation {
        running: root._visible && !Motion.reduceMotion
        onTriggered: root._time += frameTime * Motion.speed * (0.25 + 1.5 * (root.options?.speed ?? 0.5))
    }

    ShaderEffect {
        anchors.fill: parent
        opacity: fade.value
        fragmentShader: Qt.resolvedUrl("../assets/shaders/edgewaves.frag.qsb")
        property size size: Qt.size(width, height)
        property real radius: root.radius
        property real thickness: Tokens.wavesThickness * root.size * (0.5 + (root.options?.thickness ?? 0.5))
        property real amplitude: Tokens.wavesAmplitude * root.size * 2 * (root.options?.waviness ?? 0.5)
        property real glow: Tokens.wavesGlow * root.size * (0.5 + (root.options?.thickness ?? 0.5))
        property real level: voice.value
        property real time: root._time
        property real turn: root._time * 0.02
        property color c0: s0.value
        property color c1: s1.value
        property color c2: s2.value
        property color c3: s3.value
    }
}
