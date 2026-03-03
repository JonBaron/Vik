shader_type spatial;
render_mode blend_mix, depth_prepass_alpha, cull_back, diffuse_burley, specular_schlick_ggx;

// Terrain base colors
uniform vec4 beach_color : source_color = vec4(0.76, 0.70, 0.50, 1.0);
uniform vec4 bog_color : source_color = vec4(0.45, 0.38, 0.25, 1.0);
uniform vec4 grass_color : source_color = vec4(0.25, 0.40, 0.18, 1.0);
uniform vec4 grass_moss : source_color = vec4(0.22, 0.38, 0.20, 1.0);
uniform vec4 grass_yellow_green : source_color = vec4(0.38, 0.48, 0.18, 1.0);
uniform vec4 grass_straw : source_color = vec4(0.52, 0.50, 0.28, 1.0);
uniform vec4 grass_heather : source_color = vec4(0.28, 0.35, 0.22, 1.0);
uniform vec4 grass_bilberry : source_color = vec4(0.20, 0.32, 0.24, 1.0);
uniform vec4 rock_color : source_color = vec4(0.24, 0.22, 0.20, 1.0);
uniform vec4 rock_light : source_color = vec4(0.45, 0.44, 0.42, 1.0);
uniform vec4 rock_rust : source_color = vec4(0.38, 0.28, 0.22, 1.0);
uniform vec4 rock_moss : source_color = vec4(0.28, 0.34, 0.26, 1.0);
uniform vec4 farmland_color : source_color = vec4(0.45, 0.35, 0.25, 1.0);

// Shore / water
uniform float water_level : hint_range(-20.0, 20.0) = 0.0;
uniform float shore_low : hint_range(-20.0, 20.0) = -8.0;   // Below this → pure sand
uniform float shore_high : hint_range(0.0, 40.0) = 14.0;    // Above this → pure grass
uniform vec3 deep_water_color : source_color = vec3(0.02, 0.04, 0.12);
uniform float deep_water_depth_range : hint_range(1.0, 100.0) = 25.0;

// Slope → rock
uniform float slope_rock_low : hint_range(0.0, 0.8) = 0.20;   // Slope below this → no rock
uniform float slope_rock_high : hint_range(0.1, 1.0) = 0.55;  // Slope above this → full rock

// Domain warp: shifts XZ position so all transitions follow organic blobs, not tile edges
uniform float warp_scale : hint_range(0.003, 0.05) = 0.018;     // ~1/warp_scale = blob size in meters
uniform float warp_displacement : hint_range(0.0, 80.0) = 45.0; // Max position shift in world meters
// Additional height scatter: shifts where shore/grass boundary appears
uniform float height_scatter : hint_range(0.0, 12.0) = 6.0;     // ±6m → large organic shore patches

// Micro detail
uniform float detail_scale : hint_range(0.01, 1.0) = 0.1;
uniform float detail_strength : hint_range(0.0, 1.0) = 0.3;
uniform float grass_variation_scale : hint_range(0.005, 0.1) = 0.02;
uniform float rock_variation_scale : hint_range(0.01, 0.08) = 0.03;

// Bog
uniform float bog_height_low : hint_range(-10.0, 20.0) = 2.0;
uniform float bog_height_high : hint_range(5.0, 50.0) = 14.0;
uniform float bog_flatness_threshold : hint_range(0.0, 0.5) = 0.15;

// Roughness
uniform float base_roughness : hint_range(0.0, 1.0) = 0.85;

// Map edge fade
uniform float world_size : hint_range(1.0, 2048.0) = 1024.0;
uniform float edge_fade_world : hint_range(0.0, 512.0) = 128.0;
uniform vec3 horizon_blend_color : source_color = vec3(0.22, 0.38, 0.52);

// Tile grid
uniform bool show_grid = false;
uniform float tile_size : hint_range(0.1, 128.0) = 32.0;
uniform vec4 grid_line_color : source_color = vec4(0.15, 0.12, 0.1, 0.85);
uniform float grid_line_width : hint_range(0.001, 0.2) = 0.015;

