// Coral's mark, Bloom (components/CoralMark): a pebble that opens into petals. The outline is
// a radius by angle, blended between two poses (petals, depth, base; theme/Shapes.bloom); the
// color goes round it through five stops and evens out toward the middle, with no seam.
// Compile after editing:
//   /usr/lib/qt6/bin/qsb --glsl "100es,120,150" --hlsl 50 --msl 12 -o coralmark.frag.qsb coralmark.frag
#version 440
layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 fragColor;
layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix;
    float qt_Opacity;
    float size;         // px on the screen, for the edge's smoothing
    float blend;        // 0..1, from pose a to pose b
    float rot;          // radians, the petals
    float turn;         // radians, the colors
    float level;        // 0..1, the voice: deeper petals
    float plain;        // 0..1, one color (tint) instead of the gradient
    vec4 a;             // petals, depth, base
    vec4 b;
    vec4 tint;
    vec4 c0;
    vec4 c1;
    vec4 c2;
    vec4 c3;
    vec4 c4;
};

const float TAU = 6.28318530718;

// Round tips and tight valleys, -1..1.
float petal(float x) {
    return 1.0 - 2.0 * pow(max((1.0 - cos(x)) * 0.5, 0.0), 1.7);
}

float outline(float t) {
    float ra = a.z + (a.y + 0.04 * level) * petal(a.x * (t - rot));
    float rb = b.z + (b.y + 0.04 * level) * petal(b.x * (t - rot));
    return min(mix(ra, rb, blend) - 0.06 * level, 1.02);
}

// A stop's share at an angle from it: the first two waves of the circle, which pass exactly
// through all five colors at the rim, the finer one fading first toward the middle.
float share(float d, float h) {
    return (1.0 + 2.0 * h * cos(d) + 2.0 * h * h * cos(2.0 * d)) / 5.0;
}

void main() {
    // The outline's radius 1 is 94% of half the box, so the edge has room.
    vec2 p = (qt_TexCoord0 - 0.5) * 2.0 / 0.94;
    float r = length(p);
    float t = r > 0.0001 ? atan(p.y, p.x) : 0.0;
    float f = outline(t);
    float slope = (outline(t + 0.01) - outline(t - 0.01)) / 0.02;
    float d = (r - f) / sqrt(1.0 + slope * slope / max(r * r, 0.05));
    float px = 2.0 / 0.94 / max(size, 1.0);
    float cover = clamp(0.5 - d / px, 0.0, 1.0);

    float h = smoothstep(0.0, 0.6, r);
    float u = t - turn;
    vec3 col = c0.rgb * share(u, h) + c1.rgb * share(u - TAU * 0.2, h) + c2.rgb * share(u - TAU * 0.4, h)
        + c3.rgb * share(u - TAU * 0.6, h) + c4.rgb * share(u - TAU * 0.8, h);
    col = mix(clamp(col, 0.0, 1.0), tint.rgb, plain);
    fragColor = vec4(col, 1.0) * cover * qt_Opacity;
}
