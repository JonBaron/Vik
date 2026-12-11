shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_disabled, diffuse_lambert;

uniform sampler2D tree_texture : source_color, filter_linear_mipmap;
uniform vec4 fallback_color : source_color = vec4(0.24, 0.38, 0.22, 1.0);
uniform float alpha_scissor : hint_range(0.0, 1.0) = 0.4;
uniform bool use_texture = true;
uniform bool exploration_enabled = false;
uniform sampler2D exploration_map : filter_nearest, repeat_disable;
uniform float exploration_extent = 1.0;
varying flat vec2 foliage_origin;

void vertex() {
	foliage_origin = MODEL_MATRIX[3].xz;
	// Fixed-Y billboard: face camera but keep Y axis upright. Preserves per-instance scale.
	mat4 mv = VIEW_MATRIX * MODEL_MATRIX;
	vec4 pos = mv[3];

	float scale_x = length(MODEL_MATRIX[0].xyz);
	float scale_y = length(MODEL_MATRIX[1].xyz);
	float scale_z = length(MODEL_MATRIX[2].xyz);

	vec3 up_view = mat3(VIEW_MATRIX) * vec3(0.0, 1.0, 0.0);
	vec3 right_view = normalize(cross(up_view, vec3(0.0, 0.0, -1.0)));
	vec3 forward_view = normalize(cross(right_view, up_view));

	mv[0] = vec4(right_view * scale_x, 0.0);
	mv[1] = vec4(up_view * scale_y, 0.0);
	mv[2] = vec4(forward_view * scale_z, 0.0);
	mv[3] = pos;

	MODELVIEW_MATRIX = mv;
}

void fragment() {
	if (exploration_enabled) {
		vec2 fog_uv = foliage_origin / max(exploration_extent, 1.0);
		float known = texture(exploration_map, fog_uv).r;
		if (known < 0.25) {
			discard;
		}
	}
	vec3 color;
	float alpha = 1.0;
	if (use_texture) {
		vec4 tex = texture(tree_texture, UV);
		color = tex.rgb;
		alpha = tex.a;
	} else {
		color = fallback_color.rgb;
	}
	// Boost brightness slightly to counteract shading on flat billboards
	ALBEDO = color * 1.15;
	ALPHA = alpha;
	ALPHA_SCISSOR_THRESHOLD = alpha_scissor;
	ROUGHNESS = 0.85;
	// Billboard normal always faces camera for consistent lighting
	NORMAL = vec3(0.0, 0.0, 1.0);
}
