// Edge waves (components/EdgeWaves; screens/Dictation): a band of light along the inside of
// a rounded rectangle (the screen's corners), its inner edge waving, in a gradient of up to
// four colors that turns slowly around the screen. Three layers: a crisp line at the edge,
// a soft band and a wide glow.
// Compile after editing:
//   /usr/lib/qt6/bin/qsb --glsl "100es,120,150" --hlsl 50 --msl 12 -o edgewaves.frag.qsb edgewaves.frag
#version 440
layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 fragColor;
layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix;
    float qt_Opacity;
    vec2 size;          // px
    float radius;       // the corners, px
    float thickness;    // the band at rest, px
    float amplitude;    // how far the inner edge waves, px
    float glow;         // the glow's reach, px
    float level;        // 0..1, the voice
    float time;         // seconds (scaled by the speed)
    float turn;         // 0..1, where the gradient starts
    vec4 c0;
    vec4 c1;
    vec4 c2;
    vec4 c3;
};

const float TAU = 6.28318530718;

// Signed distance to the rounded rectangle (negative inside).
float roundedBox(vec2 p, vec2 half_, float r) {
    vec2 q = abs(p) - (half_ - vec2(r));
    return length(max(q, 0.0)) + min(max(q.x, q.y), 0.0) - r;
}

vec3 ramp(float u) {
    u = fract(u) * 4.0;
    if (u < 1.0) return mix(c0.rgb, c1.rgb, smoothstep(0.0, 1.0, u));
    if (u < 2.0) return mix(c1.rgb, c2.rgb, smoothstep(0.0, 1.0, u - 1.0));
    if (u < 3.0) return mix(c2.rgb, c3.rgb, smoothstep(0.0, 1.0, u - 2.0));
    return mix(c3.rgb, c0.rgb, smoothstep(0.0, 1.0, u - 3.0));
}

void main() {
    vec2 p = qt_TexCoord0 * size;
    vec2 c = size * 0.5;
    float d = -roundedBox(p - c, c, radius);          // distance in from the edge
    if (d < -1.0) {
        fragColor = vec4(0.0);
        return;
    }
    // Where along the edge: the angle around the center (0..1).
    float u = atan(p.y - c.y, p.x - c.x) / TAU + 0.5;

    // The inner edge: three waves travelling round, bigger with the voice.
    float w = 0.55 * sin(u * TAU * 5.0 + time * 1.3)
            + 0.30 * sin(u * TAU * 11.0 - time * 2.1)
            + 0.15 * sin(u * TAU * 23.0 + time * 3.4);
    float loud = 0.35 + 0.65 * level;
    float band = max(thickness * 0.35, thickness * (1.0 + 0.6 * level) + amplitude * loud * w);

    float line = 1.0 - smoothstep(thickness * 0.18, thickness * 0.18 + 1.5, d);
    float soft = 1.0 - smoothstep(band * 0.6, band, d);
    float wide = exp(-max(d, 0.0) / max(1.0, glow * (0.7 + 0.5 * level)));
    float a = clamp(line + soft * 0.85 + wide * 0.55, 0.0, 1.0);

    vec3 col = ramp(u + turn);
    // Toward the screen's middle the glow lightens a little, like light on glass.
    col = mix(col, vec3(1.0), line * 0.25);
    fragColor = vec4(col * a, a) * qt_Opacity;
}
