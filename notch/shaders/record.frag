#version 440
// The cover as a record: cropped to a disc, turned, with grooves and a hub.
layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 fragColor;
layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix;
    float qt_Opacity;
    float angle;
    float aspect;   // width / height of the cover, 0 without one
    float radius;   // in pixels
    vec4 glow;
    vec4 deep;
};
layout(binding = 1) uniform sampler2D source;

float disc(float r, float edge) { return clamp((edge - r) * radius + 0.5, 0.0, 1.0); }

void main() {
    vec2 p = qt_TexCoord0 * 2.0 - 1.0;
    float r = length(p);
    vec2 turned = mat2(cos(angle), -sin(angle), sin(angle), cos(angle)) * p;
    vec2 fit = aspect > 1.0 ? vec2(1.0 / aspect, 1.0) : vec2(1.0, max(aspect, 0.01));
    vec3 color = aspect > 0.0 ? texture(source, 0.5 + 0.5 * turned * fit).rgb : mix(vec3(0.03), glow.rgb, 0.2);

    for (int i = 0; i < 4; i++)
        color *= 1.0 - 0.28 * clamp(1.0 - abs(r - 0.98 + 0.18 * float(i)) * radius, 0.0, 1.0);
    if (aspect > 0.0) {
        color = mix(color, glow.rgb, disc(r, 0.174));
        color = mix(color, deep.rgb, disc(r, 0.109));
    }
    fragColor = vec4(color, 1.0) * disc(r, 1.0) * qt_Opacity;
}
