#version 440
// Worms behind the edge of the dirt: only what is over an opening shows, with the
// same rounded edge as in dirt.frag.
layout(location = 0) in vec2 px;
layout(location = 1) in vec4 tint;
layout(location = 0) out vec4 fragColor;
layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix;
    float qt_Opacity;
    float closed;
    vec2 size;
    vec2 cells;       // px covered by the cell map
    vec4 bulges[4];
};
layout(binding = 1) uniform sampler2D state;

float cell(vec2 p) { return texture(state, p / cells).r; }

void main() {
    float s = 0.25 * (cell(px + vec2(-1.0, -1.0)) + cell(px + vec2(1.0, -1.0)) + cell(px + vec2(-1.0, 1.0)) + cell(px + vec2(1.0, 1.0)));
    fragColor = tint * (1.0 - smoothstep(0.28, 0.72, s)) * qt_Opacity;
}
