#version 440
// The screen's own content turning to snow. `state` holds one texel per grid
// cell: r = how much snow has landed there (first it lies along the tops of
// whatever stands out, letters and window edges, then it takes the letters, then
// it packs into a hump), g = how far the section has crumbled away (painted out
// with `plain`). Late in the run `veil` closes over everything, snowed on or not:
// the screen is swapped for `fog`, a copy too coarse to read.
layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 fragColor;
layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix;
    float qt_Opacity;
    vec2 size;    // item size in px
    float veil;   // 0 open, 1 closed everywhere
    float dim;    // how much the desktop around is darkened, to match it
};
layout(binding = 1) uniform sampler2D shot;
layout(binding = 2) uniform sampler2D plain;
layout(binding = 3) uniform sampler2D state;
layout(binding = 4) uniform sampler2D fog;

float hash(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }

float noise(vec2 p) {
    vec2 i = floor(p), f = fract(p);
    f = f * f * (3.0 - 2.0 * f);
    return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), f.x),
               mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), f.x), f.y);
}
// How far the veil has closed here: patches first, everywhere (1.0) at veil = 1.
float veiled(vec2 px) {
    if (veil <= 0.0) return 0.0;
    if (veil >= 1.0) return 1.0;
    float n = 0.65 * noise(px / 90.0) + 0.35 * noise(px / 28.0);
    return smoothstep(0.0, 1.0, clamp((veil * 1.3 - n) / 0.3, 0.0, 1.0));
}
float lum(vec3 c) { return dot(c, vec3(0.3, 0.6, 0.1)); }
// How much this point stands out from the plain backdrop.
float stands(vec2 uv) {
    return smoothstep(0.08, 0.2, abs(lum(texture(shot, uv).rgb) - lum(texture(plain, uv).rgb)));
}

void main() {
    vec2 uv = qt_TexCoord0, p = uv * size, px = 1.0 / size;
    vec4 st = texture(state, uv);
    float v = veiled(p);
    if (st.r + st.g < 0.004 && v <= 0.0) { fragColor = vec4(0.0); return; }

    // What has gone went in crumbs, not as a box.
    float n = 0.6 * noise(p / 9.0) + 0.4 * noise(p / 3.5);
    float gone = smoothstep(n - 0.12, n + 0.12, st.g * 1.24 - 0.12);

    // Deep snow covers the bare space between things too, with a ragged edge.
    float pack = smoothstep(0.0, 0.16, st.r - 0.5 - 0.34 * n);
    float cover = 0.0, lit = 1.0;
    if (st.r > 0.004 && gone < 1.0 && v < 1.0 && pack < 1.0) {
        float here = stands(uv);
        // It lies on whatever has a top: a lumpy layer that thickens upward from
        // each stroke and edge as more lands.
        float high = (1.2 + 7.0 * st.r) * (0.55 + 0.9 * noise(vec2(p.x / 7.0, floor(p.y / 24.0))));
        float below = 0.0;
        for (int i = 1; i <= 5; i++) {
            float up = high * float(i) * 0.2;
            below = max(below, stands(uv + vec2(-1.3, up) * px) + stands(uv + vec2(1.3, up) * px));
        }
        below = smoothstep(0.25, 1.0, below);
        // open to the sky: not under another stroke, so letters are not filled in
        float open = 1.0 - max(stands(uv - vec2(0.0, 2.5 + 2.0 * st.r) * px), stands(uv - vec2(0.0, 6.0) * px));
        below *= 1.0 - smoothstep(0.2, 0.8, texture(state, uv + vec2(0.0, 6.0) * px).g);
        cover = max(below * smoothstep(0.05, 0.2, st.r), here) * open * smoothstep(0.01, 0.14, st.r);
        // Then the strokes themselves turn to snow and swell. A broad light area
        // (a window) keeps its own face until the snow is deep.
        float deep = smoothstep(0.22, 0.6, st.r);
        if (deep > 0.0) {
            vec2 w = 9.0 * px;
            float broad = stands(uv + vec2(w.x, 0.0)) * stands(uv - vec2(w.x, 0.0))
                        * stands(uv + vec2(0.0, w.y)) * stands(uv - vec2(0.0, w.y));
            vec2 g = 3.0 * deep * px;
            float grown = max(max(here, max(stands(uv + vec2(g.x, g.y * 0.6)), stands(uv + vec2(-g.x, g.y * 0.6)))),
                              max(stands(uv + vec2(g.x, 0.0)), stands(uv - vec2(g.x, 0.0))));
            cover = max(cover, grown * deep * (1.0 - broad));
            lit = mix(1.0, max(open, 1.0 - here), 0.5);
        }
        cover *= 1.0 - v;   // letters picked out in snow are still letters
    }
    float snowy = max(cover, pack) * (1.0 - gone);

    // white on top and where it is thin, a soft shadow lower down in a deep patch
    float grain = 0.95 + 0.1 * hash(floor(p / 2.0));
    vec3 snow = mix(vec3(0.62, 0.69, 0.82), vec3(0.89, 0.93, 0.98), lit);
    snow = mix(snow, vec3(0.60, 0.67, 0.80) * grain, smoothstep(0.35, 1.0, texture(state, uv - vec2(0.0, 9.0 + 5.0 * n) * px).r) * pack);

    // Bottom to top: the painted-out screen, the veil, the snow.
    vec4 under = vec4(texture(plain, uv).rgb, 1.0) * gone;
    under = mix(under, vec4(texture(fog, uv).rgb, 1.0), v);
    under.rgb *= 1.0 - dim;
    fragColor = mix(under, vec4(snow, 1.0), snowy) * qt_Opacity;
}
