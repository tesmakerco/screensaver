#version 440
// Rain on the screen's own content. `cells` holds one texel per grid cell:
// r = how soaked it is there (the ink thins away), g = how far the section has
// run off or dissolved (painted out with `plain`), b = water lying there right
// now (a bead: it bends what is under it and catches the light, then dries).
// Late in the run `veil` closes over everything, touched by rain or not: the
// screen is swapped for `fog`, a copy too coarse to read.
layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 fragColor;
layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix;
    float qt_Opacity;
    vec2 size;    // item size in px
    vec2 grid;    // cells across and down
    float veil;   // 0 open, 1 closed everywhere
};
layout(binding = 1) uniform sampler2D shot;
layout(binding = 2) uniform sampler2D plain;
layout(binding = 3) uniform sampler2D cells;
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
    float n = 0.65 * noise(px / 90.0) + 0.35 * noise(px / 28.0);
    return smoothstep(0.0, 1.0, clamp((veil * 1.3 - n) / 0.3, 0.0, 1.0));
}

void main() {
    vec2 uv = qt_TexCoord0;
    vec4 st = texture(cells, uv);
    float v = veiled(uv * size);
    if (st.r + st.g + st.b < 0.004 && v <= 0.0) { fragColor = vec4(0.0); return; }

    // the bead: slope of the water's surface, from its neighbours
    vec2 c1 = 1.0 / grid;
    float bx = texture(cells, uv + vec2(c1.x, 0.0)).b - texture(cells, uv - vec2(c1.x, 0.0)).b;
    float by = texture(cells, uv + vec2(0.0, c1.y)).b - texture(cells, uv - vec2(0.0, c1.y)).b;
    vec2 slope = vec2(bx, by);
    vec2 uvr = uv + slope * 5.0 / size;      // what is under it, bent

    vec3 f = texture(fog, uvr).rgb;
    vec3 s = mix(texture(shot, uvr).rgb, f, v);
    vec3 b = mix(texture(plain, uvr).rgb, f, v);
    vec3 ink = s - b;

    // Is this writing (thin strokes) or a broad patch of colour? Rain eats
    // holes in writing; a broad patch only gets wet until it goes as a whole.
    vec2 o = 9.0 / size;
    float broad = step(0.12, length(texture(shot, uv + vec2(o.x, 0.0)).rgb - texture(plain, uv + vec2(o.x, 0.0)).rgb))
                * step(0.12, length(texture(shot, uv - vec2(o.x, 0.0)).rgb - texture(plain, uv - vec2(o.x, 0.0)).rgb))
                * step(0.12, length(texture(shot, uv + vec2(0.0, o.y)).rgb - texture(plain, uv + vec2(0.0, o.y)).rgb))
                * step(0.12, length(texture(shot, uv - vec2(0.0, o.y)).rgb - texture(plain, uv - vec2(0.0, o.y)).rgb));
    broad *= 1.0 - v;

    // A broad patch goes piece by piece: fray the edge between a piece that has
    // gone and one that has not, so no straight seams show.
    float g = st.g;
    if (broad > 0.5) {
        vec2 px = uv * size;
        vec2 fray = vec2(noise(px / 17.0) - 0.5, noise(px.yx / 13.0 + 40.0) - 0.5) * vec2(44.0, 30.0);
        float sum = 0.0;
        for (int i = 0; i < 4; i++) {
            vec2 p = uv + (fray + vec2(i < 2 ? -5.0 : 5.0, (i & 1) == 0 ? -4.0 : 4.0)) / size;
            // off the patch there is nothing to wash: go by what is here
            sum += length(texture(shot, p).rgb - texture(plain, p).rgb) > 0.12 ? texture(cells, p).g : st.g;
        }
        g = smoothstep(0.15, 0.85, sum * 0.25);
    }

    float w = st.r;
    // The ink where it was thins as it soaks...
    float keep = 1.0 - smoothstep(0.15, 0.95, w) * (1.0 - 0.8 * broad);
    vec3 col = b + ink * keep;
    // ...and runs: each point picks up some of the ink above it, in wavering trails.
    // On a broad patch the writing is part of the patch, so there the patch itself smears.
    vec3 run = vec3(0.0), smear = vec3(0.0), here = texture(shot, uv).rgb;
    float wob = (hash(vec2(floor(uv.x * size.x / 3.0), 1.0)) - 0.5) * 2.0;
    for (int i = 1; i <= 6; i++) {
        float d = float(i) * (3.0 + 4.0 * w) * (0.7 + 0.5 * abs(wob));
        vec2 p = uv - vec2(wob * 0.6 * float(i), d) / size;
        vec3 sp = texture(shot, p).rgb, on = sp - texture(plain, p).rgb;
        float k = 1.0 - float(i) / 7.0;
        run += on * k;
        smear += (sp - here) * k * step(0.12, length(on));
    }
    float runs = smoothstep(0.01, 0.22, w) * (1.0 - v);
    run *= 1.0 - smoothstep(0.05, 0.5, length(ink));      // only onto bare ground
    col += run * 0.42 * runs * (1.0 - smoothstep(0.55, 1.0, w)) * (1.0 - broad);
    col += smear * 0.24 * runs * broad;
    // wet things are a little darker (not under the veil: it would show where letters were)
    col *= 1.0 - 0.10 * w * (1.0 - g) * (1.0 - v) - 0.10 * broad * smoothstep(0.0, 0.3, w);

    // light on the bead: bright on the side facing up and left, shaded opposite
    float lit = dot(slope, vec2(-0.6, -0.8));
    float thin = 1.0 - 0.85 * broad;
    col += vec3(0.80, 0.90, 1.0) * smoothstep(0.03, 0.40, lit) * 0.20 * thin;
    col *= 1.0 - 0.16 * smoothstep(0.03, 0.40, -lit) * thin;
    col += vec3(0.5, 0.6, 0.7) * 0.04 * smoothstep(0.1, 0.6, st.b) * thin;

    col = mix(col, b * (0.97 + 0.03 * v), g);
    float a = max(max(max(smoothstep(0.0, 0.08, w), g), smoothstep(0.0, 0.06, st.b)), v);
    fragColor = vec4(col * a, a) * qt_Opacity;
}
