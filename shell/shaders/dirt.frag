#version 440
// The screen turning to earth, and the earth being dug. `state` holds one texel
// per 2 px cell, put there by the Rust side: r = solid (0 air), g = how far this
// spot has turned to earth, b = how hard it is (stones),
// a = 1 less how plainly a worm has dug along here (tunnels). Dirt lands as earth at
// once; only the last scraps of desktop between it go through what is in between.
//   untouched and solid   nothing is drawn, the live screen shows
//   untouched, dug        a hole with the painted-out backdrop in it
//   ripe, solid           soil and stones in the colours of `fog`, a copy of the
//                         screen too coarse to read
//   ripe, dug             the back wall of a tunnel, the same colours but dark
// `bulges` push the picture (or the earth) up a little from underneath. `closed`
// is 1 once nothing of the desktop is left, and then neither `shot` nor `plain` is
// looked at; in between only when the world has failed and the veil closes over it.
layout(location = 0) in vec2 px;
layout(location = 0) out vec4 fragColor;
layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix;
    float qt_Opacity;
    float closed;
    vec2 size;        // scene px
    vec2 cells;       // px covered by the cell map
    vec4 bulges[4];   // x, y, radius, lift, all px
};
layout(binding = 1) uniform sampler2D state;
layout(binding = 2) uniform sampler2D fog;
layout(binding = 3) uniform sampler2D dust;   // r clods, g grain, b pebbles
layout(binding = 4) uniform sampler2D plain;
layout(binding = 5) uniform sampler2D shot;

vec3 cell(vec2 p) { return texture(state, p / cells).rgb; }
float track(vec2 p) { return 1.0 - texture(state, p / cells).a; }

