import QtQuick
import QtQuick.Shapes
import QtQuick.Particles
import qs.theme
import qs.components
import "../../services/weather.js" as W

// The Weather app's living backdrop (SURFACES.md → Weather → Living backdrop), one stack of
// layers, each off unless the scene needs it:
//   1. the sky: a three-stop gradient from tokens.json → weather.sky, picked by the sun's
//      real elevation at `lat`, `lon` and `at`, grayed by the condition;
//   2. the sun (a disc and a glow that warms and grows near the horizon) or, at night, the
//      moon in its real phase and twinkling stars, hidden behind clouds;
//   3. clouds: three layers (one in Performance mode) drifting at the real wind speed;
//   4. precipitation (QtQuick.Particles): rain slanted by the wind, splashing on the cards'
//      top edges and running down their glass; drizzle; snow in three sizes, settling on
//      the cards (`settled`, which GlassCard draws); sleet; hail;
//   5. fog bands sliding at different speeds;
//   6. lightning: a branching bolt and a flash of the whole sky.
// Changes crossfade: every scene value springs (effects-slow), so particles thin out
// rather than vanish. The pointer moves the layers (parallax), the far ones least.
//
// Particles vs shaders (Phase 5): QtQuick.Particles simulates on the CPU but draws every
// group in one instanced batch, needs no build step and gives each drop a life we can
// end on a card (splashes, settling); per-layer fragment shaders would have to be
// precompiled with qsb and can't know where the cards are without passing them in as
// uniforms. Particles, Shapes and textures rendered once won.
//
// Cost: `running` false stops every frame (hidden, another workspace, locked). `live`
// false (Reduce motion, or Living sky off) makes it a still picture of the same scene.
// `simple` (Performance mode) keeps the sky, sun, moon and one cloud layer, a fifth of the
// particles, no splashes, settling or parallax. `mini` (the sidebar's city rows) draws the
// sky, the sun or moon and the clouds, still.
Item {
    id: root

    // ── inputs ──
    property real lat: 0
    property real lon: 0
    property real at: Date.now()          // the moment shown (ms)
    property string scene: "clear"
    property real windKmh: 10
    property real windDir: 270            // where it blows from (degrees)
    property bool running: true
    property bool live: true
    property bool simple: false
    property bool mini: false
    property bool cardEffects: true
    property bool scrubbing: false        // the hourly strip drives the sky directly
    property point pointer: Qt.point(0, 0)   // -1…1 across the sky, for parallax
    // The cards' rectangles in this item's coordinates: [{ x, y, w, h }].
    property var cards: []
    // Where splashes and drips are drawn (over the cards); this item when unset.
    property Item overlay: null

    // ── outputs ──
    readonly property color shade: shadeSpring.value
    readonly property real settled: _settled
    readonly property bool night: sun.elevation < -4

    readonly property bool animating: running && live && !mini
    readonly property bool particlesOn: !mini && running
    readonly property real particleShare: simple ? 0.2 : 1

    // ── the scene ──
    readonly property var condition: Tokens.weather.conditions[scene] ?? Tokens.weather.conditions["clear"]
    readonly property var sun: W.sun(lat, lon, at)
    readonly property real phase: W.moonPhase(at)
    readonly property real windX: {
        // The wind's sideways share, never so little that clouds stand still.
        const s = -Math.sin(windDir * Math.PI / 180);
        return windKmh * (Math.abs(s) < 0.3 ? (s < 0 ? -0.3 : 0.3) : s);
    }
    readonly property string precip: condition.precip ?? "none"
    readonly property real rate: condition.rate ?? 0

    Spring { id: elevationS; spec: Motion.spatialDefault; target: root.sun.elevation }
    Spring { id: hourAngleS; spec: Motion.spatialDefault; target: root.sun.hourAngle }
    Spring { id: grayS; spec: Motion.effectsSlow; target: root.condition.gray ?? 0 }
    Spring { id: coverS; spec: Motion.effectsSlow; target: root.condition.clouds ?? 0 }
    Spring { id: fogS; spec: Motion.effectsSlow; target: root.condition.fog ?? 0 }
    Spring { id: windS; spec: Motion.effectsSlow; target: root.windX }
    Spring { id: rainRate; spec: Motion.effectsSlow; target: ["rain"].includes(root.precip) ? root.rate : root.precip === "sleet" ? root.rate * 0.5 : 0 }
    Spring { id: drizzleRate; spec: Motion.effectsSlow; target: root.precip === "drizzle" ? root.rate : 0 }
    Spring { id: snowRate; spec: Motion.effectsSlow; target: root.precip === "snow" ? root.rate : root.precip === "sleet" ? root.rate * 0.5 : 0 }
    Spring { id: hailRate; spec: Motion.effectsSlow; target: root.precip === "hail" ? root.rate : 0 }
    // While scrubbing, the sun follows the finger exactly.
    onAtChanged: {
        if (scrubbing) {
            elevationS.jump(sun.elevation);
            hourAngleS.jump(sun.hourAngle);
        }
    }
    Component.onCompleted: {
        // Open on the scene, not a fade into it.
        for (const s of [elevationS, hourAngleS, grayS, coverS, fogS, windS, rainRate, drizzleRate, snowRate, hailRate])
            s.jump(s.target);
        shadeSpring.snap(_shadeTarget);
        _settled = (cardEffects && !simple && condition.settles) ? 1 : 0;
    }

    readonly property real nightness: W.nightness(elevationS.value)
    readonly property var sky: W.skyAt(Tokens.weather.sky, elevationS.value)
    readonly property real grayAmount: grayS.value * (1 - 0.75 * nightness)
    function _grayed(c) {
        return W.hex(W.mix(c, Tokens.weather.gray, grayAmount));
    }
    readonly property color _shadeTarget: condition.shade ? W.hex(W.mix(condition.shade, sky.shade, nightness * 0.4)) : sky.shade
    ColorSpring { id: shadeSpring; spec: Motion.effectsSlow; target: root._shadeTarget }

    readonly property color cloudColor: {
        const c = Tokens.weather.cloud;
        const warm = 1 - W.smooth(2, 14, elevationS.value);
        let base = W.mix(c.day, c.golden, warm * (1 - nightness));
        base = W.mix(W.hex(base), c.night, nightness);
        const dull = W.mix(c.light, c.dark, Math.max(0, Math.min(1, grayS.value - 0.25)));
        const out = W.mix(W.hex(base), W.hex(W.mix(W.hex(dull), c.night, nightness * 0.7)), W.smooth(0.2, 0.5, grayS.value));
        return W.hex(out);
    }

    // ── time: one frame clock for every drift ──
    property real _clock: 0
    property real _drift: 0
    property real _settled: 0
    readonly property bool _settling: cardEffects && !simple && !mini && !!condition.settles && (snowRate.value > 0.05 || precip === "rain")
    FrameAnimation {
        running: root.animating
        onTriggered: {
            const dt = Math.min(frameTime, 0.1);
            root._clock += dt;
            root._drift += dt * windS.value * Tokens.weatherWindScale * Tokens.zoom;
            const goal = root._settling ? 1 : 0;
            if (root._settled !== goal)
                root._settled = Math.max(0, Math.min(1, root._settled + dt * (goal ? Math.max(0.1, root.rate) / 30 : -1 / 8)));
        }
    }
    // A still picture: settled where the scene would leave it.
    on_SettlingChanged: if (!animating) _settled = _settling ? 1 : 0
    onAnimatingChanged: if (!animating) _settled = _settling ? 1 : 0

    // ── parallax ──
    Spring { id: px; spec: Motion.spatialSlow; target: root.simple || root.mini || !root.live ? 0 : root.pointer.x * Tokens.weatherParallax }
    Spring { id: py; spec: Motion.spatialSlow; target: root.simple || root.mini || !root.live ? 0 : root.pointer.y * Tokens.weatherParallax * 0.5 }

    clip: true

    // 1. Sky
    Rectangle {
        anchors.fill: parent
        gradient: Gradient {
            GradientStop { position: 0; color: root._grayed(root.sky.colors[0]) }
            GradientStop { position: 0.55; color: root._grayed(root.sky.colors[1]) }
            GradientStop { position: 1; color: root._grayed(root.sky.colors[2]) }
        }
    }

    // 2. Stars, in three groups twinkling out of step (painted once).
    Item {
        id: stars
        anchors.fill: parent
        readonly property real shown: W.smooth(0.55, 0.95, root.nightness) * (1 - Math.min(1, coverS.value * 1.3))
        visible: shown > 0.01
        x: px.value * 0.15
        Repeater {
            model: 3
            Canvas {
                id: starCanvas
                required property int index
                anchors.fill: parent
                readonly property int count: Math.round(Tokens.weatherStarCount * (root.simple || root.mini ? 0.2 : 1) / 3 * root.width * root.height / 600000)
                onCountChanged: requestPaint()
                onWidthChanged: requestPaint()
                onHeightChanged: requestPaint()
                property real twinkle: 1
                opacity: stars.shown * twinkle
                onPaint: {
                    const ctx = getContext("2d");
                    ctx.reset();
                    let s = 977 + index * 131;
                    const r = () => (s = (s * 16807) % 2147483647) / 2147483647;
                    ctx.fillStyle = "white";
                    for (let i = 0; i < count; i++) {
                        const x = r() * width, y = r() * height * 0.8, d = 0.3 + r() * 1.3;
                        ctx.globalAlpha = 0.35 + r() * 0.65;
                        ctx.beginPath();
                        ctx.arc(x, y, d, 0, Math.PI * 2);
                        ctx.fill();
                    }
                }
                SequentialAnimation on twinkle {
                    running: root.animating && stars.visible
                    loops: Animation.Infinite
                    NumberAnimation { to: 0.35; duration: (2300 + starCanvas.index * 900) / Motion.speed; easing.type: Easing.InOutSine }
                    NumberAnimation { to: 1; duration: (2300 + starCanvas.index * 900) / Motion.speed; easing.type: Easing.InOutSine }
                }
            }
        }
    }

    // 2. Moon
    MoonShape {
        id: moon
        readonly property real size: root.mini ? root.height * 0.28 : Math.max(Tokens.space6, root.width * 0.035) * 2
        width: size
        height: size
        x: root.width * 0.76 - size / 2 + px.value * 0.2
        y: root.height * 0.2 - size / 2 + py.value * 0.2
        phase: root.phase
        south: root.lat < 0
        glow: !root.mini
        opacity: W.smooth(0.4, 0.8, root.nightness) * (1 - 0.85 * Math.min(1, coverS.value * 1.2)) * W.smooth(0.02, 0.12, W.illumination(root.phase))
        visible: opacity > 0.01
    }

    // 2. Sun: a glow that warms and grows near the horizon, and a disc.
    Item {
        id: sunItem
        readonly property real warm: 1 - W.smooth(0, 20, elevationS.value)
        readonly property real glowR: root.width * (0.2 + 0.12 * warm)
        readonly property color glowColor: W.hex(W.mix(Tokens.weather.sun.glow, Tokens.weather.sun.low, warm))
        x: root.width * (0.5 + 0.42 * Math.sin(hourAngleS.value * Math.PI / 180) * (root.lat < 0 ? -1 : 1)) + px.value * 0.2
        y: root.height * (0.88 - 0.75 * Math.max(-0.2, Math.min(1, elevationS.value / 60))) + py.value * 0.2
        opacity: W.smooth(-6, 0, elevationS.value) * (1 - 0.92 * W.smooth(0.5, 1, coverS.value * (0.4 + grayS.value)))
        visible: opacity > 0.01
        Shape {
            x: -sunItem.glowR
            y: -sunItem.glowR
            width: sunItem.glowR * 2
            height: width
            preferredRendererType: Shape.CurveRenderer
            ShapePath {
                strokeWidth: -1
                strokeColor: "transparent"
                fillGradient: RadialGradient {
                    centerX: sunItem.glowR
                    centerY: sunItem.glowR
                    centerRadius: sunItem.glowR
                    focalX: sunItem.glowR
                    focalY: sunItem.glowR
                    GradientStop { position: 0; color: Tokens.weather.sun.disc }
                    GradientStop { position: 0.12; color: Tokens.weather.sun.disc }
                    GradientStop { position: 0.16; color: Qt.rgba(sunItem.glowColor.r, sunItem.glowColor.g, sunItem.glowColor.b, 0.55) }
                    GradientStop { position: 1; color: Qt.rgba(sunItem.glowColor.r, sunItem.glowColor.g, sunItem.glowColor.b, 0) }
                }
                PathAngleArc {
                    centerX: sunItem.glowR
                    centerY: sunItem.glowR
                    radiusX: sunItem.glowR
                    radiusY: sunItem.glowR
                    sweepAngle: 360
                }
            }
        }
    }

    // 3. Clouds: far, middle, near; the near one twice as fast (parallax).
    CloudLayer {
        width: root.width
        height: root.height
        x: px.value * 0.25
        y: py.value * 0.25
        seed: 3
        cover: coverS.value
        color: root.cloudColor
        bandTop: 0.02
        band: coverS.value > 0.8 ? 0.35 : 0.22
        puffScale: 0.9
        offset: root._drift * 0.6
        opacity: 0.75
    }
    CloudLayer {
        visible: !root.simple && coverS.value > 0.01
        width: root.width
        height: root.height
        x: px.value * 0.5
        y: py.value * 0.5
        seed: 11
        cover: Math.max(0, coverS.value * 1.15 - 0.15)
        color: root.cloudColor
        bandTop: 0.12
        band: 0.3
        puffScale: 1.1
        offset: root._drift
        opacity: 0.85
    }
    CloudLayer {
        visible: !root.simple && !root.mini && coverS.value > 0.01
        width: root.width
        height: root.height
        x: px.value
        y: py.value
        seed: 29
        cover: Math.max(0, coverS.value * 1.3 - 0.3)
        color: W.hex(W.mix(root.cloudColor, Tokens.weather.cloud.dark, grayS.value * 0.35))
        bandTop: 0.2
        band: 0.35
        puffScale: 1.25
        offset: root._drift * 2
        opacity: 0.95
    }

    // 6. Lightning: the sky's flash, under the rain.
    Rectangle {
        id: flash
        anchors.fill: parent
        color: Tokens.weather.flash
        opacity: flashSpring.value * 0.32
        visible: opacity > 0.005
    }
    Spring { id: flashSpring; spec: Motion.effectsFast; target: 0 }
    Shape {
        id: bolt
        anchors.fill: parent
        property string path: ""
        opacity: boltSpring.value
        visible: opacity > 0.01 && path !== ""
        preferredRendererType: Shape.CurveRenderer
        ShapePath {
            strokeColor: Tokens.weather.bolt
            strokeWidth: 2.5
            fillColor: "transparent"
            joinStyle: ShapePath.RoundJoin
            capStyle: ShapePath.RoundCap
            PathSvg { path: bolt.path }
        }
    }
    Spring { id: boltSpring; spec: Motion.effectsFast; target: 0 }
    readonly property bool storm: !!condition.lightning && !mini
    Timer {
        id: strike
        running: root.storm && root.running
        repeat: false
        interval: Tokens.weatherLightningInterval * (0.4 + Math.random() * 1.2)
        onTriggered: {
            root._strike(Math.random() < 0.3);
            interval = Tokens.weatherLightningInterval * (0.4 + Math.random() * 1.2);
            start();
        }
    }
    Timer {
        id: fade
        interval: Tokens.weatherLightningPeak
        property bool again: false
        onTriggered: {
            flashSpring.spec = Motion.effectsSlow;
            flashSpring.target = 0;
            boltSpring.spec = Motion.effectsSlow;
            boltSpring.target = 0;
            if (again) {
                again = false;
                twice.start();
            }
        }
    }
    Timer {
        id: twice
        interval: Tokens.weatherLightningPeak * 3
        onTriggered: root._strike(false)
    }
    // A strike: with motion, a bolt and a flash up fast, fading slow; with Reduce motion a
    // slow brightening, no bolt.
    function _strike(again) {
        const still = !live;
        if (!still) {
            let x = width * (0.15 + Math.random() * 0.7), y = height * 0.08;
            let d = `M ${x.toFixed(1)} ${y.toFixed(1)}`;
            const forks = [];
            for (let i = 0; i < 8; i++) {
                x += (Math.random() - 0.5) * width * 0.06;
                y += height * 0.06;
                d += ` L ${x.toFixed(1)} ${y.toFixed(1)}`;
                if (Math.random() < 0.3)
                    forks.push([x, y]);
            }
            for (const [fx, fy] of forks) {
                let ax = fx, ay = fy;
                d += ` M ${ax.toFixed(1)} ${ay.toFixed(1)}`;
                for (let j = 0; j < 3; j++) {
                    ax += (Math.random() - 0.3) * width * 0.04;
                    ay += height * 0.04;
                    d += ` L ${ax.toFixed(1)} ${ay.toFixed(1)}`;
                }
            }
            bolt.path = d;
            boltSpring.spec = Motion.effectsFast;
            boltSpring.target = 1;
        }
        flashSpring.spec = still ? Motion.effectsSlow : Motion.effectsFast;
        flashSpring.target = 1;
        fade.again = again && !still;
        fade.interval = still ? Tokens.weatherLightningPeak * 6 : Tokens.weatherLightningPeak;
        fade.restart();
    }

    // 4. Precipitation
    ParticleSystem {
        id: particles
        anchors.fill: parent
        running: root.particlesOn
        // Reduce motion: run just long enough to fill the sky, then hold still.
        paused: !root.live && warmUp.done
        Timer {
            id: warmUp
            property bool done: false
            interval: 1200
            running: root.particlesOn && !root.live && !done
            onTriggered: done = true
        }
        Connections {
            target: root
            function onSceneChanged() {
                warmUp.done = false;
            }
            function onLiveChanged() {
                warmUp.done = false;
            }
        }

        readonly property real area: root.width * root.height
        readonly property real fall: Tokens.weatherRainSpeed * Tokens.zoom
        readonly property real slant: Math.max(-0.8, Math.min(0.8, windS.value / 60))

        // Rain: a far group (thin, dim, passing behind the cards) and a near one (hitting them).
        ImageParticle {
            groups: ["rainFar", "drizzle"]
            source: Qt.resolvedUrl("../../assets/weather/drop.png")
            color: Tokens.weather.rain
            alpha: 0.35
            colorVariation: 0
            autoRotation: true
            rotation: -90
            entryEffect: ImageParticle.None
        }
        ImageParticle {
            groups: ["rainNear"]
            source: Qt.resolvedUrl("../../assets/weather/drop.png")
            color: Tokens.weather.rain
            alpha: 0.6
            autoRotation: true
            rotation: -90
            entryEffect: ImageParticle.None
        }
        ImageParticle {
            groups: ["snow", "snowNear"]
            source: Qt.resolvedUrl("../../assets/weather/flake.png")
            color: Tokens.weather.snow
            alpha: 0.9
            entryEffect: ImageParticle.Fade
        }
        ImageParticle {
            groups: ["hail"]
            source: Qt.resolvedUrl("../../assets/weather/dot.png")
            color: Tokens.weather.snow
            alpha: 0.85
            entryEffect: ImageParticle.None
        }

        Emitter {
            group: "rainFar"
            enabled: rainRate.value > 0.02
            x: -Math.max(0, particles.slant) * root.height
            width: root.width + Math.abs(particles.slant) * root.height
            y: -Tokens.space8
            height: 1
            emitRate: rainRate.value * particles.area / 4500 * root.particleShare / lifeSpan * 1000
            lifeSpan: root.height / (particles.fall * 0.7) * 1000
            size: Tokens.weatherRainLength * 0.7
            sizeVariation: Tokens.weatherRainLength * 0.2
            velocity: PointDirection { x: particles.fall * 0.7 * particles.slant; y: particles.fall * 0.7; yVariation: particles.fall * 0.1 }
        }
        Emitter {
            group: "rainNear"
            enabled: rainRate.value > 0.02
            x: -Math.max(0, particles.slant) * root.height
            width: root.width + Math.abs(particles.slant) * root.height
            y: -Tokens.space8
            height: 1
            emitRate: rainRate.value * particles.area / 6000 * root.particleShare / lifeSpan * 1000
            lifeSpan: root.height / particles.fall * 1000
            size: Tokens.weatherRainLength
            sizeVariation: Tokens.weatherRainLength * 0.25
            velocity: PointDirection { x: particles.fall * particles.slant; y: particles.fall; yVariation: particles.fall * 0.12 }
        }
        Emitter {
            group: "drizzle"
            enabled: drizzleRate.value > 0.02
            x: -Math.max(0, particles.slant) * root.height
            width: root.width + Math.abs(particles.slant) * root.height
            y: -Tokens.space8
            height: 1
            emitRate: drizzleRate.value * particles.area / 2500 * root.particleShare / lifeSpan * 1000
            lifeSpan: root.height / (particles.fall * 0.45) * 1000
            size: Tokens.weatherRainLength * 0.45
            sizeVariation: Tokens.weatherRainLength * 0.1
            velocity: PointDirection { x: particles.fall * 0.45 * particles.slant * 0.5; y: particles.fall * 0.45; yVariation: particles.fall * 0.05 }
        }
        // Snow in three sizes (sizeVariation), drifting (Wander), a near share settling on cards.
        Emitter {
            group: "snow"
            enabled: snowRate.value > 0.02
            x: -Tokens.space8 - Math.max(0, windS.value) * 4
            width: root.width + Tokens.space8 * 2 + Math.abs(windS.value) * 4
            y: -Tokens.space4
            height: 1
            emitRate: snowRate.value * particles.area / 2600 * root.particleShare / lifeSpan * 1000
            lifeSpan: root.height / (Tokens.weatherSnowSpeed * Tokens.zoom) * 1000
            size: Tokens.weatherFlake
            sizeVariation: Tokens.weatherFlake * 0.6
            velocity: PointDirection { x: windS.value * 1.2; xVariation: Tokens.space4; y: Tokens.weatherSnowSpeed * Tokens.zoom; yVariation: Tokens.weatherSnowSpeed * Tokens.zoom * 0.3 }
        }
        Emitter {
            group: "snowNear"
            enabled: snowRate.value > 0.02
            x: -Tokens.space8 - Math.max(0, windS.value) * 4
            width: root.width + Tokens.space8 * 2 + Math.abs(windS.value) * 4
            y: -Tokens.space4
            height: 1
            emitRate: snowRate.value * particles.area / 5200 * root.particleShare / lifeSpan * 1000
            lifeSpan: root.height / (Tokens.weatherSnowSpeed * Tokens.zoom * 1.3) * 1000
            size: Tokens.weatherFlake * 1.4
            sizeVariation: Tokens.weatherFlake * 0.4
            velocity: PointDirection { x: windS.value * 1.5; xVariation: Tokens.space4; y: Tokens.weatherSnowSpeed * Tokens.zoom * 1.3; yVariation: Tokens.weatherSnowSpeed * Tokens.zoom * 0.3 }
        }
        Wander {
            groups: ["snow", "snowNear"]
            enabled: !root.simple
            xVariance: Tokens.space8
            pace: Tokens.space8
        }
        Emitter {
            group: "hail"
            enabled: hailRate.value > 0.02
            width: root.width
            y: -Tokens.space4
            height: 1
            emitRate: hailRate.value * particles.area / 9000 * root.particleShare / lifeSpan * 1000
            lifeSpan: root.height / (particles.fall * 0.9) * 1000
            size: Tokens.weatherFlake * 0.7
            sizeVariation: Tokens.weatherFlake * 0.3
            velocity: PointDirection { x: particles.fall * 0.9 * particles.slant * 0.5; y: particles.fall * 0.9; yVariation: particles.fall * 0.1 }
        }

        // The cards: near drops and flakes end on a card's top edge; rain splashes there and
        // a few drops run down the glass.
        Repeater {
            // By count, so scrolling moves the zones instead of rebuilding them.
            model: root.cardEffects && !root.simple && !root.mini ? root.cards.length : 0
            Item {
                id: card
                required property int index
                readonly property var modelData: root.cards[index] ?? ({ x: 0, y: -root.height, w: 0, h: 0 })
                Age {
                    system: particles
                    groups: ["rainNear", "snowNear", "hail"]
                    x: card.modelData.x
                    y: card.modelData.y - Tokens.space2
                    width: card.modelData.w
                    height: Tokens.space6
                    lifeLeft: 0
                    advancePosition: false
                }
                Emitter {
                    system: particles
                    group: "splash"
                    enabled: rainRate.value + hailRate.value > 0.05
                    x: card.modelData.x + Tokens.radiusXl / 2
                    y: card.modelData.y - Tokens.spaceHalf
                    width: card.modelData.w - Tokens.radiusXl
                    height: 1
                    emitRate: (rainRate.value + hailRate.value) * card.modelData.w / 12
                    lifeSpan: Tokens.weatherSplashLife
                    size: Tokens.weatherSplash
                    sizeVariation: Tokens.weatherSplash * 0.4
                    velocity: AngleDirection { angle: 270; angleVariation: 55; magnitude: Tokens.space12 * 1.5; magnitudeVariation: Tokens.space6 }
                    acceleration: PointDirection { y: particles.fall * 0.9 }
                }
                Emitter {
                    system: particles
                    group: "drip"
                    enabled: rainRate.value > 0.05
                    x: card.modelData.x + Tokens.radiusXl
                    y: card.modelData.y + Tokens.space1
                    width: card.modelData.w - Tokens.radiusXl * 2
                    height: Math.min(card.modelData.h * 0.3, Tokens.space12)
                    emitRate: rainRate.value * card.modelData.w / 400
                    lifeSpan: Math.min(3000, card.modelData.h * 0.55 / (Tokens.weatherDripSpeed * Tokens.zoom) * 1000)
                    lifeSpanVariation: lifeSpan * 0.3
                    size: Tokens.weatherRainLength * 0.35
                    velocity: PointDirection { y: Tokens.weatherDripSpeed * Tokens.zoom; yVariation: Tokens.weatherDripSpeed * Tokens.zoom * 0.5 }
                }
            }
        }
        // Splashes and drips draw over the cards.
        ImageParticle {
            parent: root.overlay ?? root
            anchors.fill: parent
            system: particles
            groups: ["splash"]
            source: Qt.resolvedUrl("../../assets/weather/dot.png")
            color: Tokens.weather.rain
            alpha: 0.85
            entryEffect: ImageParticle.Scale
        }
        ImageParticle {
            parent: root.overlay ?? root
            anchors.fill: parent
            system: particles
            groups: ["drip"]
            source: Qt.resolvedUrl("../../assets/weather/drop.png")
            color: Tokens.weather.rain
            alpha: 0.55
            autoRotation: true
            rotation: -90
            entryEffect: ImageParticle.Fade
        }
    }

    // 5. Fog: wide soft bands sliding at their own speeds, thicker near the bottom.
    Repeater {
        model: fogS.value > 0.01 ? 4 : 0
        Rectangle {
            id: band
            required property int index
            readonly property color tint: Tokens.weather.fog
            readonly property real speed: (0.3 + index * 0.25) * (index % 2 ? -1 : 1)
            readonly property real span: root.width * 1.6
            width: span
            height: root.height * 0.22
            y: root.height * (0.35 + index * 0.15) + py.value * (0.3 + index * 0.2)
            x: -root.width * 0.3 + Math.sin((root._clock * speed * Tokens.space4 / root.width) + index) * root.width * 0.15 + px.value * (0.3 + index * 0.2)
            radius: Tokens.pill(height)
            opacity: fogS.value * (0.3 + index * 0.12)
            gradient: Gradient {
                GradientStop { position: 0; color: Qt.rgba(band.tint.r, band.tint.g, band.tint.b, 0) }
                GradientStop { position: 0.5; color: band.tint }
                GradientStop { position: 1; color: Qt.rgba(band.tint.r, band.tint.g, band.tint.b, 0) }
            }
        }
    }
}