varying vec3 world_pos;
varying vec3 world_normal;
varying float is_bog_tile;
varying float is_rocks_tile;
varying float is_farmland;
varying float farmland_blend;

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	world_normal = (MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz;
	is_bog_tile = COLOR.a;
	is_rocks_tile = COLOR.g;
	is_farmland = (UV2.x > 0.5) ? 1.0 : 0.0;
	farmland_blend = UV2.y;
}

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

float noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	float a = hash(i);
	float b = hash(i + vec2(1.0, 0.0));
	float c = hash(i + vec2(0.0, 1.0));
	float d = hash(i + vec2(1.0, 1.0));
	return mix(mix(a, b, f.x), mix(c, d, f.x), f.y);
}

float fbm(vec2 p) {
	float value = 0.0;
	float amplitude = 0.5;
	for (int i = 0; i < 4; i++) {
		value += amplitude * noise(p);
		p *= 2.0;
		amplitude *= 0.5;
	}
	return value;
}

float bump(float t, float center, float half_width) {
	return smoothstep(center - half_width, center, t) * smoothstep(center + half_width, center, t);
}

vec3 blend_grass_six(float t) {
	const float hw = 0.32;
	float w0 = bump(t, 0.08, hw);
	float w1 = bump(t, 0.26, hw);
	float w2 = bump(t, 0.44, hw);
	float w3 = bump(t, 0.58, hw);
	float w4 = bump(t, 0.74, hw);
	float w5 = bump(t, 0.92, hw);
	float sum = max(w0 + w1 + w2 + w3 + w4 + w5, 0.0001);
	return (w0 * grass_color.rgb + w1 * grass_moss.rgb + w2 * grass_yellow_green.rgb
		+ w3 * grass_straw.rgb + w4 * grass_heather.rgb + w5 * grass_bilberry.rgb) / sum;
}

vec3 blend_rock_four(float t) {
	const float hw = 0.38;
	float w0 = bump(t, 0.18, hw);
	float w1 = bump(t, 0.42, hw);
	float w2 = bump(t, 0.64, hw);
	float w3 = bump(t, 0.86, hw);
	float sum = max(w0 + w1 + w2 + w3, 0.0001);
	return (w0 * rock_color.rgb + w1 * rock_light.rgb + w2 * rock_rust.rgb + w3 * rock_moss.rgb) / sum;
}

