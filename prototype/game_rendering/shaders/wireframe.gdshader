shader_type spatial;
render_mode unshaded, cull_disabled, wireframe;

uniform vec4 wire_color : source_color = vec4(0.2, 0.9, 0.3, 1.0);
uniform float wire_width : hint_range(0.0, 10.0) = 1.5;

void fragment() {
    ALBEDO = wire_color.rgb;
    ALPHA = wire_color.a;
}
