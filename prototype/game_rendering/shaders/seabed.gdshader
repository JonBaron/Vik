shader_type spatial;
render_mode blend_mix, depth_prepass_alpha, cull_back, diffuse_burley, specular_schlick_ggx;

// Seabed expanse: flat ring around play area. Alpha fade at outer edge (blend to horizon).
uniform vec4 seabed_color : source_color = vec4(0.22, 0.26, 0.30, 1.0);
uniform float ocean_half : hint_range(100.0, 5000.0) = 2500.0;
uniform float edge_fade_world : hint_range(0.0, 512.0) = 64.0;

varying vec3 local_pos;

void vertex() {
	local_pos = VERTEX;
}

void fragment() {
	// Outer edge at |x|=ocean_half or |z|=ocean_half. Fade alpha near outer boundary.
	float dist_x = ocean_half - abs(local_pos.x);
	float dist_z = ocean_half - abs(local_pos.z);
	float edge_dist = min(dist_x, dist_z);
	float edge_alpha = smoothstep(0.0, edge_fade_world, edge_dist);

	ALBEDO = seabed_color.rgb;
	ALPHA = edge_alpha;
	ROUGHNESS = 0.95;
	METALLIC = 0.05;
}
