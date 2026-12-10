shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, shadows_disabled, blend_mix;

uniform vec4 smoke_color : source_color = vec4(0.68, 0.68, 0.65, 1.0);
uniform float phase = 0.0;
uniform float opacity = 0.26;

void fragment() {
	float h = UV.y;
	float edge = sin(clamp(UV.x, 0.0, 1.0) * 3.14159265);
	float fade = smoothstep(0.0, 0.08, h) * (1.0 - smoothstep(0.45, 1.0, h));
	float bands = 0.76 + 0.24 * sin(h * 26.0 - TIME * 2.3 + phase + sin(UV.x * 7.0 + h * 9.0));
	ALBEDO = smoke_color.rgb;
	ALPHA = opacity * pow(max(edge, 0.0), 1.8) * fade * bands;
}
