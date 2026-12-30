#version 440
// Settled snow: the pile (from its silhouette), or, with `fill` >= 0, the bed of
// snow on one platform (made up here from its size).
layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 fragColor;
layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix;
    float qt_Opacity;
    float time;
    float bright;
    vec2 texel;   // one grid cell in uv
    vec2 size;    // the pile: screen size in px; a platform: item size in px
    float fill;   // how thick a platform's snow is, 0 to 1; below 0 for the pile
    float seed;
    float from;   // where the item starts down the screen, 0 to 1
};
layout(binding = 1) uniform sampler2D ground;

float hash(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
float wave(float x) {
    float i = floor(x), f = fract(x);
    return mix(hash(vec2(i, seed)), hash(vec2(i + 1.0, seed)), f * f * (3.0 - 2.0 * f));
}

float m(vec2 uv) { return texture(ground, uv).a; }

void bed() {
    vec2 p = qt_TexCoord0 * size;
    float in_ = min(p.x, size.x - p.x) - 4.0 * wave(p.y / 5.0);
    float ends = sqrt(clamp(in_ / 14.0, 0.0, 1.0));
    // it starts in patches, which grow together
    float bump = 0.7 * wave(p.x / 17.0) + 0.3 * wave(p.x / 6.0);
    float tall = 11.0 * ends * max(0.0, fill * (0.72 + 0.5 * bump) - (1.0 - fill) * 1.1 * (1.0 - bump));
    float foot = size.y - 4.0 + 3.0 * (wave(p.x / 7.0 + 40.0) - 0.5) * fill;
    float up = foot - p.y;   // height above the foot of the snow
    float a = smoothstep(-0.8, 0.8, up) * smoothstep(-0.8, 0.8, tall - up) * step(0.0, in_) * smoothstep(0.3, 1.5, tall);
    vec3 col = mix(vec3(0.76, 0.82, 0.92), vec3(0.95, 0.97, 1.0), smoothstep(0.0, 0.6, up / max(tall, 1.0))) * bright;
    fragColor = vec4(col * a, a) * qt_Opacity;
}

void main() {
    if (fill >= 0.0) { bed(); return; }
    vec2 uv = vec2(qt_TexCoord0.x, mix(from, 1.0, qt_TexCoord0.y));
    vec2 h = texel * 0.5;
    float f = (m(uv) * 2.0 + m(uv + vec2(h.x, 0.0)) + m(uv - vec2(h.x, 0.0))
               + m(uv + vec2(0.0, h.y)) + m(uv - vec2(0.0, h.y))) / 6.0;
    float a = smoothstep(0.34, 0.66, f);
    if (a < 0.002) { fragColor = vec4(0.0); return; }

    // How near the surface this point is: 0 at the crust, 1 once there is a
    // good hand's width of snow over it, looking straight up and up to either
    // side, so the white layer keeps one thickness along a slope.
    // Each pixel reaches a slightly different distance: soft grain, no bands. Whole
    // pixels, or rounding makes the grain flicker each time the pile gets taller.
    float jit = 0.8 + 0.4 * hash(floor(uv * size + 0.03));
    float d = 0.0;
    for (int i = 0; i < 8; i++) {
        float o = (1.5 + float(i) * 2.7) * jit;
        d += m(uv - vec2(0.0, o * texel.y));
        d += m(uv + vec2(0.7 * o * texel.x, -0.7 * o * texel.y));
        d += m(uv - vec2(0.7 * o * texel.x, 0.7 * o * texel.y));
    }
    d /= 24.0;

    // Light from the upper left.
    float slope = m(uv + vec2(2.0 * texel.x, -texel.y)) - m(uv - vec2(2.0 * texel.x, texel.y));

    // A white layer on top. Under it the snow has one shade for each height on
    // the screen, lighter up high and night-dark at the bottom, so snow that has
    // already settled keeps its shade while more piles on.
    vec3 crust = vec3(0.95, 0.97, 1.0);
    vec3 body = mix(vec3(0.27, 0.33, 0.47), vec3(0.05, 0.07, 0.13), smoothstep(0.3, 1.0, uv.y));
    float sp = hash(floor(uv * size / 2.0 + 0.02));
    body *= 0.97 + 0.06 * sp;
    float in2 = smoothstep(0.3, 1.0, d);
    vec3 col = mix(crust, body, in2 * in2);
    col *= 1.0 - 0.22 * slope * (1.0 - d);
    col += step(0.992, sp) * (1.0 - d) * 0.10 * (0.6 + 0.4 * sin(time * 2.0 + sp * 80.0));
    col *= bright;
    fragColor = vec4(col * a, a) * qt_Opacity;
}
