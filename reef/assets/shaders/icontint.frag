// App icon tint (components/AppIcon): maps each pixel's luminance onto a ramp between two
// scheme tones, so the icon is drawn only in the scheme's colors and keeps its shading.
// Compile after editing:
//   /usr/lib/qt6/bin/qsb --glsl "100es,120,150" --hlsl 50 --msl 12 -o icontint.frag.qsb icontint.frag
#version 440
layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 fragColor;
layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix;
    float qt_Opacity;
    vec4 dark;
    vec4 light;
    float amount;
};
layout(binding = 1) uniform sampler2D source;

void main() {
    vec4 c = texture(source, qt_TexCoord0);
    vec3 rgb = c.a > 0.0 ? c.rgb / c.a : vec3(0.0);
    float l = dot(rgb, vec3(0.2126, 0.7152, 0.0722));
    vec3 mapped = mix(dark.rgb, light.rgb, smoothstep(0.0, 1.0, l));
    vec3 outc = mix(rgb, mapped, amount);
    fragColor = vec4(outc * c.a, c.a) * qt_Opacity;
}
