import QtQuick
import QtQuick.Shapes
import qs.theme
import qs.services

// The visualizer's wide drawing (the Visualizer home widget, the strip under the bar): cava's
// visualizer-wide-bars bands, on nothing (it's see-through), in one of three styles:
//   bars     rounded bars rising from the bottom (or from `anchorEdge`)
//   mirror   bars growing both ways from the middle
//   wave     a soft filled curve: the bands smoothed into their neighbours, traced as a
//            Catmull-Rom curve, easing to rest at both ends, on the slower spatial spring
// Each band springs to its level (spatial-fast for bars, spatial-default for the wave). With the visualizer off, or nothing playing,
// it rests as a low line. It counts as a wide user of Visualizer while it exists.
//
//   VisualizerBars { anchors.fill: parent; style: "bars"; color: Colors.primary }
Item {
    id: root

    property string style: "bars"
    property color color: Colors.primary
    // Colored from the album art (Media.artAccent) instead, when there is art; `color` meanwhile.
    property bool fromArtwork: false
    // The color drawn: crossfades on a theme or track change.
    readonly property color ink: inkSpring.value
    ColorSpring {
        id: inkSpring
        target: root.fromArtwork && Media.artAccent !== "" ? Media.artAccent : root.color
    }
    // Media reads the art's color only while something shows it.
    property bool _artCounted: false
    function _countArt(on) {
        if (on === _artCounted)
            return;
        _artCounted = on;
        Media.artTintUsers += on ? 1 : -1;
    }
    onFromArtworkChanged: _countArt(fromArtwork)
    // Where bars rise from: bottom | top (the strip under a top bar hangs down from it).
    property string anchorEdge: "bottom"
    readonly property int count: Visualizer.wideBars
    readonly property real gap: Tokens.visualizerWideGap
    readonly property real slot: width / count
    readonly property real barWidth: Math.max(1, Math.min(slot - gap, Tokens.visualizerWideBarMax))
    readonly property real rest: 0.06

    Component.onCompleted: {
        _countArt(fromArtwork);
        Visualizer.users++;
        Visualizer.wideUsers++;
    }
    Component.onDestruction: {
        _countArt(false);
        Visualizer.users--;
        Visualizer.wideUsers--;
    }

    Accessible.role: Accessible.Animation
    Accessible.name: I18n.tr("Audio visualizer")

    // The springing levels, read by every style.
    Repeater {
        id: springs
        model: root.count
        Item {
            id: band
            required property int index
            readonly property real level: Visualizer.running ? Math.max(root.rest, Math.min(1, Visualizer.wideLevels[index] ?? 0)) : root.rest
            property alias value: sp.value
            Spring {
                id: sp
                spec: root.style === "wave" ? Motion.spatialDefault : Motion.spatialFast
                target: band.level
            }
        }
    }

    // bars and mirror
    Repeater {
        model: root.style === "wave" ? 0 : root.count
        Rectangle {
            id: bar
            required property int index
            readonly property real v: springs.itemAt(index)?.value ?? root.rest
            x: index * root.slot + (root.slot - width) / 2
            width: root.barWidth
            height: Math.max(Tokens.visualizerWideGap, v * root.height)
            y: root.style === "mirror" ? (root.height - height) / 2 : root.anchorEdge === "top" ? 0 : root.height - height
            radius: Math.min(width / 2, Tokens.radiusXs)
            color: root.ink
        }
    }

    // wave
    Shape {
        anchors.fill: parent
        visible: root.style === "wave"
        preferredRendererType: Shape.CurveRenderer
        ShapePath {
            strokeColor: root.ink
            strokeWidth: 1.5
            fillColor: Qt.alpha(root.ink, Tokens.widgetTrackOpacity * 0.6)
            joinStyle: ShapePath.RoundJoin
            capStyle: ShapePath.RoundCap
            PathPolyline {
                path: root.style === "wave" ? root.wavePoints() : []
            }
        }
    }

    // The wave's outline: each band blended with its neighbours (twice), its peaks kept under
    // the top, eased to rest at both ends, then traced through as a Catmull-Rom curve.
    function wavePoints() {
        const n = count, w = width, h = height, top = anchorEdge === "top";
        let v = [];
        for (let i = 0; i < n; i++)
            v.push(springs.itemAt(i)?.value ?? rest);
        for (let pass = 0; pass < 2; pass++)
            v = v.map((x, i) => 0.25 * (v[i - 1] ?? x) + 0.5 * x + 0.25 * (v[i + 1] ?? x));
        const ys = [rest].concat(v, [rest]).map(x => x * 0.85);
        const xs = [0].concat(v.map((_, i) => (i + 0.5) * w / n), [w]);
        const yOf = y => top ? y * h : h - y * h;
        const pts = [Qt.point(0, top ? 0 : h)];
        const steps = 6;
        for (let i = 0; i < xs.length - 1; i++) {
            const y0 = ys[Math.max(0, i - 1)], y1 = ys[i], y2 = ys[i + 1], y3 = ys[Math.min(ys.length - 1, i + 2)];
            for (let k = 0; k < steps; k++) {
                const t = k / steps, t2 = t * t, t3 = t2 * t;
                const y = 0.5 * (2 * y1 + (-y0 + y2) * t + (2 * y0 - 5 * y1 + 4 * y2 - y3) * t2 + (-y0 + 3 * y1 - 3 * y2 + y3) * t3);
                pts.push(Qt.point(xs[i] + (xs[i + 1] - xs[i]) * t, yOf(Math.max(0, y))));
            }
        }
        pts.push(Qt.point(w, yOf(ys[ys.length - 1])));
        pts.push(Qt.point(w, top ? 0 : h));
        return pts;
    }
}
