#version 440
// The liquid: a bell hanging from the top edge, its rim pushed down by the spectrum with the
// bass in the middle, drawn three times over so two fainter echoes trail below the body.
layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 fragColor;
layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix;
    float qt_Opacity;
    float plateau;  // flat half-width in the middle
    float slope;    // width over which each side eases up to the edge
    float depth;
    float gain;     // height of a full-scale bar
    float ripple;   // height of the splash rings
    float splash;   // 1 to 0 as the rings travel outwards and die down
    float unit;     // one design pixel
    float tilt;     // how much deeper the right side hangs than the middle
    vec2 size;
    vec4 bars0;
    vec4 bars1;
    vec4 bars2;
    vec4 bars3;
    vec4 glow;
    vec4 echo;
    vec4 deep;
};

float bar(int i) {
    return i < 4 ? bars0[i] : i < 8 ? bars1[i - 4] : i < 12 ? bars2[i - 8] : bars3[i - 12];
}

// How much of this pixel lies above the rim.
float body(vec2 p, float bell, float level, float ring, float strength) {
    float lean = tilt * (p.x - size.x * 0.5) / plateau;
    float rim = bell * (depth + strength * (gain * level + ripple * ring + lean));
    float slant = dFdx(rim);
    return clamp((rim - p.y) / sqrt(1.0 + slant * slant) + 0.5, 0.0, 1.0) * step(0.001, bell);
}

void main() {
    vec2 p = qt_TexCoord0 * size;
    float d = abs(p.x - size.x * 0.5);
    float bell = 0.5 + 0.5 * cos(3.14159265 * clamp((d - plateau) / slope, 0.0, 1.0));

    float at = clamp(d / (plateau + slope), 0.0, 1.0) * 15.0;
    int low = int(at);
    float level = mix(bar(low), bar(min(low + 1, 15)), 0.5 - 0.5 * cos(3.14159265 * fract(at)));
    // length() rounds the rings off in the middle.
    float ring = splash * sin(length(vec2(d / unit, 40.0)) / 26.0 - (1.0 - splash) * 14.0);

    // Near black at the top, so the drop grows out of the bezel.
    vec4 ink = vec4(mix(vec3(0.02), deep.rgb, clamp(p.y / (130.0 * unit), 0.0, 1.0)), 1.0);
    vec4 color = echo * 0.35 * body(p, bell, level, ring, 1.9);
    vec4 mid = glow * 0.6 * body(p, bell, level, ring, 1.4);
    color = mid + color * (1.0 - mid.a);
    vec4 front = ink * body(p, bell, level, ring, 0.8);
    color = front + color * (1.0 - front.a);
    fragColor = color * qt_Opacity;
}