void main() {
    // Bulges: look a little further down, so what is there moves up.
    vec2 p = px;
    float swell = 0.0, slope = 0.0;
    for (int i = 0; i < 4; i++) {
        vec4 b = bulges[i];
        if (b.z <= 0.0 || b.w <= 0.0) continue;
        vec2 d = (px - b.xy) / b.z;
        float k = 1.0 - dot(d, d);
        if (k <= 0.0) continue;
        p.y += b.w * k * k;
        swell = max(swell, smoothstep(0.0, 0.25, k));
        slope += -d.y * k * b.w;     // lit from above
    }

    // four looks around the spot, which rounds the cells off
    vec3 st = 0.25 * (cell(p + vec2(-1.0, -1.0)) + cell(p + vec2(1.0, -1.0)) + cell(p + vec2(-1.0, 1.0)) + cell(p + vec2(1.0, 1.0)));
    float way = 0.25 * (track(p + vec2(-1.0, -1.0)) + track(p + vec2(1.0, -1.0)) + track(p + vec2(-1.0, 1.0)) + track(p + vec2(1.0, 1.0)));
    if (way < 0.004 && st.r > 0.998 && st.g < 0.002 && closed <= 0.0 && swell <= 0.0) { fragColor = vec4(0.0); return; }

    vec3 near = texture(dust, p / 256.0).rgb;
    vec3 wide = texture(dust, p / vec2(1570.0, 1130.0)).rgb;

    // How far it has turned: a bite first, then slowly earth.
    float t = max(st.g, closed), q = clamp((t - 0.515) / 0.485, 0.0, 1.0);
    q = clamp(q + (near.r + wide.r - 1.0) * 1.2 * q * (1.0 - q), 0.0, 1.0);
    float cover = smoothstep(0.12, 0.38, t + (near.g - 0.5) * 0.12 * step(0.01, t)), ripe = q * q * (3.0 - 2.0 * q);

    // a slightly crumbly edge between solid and dug
    float solid = smoothstep(0.28, 0.72, st.r + (near.r - 0.5) * 0.36);

    // What is around: light comes from above.
    vec3 u1 = cell(p - vec2(0.0, 3.0)), u2 = cell(p - vec2(0.0, 9.0)), d1 = cell(p + vec2(0.0, 3.0)), d2 = cell(p + vec2(0.0, 9.0));
    vec3 l = cell(p + vec2(-8.0, -2.0)), r = cell(p + vec2(8.0, -2.0));

    // The desktop's own colour, run together (world.cpp makes it), a little
    // warmer here and cooler there.
    vec3 own = texture(fog, p / size).rgb;
    float lum = dot(own, vec3(0.3, 0.6, 0.1));
    vec3 earth = own * mix(vec3(0.95, 1.0, 1.06), vec3(1.07, 1.0, 0.92), texture(dust, p / vec2(2700.0, 1900.0) + 0.5).r);
    float soft = 1.2 - 0.9 * lum;   // light ground needs less to tell things apart

    // soil: clods, grain and a few pebbles, in broad uneven patches
    vec3 fine = texture(dust, p.yx / 151.0 + 0.37).rgb;
    float layer = sin((p.y + (wide.r - wide.g) * 210.0) * 0.21 + near.r * 2.5);   // faint bedding
    float soil = 0.97 + (near.r - 0.5) * 0.30 + (near.g - 0.5) * 0.20 + (wide.r - 0.5) * 0.40 + near.b * 0.20 + fine.b * 0.16 + layer * 0.035;
    // stone: smoother and a little lighter, worn along the edges
    float hard = (2.0 * st.b + u2.b + d2.b + l.b + r.b) / 6.0;
    float stone = smoothstep(0.40, 0.60, hard + (near.r - 0.5) * 0.3);
    float rock = 1.03 + 0.25 * soft + (wide.g - 0.5) * 0.22 + (fine.r - 0.5) * 0.16 + (near.g - 0.5) * 0.08;
    float tone = mix(soil, rock, stone) + (d2.b - u2.b) * 0.24 * soft;

    // along the openings: tops catch the light, undersides fall away
    float above = 1.0 - 0.6 * u1.r - 0.4 * u2.r, below = 1.0 - 0.5 * d1.r - 0.5 * d2.r;
    tone *= 1.0 + 0.42 * soft * above - 0.30 * below;
    vec3 bare = ripe < 1.0 ? texture(plain, p / size).rgb : own;
    vec3 ground = mix(bare, earth * tone, ripe);

    // the back wall, darker under a roof and beside a wall
    float shade = 0.5 * u1.r + 0.5 * u2.r, side = 0.5 * (l.r + r.r);
    float dark = (1.0 - 0.36 * shade - 0.18 * side) * (1.0 + 0.10 * d1.r);
    vec3 hole = earth * (0.42 + 0.12 * lum + (near.r - 0.5) * 0.10 + (wide.g - 0.5) * 0.20 + near.b * 0.06 + fine.b * 0.05 + layer * 0.016) * dark;
    // the desktop has no depth: only earth beside it casts a shade on it
    float by = max(max(u1.g, u2.g), max(l.g, r.g));
    if (ripe < 1.0) hole = mix(bare * mix(1.0, 0.4 + 0.6 * dark, by), hole, ripe);

    // Where worms have dug: packed clay, a little warmer than the ground about, lighter than the
    // back wall of an open cave and darker than what is still solid. On the desktop it lies over
    // whatever is there, so the way shows also where there was nothing to dig out.
    // There it is a shallow groove with a crumbly rim: shaded under its upper edge, lit at the lower.
    float rim = (near.r - 0.5) * 0.62 + (fine.r - 0.5) * 0.34, dip = track(p - vec2(0.0, 3.0)) - track(p + vec2(0.0, 3.0));
    float groove = smoothstep(0.64, 0.82, way + rim * 0.55 * step(0.004, way)) * smoothstep(0.0, 0.25, way);
    way = smoothstep(0.06, 0.62, way + rim * 0.3 * step(0.004, way)) * min(1.0, 0.25 + way);
    vec3 clay = earth * vec3(1.10, 0.97, 0.84) * (0.70 + 0.10 * soft + (near.r - 0.5) * 0.16 + (near.g - 0.5) * 0.12 + near.b * 0.10);
    vec3 scrape = earth * vec3(1.08, 0.97, 0.86) * (0.74 + (near.r - 0.5) * 0.34 + (near.g - 0.5) * 0.30 + near.b * 0.30 + fine.b * 0.22) * clamp(1.0 + 1.1 * dip, 0.45, 1.6);
    hole = mix(mix(hole, scrape, groove * 0.80), mix(hole, clay * mix(1.0, dark, 0.6), way * 0.92), ripe);
    ground = mix(ground, ground * vec3(0.80, 0.70, 0.60), way * 0.75 * ripe);

    // Bottom to top: the lifted picture, the earth over it, the opening through both.
    vec4 c = vec4(0.0);
    if (swell > 0.0 && cover < 1.0) c = vec4(clamp(texture(shot, p / size).rgb * (1.0 + 0.035 * slope) + 0.004 * slope, 0.0, 1.0), 1.0) * swell;
    c = mix(c, vec4(scrape, 1.0), groove * 0.80 * (1.0 - cover));
    c = mix(c, vec4(ground, 1.0), cover);
    c = mix(vec4(hole, 1.0), c, solid);
    // just enough noise that dark, slow gradients do not band
    c.rgb += (near.g - 0.5) / 255.0 * c.a;
    fragColor = c * qt_Opacity;
}
