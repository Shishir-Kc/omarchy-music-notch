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
    float previousAspect;
    float blend;    // 0 shows the previous cover, 1 the current one
    vec4 glow;
    vec4 deep;
};
layout(binding = 1) uniform sampler2D source;
layout(binding = 2) uniform sampler2D previous;

float disc(float r, float edge) { return clamp((edge - r) * radius + 0.5, 0.0, 1.0); }

vec3 cover(sampler2D image, float aspect, vec2 p) {
    if (aspect <= 0.0) return mix(vec3(0.03), glow.rgb, 0.2);
    vec2 fit = aspect > 1.0 ? vec2(1.0 / aspect, 1.0) : vec2(1.0, aspect);
    return texture(image, 0.5 + 0.5 * p * fit).rgb;
}

void main() {
    vec2 p = qt_TexCoord0 * 2.0 - 1.0;
    float r = length(p);
    vec2 turned = mat2(cos(angle), -sin(angle), sin(angle), cos(angle)) * p;
    vec3 color = mix(cover(previous, previousAspect, turned), cover(source, aspect, turned), blend);

    for (int i = 0; i < 4; i++)
        color *= 1.0 - 0.28 * clamp(1.0 - abs(r - 0.98 + 0.18 * float(i)) * radius, 0.0, 1.0);
    // The hub fades away with the last cover.
    float hub = mix(sign(previousAspect), sign(aspect), blend);
    color = mix(color, glow.rgb, hub * disc(r, 0.174));
    color = mix(color, deep.rgb, hub * disc(r, 0.109));
    fragColor = vec4(color, 1.0) * disc(r, 1.0) * qt_Opacity;
}
