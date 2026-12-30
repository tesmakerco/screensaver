#version 440
layout(location = 0) in vec4 at;
layout(location = 0) out vec2 px;   // scene px
layout(std140, binding = 0) uniform buf {
    mat4 qt_Matrix;
    float qt_Opacity;
    float closed;
    vec2 size;
    vec2 cells;
    vec4 bulges[4];
};
void main() { px = at.xy; gl_Position = qt_Matrix * vec4(at.xy, 0.0, 1.0); }
