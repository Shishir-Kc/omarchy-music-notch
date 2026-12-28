#version 440
// The played part of the timeline: a round-capped sine from `from` to `to`.
layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 fragColor;
layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix;
    float qt_Opacity;
    float from;
    float to;
    float amplitude;
    float phase;
    float wavelength;
    float thickness;
    vec2 size;
    vec4 color;
};

void main() {
    vec2 p = qt_TexCoord0 * size;
    float x = clamp(p.x, from, max(from, to));
    float k = 6.2831853 / wavelength;
    float angle = (x - from) * k + phase;
    float y = p.y - size.y * 0.5 - amplitude * sin(angle);
    float slant = amplitude * k * cos(angle);
    float d = p.x == x ? abs(y) / sqrt(1.0 + slant * slant) : length(vec2(p.x - x, y));
    fragColor = color * clamp(thickness * 0.5 - d + 0.5, 0.0, 1.0) * qt_Opacity;
}
