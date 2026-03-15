shader_type sky;

// Multi-step background: top -> mid sky -> horizon -> lower (water) -> bottom (deep blue)
// EYEDIR.y: 1 = zenith, 0 = horizon, -1 = nadir

uniform vec3 color_top : source_color = vec3(0.32, 0.44, 0.62);
uniform vec3 color_mid_sky : source_color = vec3(0.42, 0.52, 0.65);
uniform vec3 color_horizon : source_color = vec3(0.55, 0.60, 0.68);
uniform vec3 color_lower : source_color = vec3(0.14, 0.18, 0.28);
uniform vec3 color_bottom : source_color = vec3(0.04, 0.06, 0.12);

// Elevation thresholds (EYEDIR.y). Tweak to change band heights.
uniform float thresh_top_mid : hint_range(-1.0, 1.0) = 0.45;
uniform float thresh_mid_horizon : hint_range(-1.0, 1.0) = 0.1;
uniform float thresh_horizon_lower : hint_range(-1.0, 1.0) = -0.08;
uniform float thresh_lower_bottom : hint_range(-1.0, 1.0) = -0.35;

// Blend width between bands. Smaller = sharper steps.
uniform float blend_width : hint_range(0.02, 0.4) = 0.1;

vec3 multi_step_sky(float y) {
	// Sequential mix from bottom to top so bands sum correctly
	float mix_bottom_lower = smoothstep(thresh_lower_bottom, thresh_lower_bottom + blend_width, y);
	float mix_lower_horizon = smoothstep(thresh_horizon_lower, thresh_horizon_lower + blend_width, y);
	float mix_horizon_mid = smoothstep(thresh_mid_horizon, thresh_mid_horizon + blend_width, y);
	float mix_mid_top = smoothstep(thresh_top_mid, thresh_top_mid + blend_width, y);

	vec3 col = color_bottom;
	col = mix(col, color_lower, mix_bottom_lower);
	col = mix(col, color_horizon, mix_lower_horizon);
	col = mix(col, color_mid_sky, mix_horizon_mid);
	col = mix(col, color_top, mix_mid_top);
	return col;
}

void sky() {
	vec3 dir = EYEDIR;
	float elevation = dir.y;
	vec3 col = multi_step_sky(elevation);
	COLOR = col;
}
