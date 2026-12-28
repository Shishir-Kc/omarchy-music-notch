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
    float glass;    // 0 is solid, 1 see-through
    float light;    // where along the glass its highlight is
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

// How far inside the liquid this pixel is, in pixels from the rim.
float inside(vec2 p, float bell, float level, float ring, float strength) {
    float lean = tilt * (p.x - size.x * 0.5) / plateau;
    float rim = bell * (depth + strength * (gain * level + ripple * ring + lean));
    float slant = dFdx(rim);
    return bell < 0.001 ? -1.0 : (rim - p.y) / sqrt(1.0 + slant * slant);
}

float cover(float inside) { return clamp(inside + 0.5, 0.0, 1.0); }

void main() {
    vec2 p = qt_TexCoord0 * size;
    float d = abs(p.x - size.x * 0.5);
    float bell = 0.5 + 0.5 * cos(3.14159265 * clamp((d - plateau) / slope, 0.0, 1.0));

    float at = clamp(d / (plateau + slope), 0.0, 1.0) * 15.0;
    int low = int(at);
    float level = mix(bar(low), bar(min(low + 1, 15)), 0.5 - 0.5 * cos(3.14159265 * fract(at)));
    // length() rounds the rings off in the middle.
    float ring = splash * sin(length(vec2(d / unit, 40.0)) / 26.0 - (1.0 - splash) * 14.0);

    // Near black at the top, so the drop grows out of the bezel. Glass is a thin tint of the same.
    vec4 solid = vec4(mix(vec3(0.02), deep.rgb, clamp(p.y / (130.0 * unit), 0.0, 1.0)), 1.0);
    vec4 ink = mix(solid, vec4(deep.rgb * 0.58, 0.58), glass);
    vec4 color = echo * mix(0.35, 0.22, glass) * cover(inside(p, bell, level, ring, 1.9));
    vec4 mid = glow * mix(0.6, 0.4, glass) * cover(inside(p, bell, level, ring, 1.4));
    color = mid + color * (1.0 - mid.a);
    float edge = inside(p, bell, level, ring, 0.8);
    float front = cover(edge);
    // The echoes only show past the body, not through it.
    color = ink * front + color * (1.0 - front);

    // Light on the glass: a bright line on the rim, a glow within it as from a thick edge, and a
    // soft sheen, all strongest near the highlight.
    float near = exp(-pow((p.x - light) / (150.0 * unit), 2.0));
    float line = front * (1.0 - smoothstep(0.6, 2.2, edge / unit));
    float thick = front * exp(-max(edge, 0.0) / (9.0 * unit));
    float sheen = front * near * smoothstep(0.0, 1.0, p.y / max(depth, 1.0));
    vec3 shine = vec3(line * (0.35 + 0.6 * near))
        + mix(vec3(1.0), glow.rgb, 0.5) * thick * (0.10 + 0.20 * near)
        + vec3(0.07 * sheen);
    float amount = glass * clamp(max(shine.r, max(shine.g, shine.b)), 0.0, 1.0);
    color = vec4(shine * glass, amount) + color * (1.0 - amount);
    fragColor = color * qt_Opacity;
}
