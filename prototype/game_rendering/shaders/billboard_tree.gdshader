shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_disabled, billboard_fixed_y;

uniform sampler2D tree_texture : source_color, filter_linear_mipmap;
uniform vec4 fallback_color : source_color = vec4(0.3, 0.5, 0.25, 1.0);
uniform float alpha_scissor : hint_range(0.0, 1.0) = 0.4;
uniform bool use_texture = true;

void fragment() {
	if (use_texture) {
		vec4 tex = texture(tree_texture, UV);
		ALBEDO = tex.rgb;
		ALPHA = tex.a;
		ALPHA_SCISSOR_THRESHOLD = alpha_scissor;
	} else {
		ALBEDO = fallback_color.rgb;
	}
	ROUGHNESS = 0.9;
}
