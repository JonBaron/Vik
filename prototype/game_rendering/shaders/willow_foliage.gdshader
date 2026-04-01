shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_disabled, diffuse_lambert;

uniform vec4 albedo_tint : source_color = vec4(0.2, 0.45, 0.2, 1.0);
uniform sampler2D albedo_tex : source_color, filter_linear_mipmap, hint_default_white;
uniform bool use_texture = false;
uniform float willow_foliage_hidden : hint_range(0.0, 1.0) = 0.0;
uniform float alpha_scissor : hint_range(0.0, 1.0) = 0.4;

void fragment() {
	if (willow_foliage_hidden > 0.5) {
		discard;
	}
	vec3 c = albedo_tint.rgb;
	float a = albedo_tint.a;
	if (use_texture) {
		vec4 t = texture(albedo_tex, UV);
		c *= t.rgb;
		a *= t.a;
	}
	ALBEDO = c;
	ALPHA = a;
	ALPHA_SCISSOR_THRESHOLD = alpha_scissor;
}
