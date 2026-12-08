import QtQuick
import QtQuick.Shapes

// One layer of the sky's clouds (Sky): soft round puffs (radial gradients) in a band, laid out
// once from a seed over a tile and repeated twice side by side, so drifting is moving one
// item and wrapping. Each tile is rendered to a texture once (layer) and only redrawn when
// the cover or the color changes. More cover shows more clouds (each cloud fades in on
// its own share of the cover).
Item {
    id: root

    property int seed: 1
    property real cover: 0          // 0–1
    property color color: "white"
    property real bandTop: 0.05         // the band, as fractions of the height
    property real band: 0.25
    property real puffScale: 1      // puff size
    property real offset: 0         // drift, px (any value; wrapped here)
    readonly property real tile: width * 1.5

    clip: false
    visible: cover > 0.01 && opacity > 0

    // Up to nine clouds of five puffs each per tile.
    readonly property var clouds: {
        let s = seed * 7919 + 13;
        const r = () => (s = (s * 16807) % 2147483647) / 2147483647;
        const out = [];
        for (let i = 0; i < 9; i++) {
            const w = (0.18 + r() * 0.22) * puffScale;
            out.push({ x: r(), y: bandTop + r() * band, w: w, a: 0.75 + r() * 0.25 });
        }
        return out;
    }

    Repeater {
        model: 2
        Item {
            id: tileItem
            required property int index
            x: ((root.offset % root.tile) + root.tile) % root.tile - root.tile * (1 - index)
            width: root.tile
            height: root.height
            layer.enabled: true
            layer.smooth: true

            Repeater {
                model: root.clouds
                Item {
                    id: cloud
                    required property var modelData
                    required property int index
                    readonly property real w: modelData.w * root.width
                    x: modelData.x * root.tile
                    y: modelData.y * root.height
                    opacity: Math.max(0, Math.min(1, root.cover * 9 - index)) * modelData.a
                    visible: opacity > 0
                    // Five overlapping round puffs: a low base and two domes.
                    Repeater {
                        model: [[-0.3, 0.1, 0.2], [0, 0.09, 0.25], [0.3, 0.12, 0.19], [-0.12, -0.04, 0.22], [0.14, -0.07, 0.27]]
                        Shape {
                            required property var modelData
                            readonly property real r: cloud.w * modelData[2]
                            x: cloud.w * modelData[0] - r
                            y: cloud.w * modelData[1] - r
                            width: r * 2
                            height: r * 2
                            preferredRendererType: Shape.CurveRenderer
                            ShapePath {
                                strokeWidth: -1
                                strokeColor: "transparent"
                                fillGradient: RadialGradient {
                                    centerX: r
                                    centerY: r
                                    centerRadius: r
                                    focalX: r
                                    focalY: r
                                    GradientStop { position: 0; color: root.color }
                                    GradientStop { position: 0.4; color: Qt.rgba(root.color.r, root.color.g, root.color.b, 0.8) }
                                    GradientStop { position: 1; color: Qt.rgba(root.color.r, root.color.g, root.color.b, 0) }
                                }
                                PathAngleArc {
                                    centerX: r
                                    centerY: r
                                    radiusX: r
                                    radiusY: r
                                    startAngle: 0
                                    sweepAngle: 360
                                }
                            }
                        }
                    }
                }
            }
        }
    }
}