void fragment() {
	float height = world_pos.y;
	float slope = 1.0 - abs(dot(normalize(world_normal), vec3(0.0, 1.0, 0.0)));

	// --- Domain warp ---
	// Shift the sampling position by large-scale noise so all biome boundaries
	// follow organic blob shapes instead of tile grid lines.
	float wx = fbm(world_pos.xz * warp_scale + vec2(0.0, 73.4));
	float wz = fbm(world_pos.xz * warp_scale + vec2(173.0, 0.0));
	vec2 warped_xz = world_pos.xz + (vec2(wx, wz) - 0.5) * 2.0 * warp_displacement;

	// Warp the effective height for shore/grass transition.
	// The actual geometry is unchanged – we only shift where the color boundary appears.
	float height_noise = fbm(warped_xz * warp_scale + vec2(50.0, 50.0));
	float effective_height = height + (height_noise - 0.5) * 2.0 * height_scatter;

	// --- Shore: sand ↔ grass using warped height ---
	float beach_t = smoothstep(shore_low, shore_high, effective_height);

	// --- Grass & rock color variation (use warped_xz so patch edges don't align to tiles) ---
	vec3 grass_region = blend_grass_six(fbm(warped_xz * grass_variation_scale + height * 0.015));
	vec3 rock_region  = blend_rock_four(fbm(warped_xz * rock_variation_scale + vec2(height * 0.02 + 50.0, 0.0)));
	grass_region = mix(grass_color.rgb, grass_region, 0.97);
	rock_region  = mix(rock_color.rgb,  rock_region,  0.97);

	// --- Rock: slope-based with warp so boundary is an organic blob, not grid-aligned ---
	// Use a DIFFERENT noise offset so rock-scatter blobs are independent from shore-scatter blobs.
	float slope_noise = fbm(warped_xz * warp_scale + vec2(7.3, 131.0));
	float scattered_slope = slope + (slope_noise - 0.5) * 2.0 * 0.20;  // ±0.20 max slope scatter

	float rock_t = smoothstep(slope_rock_low, slope_rock_high, scattered_slope);

	// Rocks tile gets a moderate extra rock bias – but NOT a hard floor, so scatter still works.
	if (is_rocks_tile > 0.5) {
		rock_t = clamp(rock_t + 0.45, 0.0, 1.0);
	}

	// --- Compose flat color then blend in rock ---
	vec3 flat_color = mix(beach_color.rgb, grass_region, beach_t);
	vec3 terrain_color = mix(flat_color, rock_region, rock_t);

	// Under water: fade toward deep blue
	float adjusted_height = height + fbm(world_pos.xz * detail_scale) * 3.0;
	if (adjusted_height < water_level) {
		float depth_under = water_level - adjusted_height;
		float deep_t = smoothstep(0.0, deep_water_depth_range, depth_under);
		terrain_color = mix(terrain_color, deep_water_color, deep_t);
	}

	// --- Bog (only on bog-marked tiles) ---
	if (is_bog_tile > 0.5 && effective_height > bog_height_low && effective_height < bog_height_high && slope < bog_flatness_threshold) {
		float bog_detail = fbm(world_pos.xz * 0.15);
		vec3 bog_mix = mix(bog_color.rgb * 0.75, bog_color.rgb * 1.15, bog_detail);
		float tuft = fbm(world_pos.xz * 0.5);
		if (tuft > 0.6) {
			bog_mix = mix(bog_mix, grass_region * 0.8, (tuft - 0.6) * 2.0);
		}
		terrain_color = mix(terrain_color, bog_mix, 0.88);
	}

	// --- Farmland ---
	if (is_farmland > 0.5) {
		float farm_noise = fbm(world_pos.xz * 0.08);
		vec3 farm_color = farmland_color.rgb * (0.92 + farm_noise * 0.16);
		float fb = clamp(farmland_blend + (fbm(warped_xz * 0.045 + 300.0) - 0.5) * 0.8, 0.0, 1.0);
		terrain_color = mix(terrain_color, farm_color, fb);
	}

	// Micro detail
	if (is_farmland <= 0.5 || farmland_blend < 0.99) {
		float detail = fbm(world_pos.xz * detail_scale * 5.0);
		terrain_color *= 0.85 + detail * detail_strength;
		terrain_color = mix(terrain_color, terrain_color * 1.1, fbm(world_pos.xz * 0.02) * 0.2);
	}

	// Edge fade
	float edge_dx = min(world_pos.x, world_size - world_pos.x);
	float edge_dz = min(world_pos.z, world_size - world_pos.z);
	float edge_alpha = smoothstep(0.0, edge_fade_world, min(edge_dx, edge_dz));

	ALBEDO = terrain_color;

	if (show_grid) {
		float frac_x = fract(world_pos.x / tile_size);
		float frac_z = fract(world_pos.z / tile_size);
		float dist_x = min(frac_x, 1.0 - frac_x);
		float dist_z = min(frac_z, 1.0 - frac_z);
		float line_factor = max(1.0 - smoothstep(0.0, grid_line_width, dist_x),
		                        1.0 - smoothstep(0.0, grid_line_width, dist_z)) * grid_line_color.a;
		ALBEDO = mix(ALBEDO, grid_line_color.rgb, line_factor);
	}

	ALPHA = edge_alpha;

	float roughness_value = base_roughness;
	if (is_bog_tile > 0.5) {
		roughness_value = 0.95;
	} else if (is_farmland > 0.5) {
		roughness_value = 0.92;
	} else {
		roughness_value = base_roughness - slope * 0.2;
	}
	ROUGHNESS = roughness_value;
	METALLIC = 0.0;

	float nx = fbm(world_pos.xz * detail_scale * 10.0 + vec2(0.1, 0.0)) - 0.5;
	float nz = fbm(world_pos.xz * detail_scale * 10.0 + vec2(0.0, 0.1)) - 0.5;
	NORMAL = normalize(NORMAL + vec3(nx, 0.0, nz) * 0.15);
}
