#version 440
layout(location = 0) in vec2 qt_TexCoord0;
layout(location = 0) out vec4 fragColor;
layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix;
    float qt_Opacity;
    float time;
    float level;     // surface height from the top, px
    float strength;  // refraction wobble, px
    float from;      // where this item starts, px from the top of the screen
    vec2 size;       // screen size in px
    vec4 r0; vec4 r1; vec4 r2; vec4 r3; vec4 r4; vec4 r5;   // ripples: x, start time, height
};
layout(binding = 1) uniform sampler2D src;      // the capture
layout(binding = 2) uniform sampler2D washed;   // what the rain has done to it

float ripple(vec4 r, float x) {
    float age = time - r.y;
    if (r.z <= 0.0 || age < 0.0 || age > 5.0) return 0.0;
    float dist = abs(x - r.x);
    float front = age * 230.0;
    return r.z * exp(-age * 1.0) * exp(-dist / 280.0) * sin(dist * 0.085 - age * 9.0)
         * smoothstep(front + 50.0, front - 30.0, dist);
}

void main() {
    vec2 px = vec2(qt_TexCoord0.x * size.x, mix(from, size.y, qt_TexCoord0.y));
    float wave = sin(px.x * 0.010 + time * 0.8) * 0.9 + sin(px.x * 0.027 - time * 1.1) * 0.5
               + sin(px.x * 0.004 + time * 0.35) * 1.3;
    wave += ripple(r0, px.x) + ripple(r1, px.x) + ripple(r2, px.x)
          + ripple(r3, px.x) + ripple(r4, px.x) + ripple(r5, px.x);
    // the first water: still, and only in the low places, joining up as it deepens
    float thin = 1.0 - smoothstep(6.0, 30.0, size.y - level);
    wave *= 1.0 - 0.9 * thin;
    wave += thin * (7.0 + 5.0 * sin(px.x * 0.013 + 1.0) * sin(px.x * 0.0047) + 3.0 * sin(px.x * 0.041));
    float depth = px.y - (level + wave);
    if (depth < 0.0) { fragColor = vec4(0.0); return; }
    float dn = clamp(depth / size.y, 0.0, 1.0);

    vec2 off = vec2(sin(px.y * 0.035 + time * 1.1) + sin(px.y * 0.011 - time * 0.7 + px.x * 0.004),
                    cos(px.x * 0.027 + time * 0.9) + sin(px.x * 0.009 + time * 0.5));
    off *= strength * (0.15 + 0.85 * smoothstep(0.0, 260.0, depth));
    vec2 uv = clamp((px + off) / size, 0.0, 1.0);
    vec4 w = texture(washed, uv);
    vec3 c = texture(src, uv).rgb * (1.0 - w.a) + w.rgb;

    vec3 tint = mix(vec3(0.08, 0.40, 0.48), vec3(0.01, 0.07, 0.17), smoothstep(0.0, 1.0, dn * 1.4));
    c = mix(c, tint, 0.34 + 0.30 * dn);
    c *= mix(1.0, 0.70, dn);

    vec2 q = px * 0.011;
    float v = sin(q.x * 3.0 + time * 0.9) + sin(q.y * 2.3 - time * 0.7) + sin((q.x + q.y) * 1.7 + time * 0.5)
            + sin(length(q - vec2(3.0, 1.0)) * 2.1 - time * 0.6);
    float ca = pow(0.5 + 0.5 * sin(v * 1.6), 7.0);
    c += ca * 0.09 * (1.0 - dn) * vec3(0.6, 1.0, 0.95);

    // shafts of light slanting down from the surface
    float sh = sin((px.x + depth * 0.45) * 0.011 + time * 0.22 + 2.0 * sin(px.x * 0.0031 - time * 0.13));
    c += pow(0.5 + 0.5 * sh, 5.0) * 0.085 * (1.0 - dn) * smoothstep(0.0, 60.0, depth) * exp(-depth / 520.0) * vec3(0.72, 0.96, 1.0);

    float line = smoothstep(3.0, 0.0, depth);
    float band = smoothstep(20.0, 3.0, depth);
    c *= 1.0 - 0.20 * band;
    c = mix(c, vec3(0.70, 0.88, 0.93), line * (0.5 - 0.35 * thin));

    fragColor = vec4(c, 1.0) * mix(1.0, smoothstep(0.0, 12.0, depth), thin) * qt_Opacity;
}
