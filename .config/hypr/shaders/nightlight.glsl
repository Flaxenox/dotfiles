#version 300 es
precision highp float;

in vec2 v_texcoord;
uniform sampler2D tex;
layout(location = 0) out vec4 fragColor;

void main() {
    vec4 pixColor = texture(tex, v_texcoord);
    // Warm ~4000K blue-light filter tint
    pixColor.rgb *= vec3(1.0, 0.84, 0.62);
    fragColor = pixColor;
}
