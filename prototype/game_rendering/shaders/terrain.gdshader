shader_type spatial;
render_mode blend_mix, depth_prepass_alpha, cull_back, diffuse_burley, specular_schlick_ggx;

#include "res://game_rendering/shaders/exploration_fog.gdshaderinc"

// Terrain base colors – Norwegian coastal summer palette (muted, natural)
uniform vec4 beach_color : source_color = vec4(0.64, 0.60, 0.48, 1.0);

// Underwater seabed: mud, sand, rock, seaweed – blended in large organic patches
uniform vec4 underwater_mud : source_color = vec4(0.38, 0.32, 0.26, 1.0);      // Brun gjørme
uniform vec4 underwater_sand : source_color = vec4(0.52, 0.48, 0.40, 1.0);     // Sand
uniform vec4 underwater_rock : source_color = vec4(0.28, 0.30, 0.32, 1.0);     // Stein
uniform vec4 underwater_seaweed : source_color = vec4(0.22, 0.32, 0.24, 1.0); // Tang/tare
uniform float underwater_variation_scale : hint_range(0.002, 0.03) = 0.008;    // Larger patches than grass
uniform vec4 grass_color : source_color = vec4(0.28, 0.38, 0.22, 1.0);
uniform vec4 grass_moss : source_color = vec4(0.24, 0.34, 0.22, 1.0);
uniform vec4 grass_yellow_green : source_color = vec4(0.34, 0.40, 0.22, 1.0);
uniform vec4 grass_straw : source_color = vec4(0.44, 0.42, 0.28, 1.0);
uniform vec4 grass_heather : source_color = vec4(0.28, 0.32, 0.24, 1.0);
uniform vec4 grass_bilberry : source_color = vec4(0.22, 0.30, 0.24, 1.0);
// Ground cover biomes (weights per vertex in UV = (dry grass, yellow moss), from BiomeMap)
uniform vec4 grass_dry : source_color = vec4(0.66, 0.58, 0.34, 1.0);
uniform vec4 moss_green : source_color = vec4(0.34, 0.44, 0.18, 1.0);
uniform vec4 moss_yellow : source_color = vec4(0.70, 0.60, 0.26, 1.0);
uniform float moss_threshold : hint_range(0.4, 1.0) = 0.58;  // higher = less moss on bare rock
uniform vec4 rock_color : source_color = vec4(0.30, 0.29, 0.27, 1.0);
uniform vec4 rock_light : source_color = vec4(0.46, 0.45, 0.43, 1.0);
uniform vec4 rock_rust : source_color = vec4(0.36, 0.28, 0.24, 1.0);
uniform vec4 rock_moss : source_color = vec4(0.28, 0.33, 0.26, 1.0);
// Red granite biome (weight per vertex in COLOR.b, from BiomeMap: world seed + tile x/y)
uniform vec4 red_rock_dark : source_color = vec4(0.40, 0.30, 0.26, 1.0);
uniform vec4 red_rock_color : source_color = vec4(0.56, 0.41, 0.33, 1.0);
uniform vec4 red_rock_light : source_color = vec4(0.70, 0.55, 0.45, 1.0);
uniform float red_outcrop_boost : hint_range(0.0, 0.2) = 0.07;  // red biome shows more bare rock
// Orange crustose lichen (Xanthoria) on bare coastal rock
uniform vec4 lichen_color : source_color = vec4(0.80, 0.42, 0.12, 1.0);
uniform float lichen_strength : hint_range(0.0, 1.0) = 0.75;
uniform float lichen_threshold_grey : hint_range(0.4, 1.0) = 0.68;  // higher = less lichen
uniform float lichen_threshold_red : hint_range(0.4, 1.0) = 0.54;
uniform vec4 farmland_color : source_color = vec4(0.42, 0.36, 0.26, 1.0);
uniform vec4 snow_color : source_color = vec4(0.88, 0.90, 0.92, 1.0);
uniform float snow_amount : hint_range(0.0, 1.0) = 0.0;

// Shore / water
uniform float water_level : hint_range(-20.0, 20.0) = 0.0;
uniform float shore_low : hint_range(-20.0, 20.0) = -8.0;   // Below this → pure sand
uniform float shore_high : hint_range(0.0, 40.0) = 14.0;    // Above this → pure grass

// Slope → rock
uniform float slope_rock_low : hint_range(0.0, 0.8) = 0.20;   // Slope below this → no rock
uniform float slope_rock_high : hint_range(0.1, 1.0) = 0.55;  // Slope above this → full rock

// Bare rock outcrops on gentle ground (Vestland coast: thin soil over granite/gneiss)
uniform float outcrop_scale : hint_range(0.005, 0.2) = 0.04;
uniform float outcrop_threshold : hint_range(0.3, 0.8) = 0.56;  // fbm level above which rock shows through
uniform float outcrop_strength : hint_range(0.0, 1.0) = 0.85;

// Wet band just above the waterline (spray and swell run-up), darker and smoother
uniform float wet_band_height : hint_range(0.0, 3.0) = 0.9;

// Sand gate: sand only appears on surfaces flatter than this slope (~10°)
// Non-flat low areas use rock color instead of sand
uniform float sand_flat_max : hint_range(0.0, 0.4) = 0.17;    // Slope above this → no sand (rock replaces it)
uniform float sand_flat_min : hint_range(0.0, 0.2) = 0.03;    // Slope below this → full sand allowed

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


// Roughness
uniform float base_roughness : hint_range(0.0, 1.0) = 0.85;

// Map edge fade: at outer extent of seabed expanse (not at tile world edge)
uniform float world_size : hint_range(1.0, 2048.0) = 1024.0;
uniform float edge_fade_outer : hint_range(0.0, 4096.0) = 2500.0;  // half-extent of seabed from center
uniform float edge_fade_world : hint_range(0.0, 512.0) = 128.0;
uniform vec3 horizon_blend_color : source_color = vec3(0.28, 0.36, 0.44);
// Deep water: blend toward very dark blue when approaching outer edge (far from center)
uniform vec3 deep_water_color : source_color = vec3(0.02, 0.04, 0.10);  // Very dark inky blue (discernible blue tint)
uniform float deep_water_blend_start : hint_range(0.0, 4096.0) = 900.0;   // Distance from center where blend begins
uniform float deep_water_blend_extent : hint_range(0.0, 3000.0) = 1600.0; // Blend zone width; wider = smoother transition

// Tile grid
uniform bool show_grid = false;
uniform float tile_size : hint_range(0.1, 128.0) = 32.0;
uniform vec4 grid_line_color : source_color = vec4(0.15, 0.12, 0.1, 0.85);
uniform float grid_line_width : hint_range(0.001, 0.2) = 0.015;

varying vec3 world_pos;
varying vec3 world_normal;
varying float rocks_tile_weight;
varying float farmland_blend;
varying float red_granite;
varying vec2 ground_cover;

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	world_normal = (MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz;
	// COLOR.g / UV2 are soft weights that bleed into neighbour tiles (see TerrainMeshBuilder).
	rocks_tile_weight = COLOR.g;
	farmland_blend = max(UV2.x, UV2.y);
	red_granite = COLOR.b;
	ground_cover = UV;
}

float hash(vec2 p) {
	// Sine-free hash (Dave Hoskins): sin() of large world coordinates loses fp32 precision
	// on the GPU and turns into visible stripes across the map.
	vec3 p3 = fract(vec3(p.xyx) * 0.1031);
	p3 += dot(p3, p3.yzx + 33.33);
	return fract((p3.x + p3.y) * p3.z);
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

// Underwater seabed: mud, sand, rock, seaweed – larger patches (hw 0.42)
vec3 blend_underwater_four(float t) {
	const float hw = 0.42;
	float w0 = bump(t, 0.12, hw);
	float w1 = bump(t, 0.38, hw);
	float w2 = bump(t, 0.62, hw);
	float w3 = bump(t, 0.88, hw);
	float sum = max(w0 + w1 + w2 + w3, 0.0001);
	return (w0 * underwater_mud.rgb + w1 * underwater_sand.rgb + w2 * underwater_rock.rgb + w3 * underwater_seaweed.rgb) / sum;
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
	float rock_var = fbm(warped_xz * rock_variation_scale + vec2(height * 0.02 + 50.0, 0.0));
	vec3 rock_region  = blend_rock_four(rock_var);
	grass_region = mix(grass_color.rgb, grass_region, 0.97);
	rock_region  = mix(rock_color.rgb,  rock_region,  0.97);

	// --- Ground cover biomes: green ↔ dry yellow grass, green ↔ yellow moss on rock ---
	float dry_t = smoothstep(0.25, 0.75, ground_cover.x + (fbm(warped_xz * 0.03 + vec2(211.0, 5.0)) - 0.5) * 0.4);
	float dry_var = fbm(warped_xz * 0.12 + vec2(17.0, 151.0));
	grass_region = mix(grass_region, mix(grass_dry.rgb, grass_straw.rgb, dry_var * 0.6) * (0.92 + dry_var * 0.16), dry_t * 0.8);
	float yellow_moss_t = smoothstep(0.25, 0.75, ground_cover.y + (fbm(warped_xz * 0.03 + vec2(61.0, 233.0)) - 0.5) * 0.4);
	vec3 moss_col = mix(moss_green.rgb, moss_yellow.rgb, yellow_moss_t);

	// --- Bedrock biome: grey granite ↔ red granite, edge broken up by noise ---
	float red_t = smoothstep(0.3, 0.7, red_granite + (fbm(warped_xz * 0.02 + vec2(91.0, 37.0)) - 0.5) * 0.35);
	vec3 red_region = mix(red_rock_dark.rgb, red_rock_color.rgb, smoothstep(0.2, 0.5, rock_var));
	red_region = mix(red_region, red_rock_light.rgb, smoothstep(0.5, 0.8, rock_var));
	rock_region = mix(rock_region, red_region, red_t);

	// --- Rock: slope-based with warp so boundary is an organic blob, not grid-aligned ---
	// Use a DIFFERENT noise offset so rock-scatter blobs are independent from shore-scatter blobs.
	float slope_noise = fbm(warped_xz * warp_scale + vec2(7.3, 131.0));
	float scattered_slope = slope + (slope_noise - 0.5) * 2.0 * 0.20;  // ±0.20 max slope scatter

	float rock_t = smoothstep(slope_rock_low, slope_rock_high, scattered_slope);

	float outcrop = fbm(warped_xz * outcrop_scale + vec2(400.0, 211.0));
	outcrop += (fbm(world_pos.xz * outcrop_scale * 4.0 + vec2(19.0, 7.0)) - 0.5) * 0.25;
	float outcrop_thr = outcrop_threshold - red_t * red_outcrop_boost;
	rock_t = max(rock_t, smoothstep(outcrop_thr, outcrop_thr + 0.06, outcrop) * outcrop_strength);

	// Rocks tiles add a soft extra rock bias that fades across tile edges.
	rock_t = clamp(rock_t + rocks_tile_weight * 0.45, 0.0, 1.0);

	// --- Compose base color: sand only on flat surfaces, rock elsewhere at low height ---
	// flatness = 1 on surfaces ≤ ~10°, fades to 0 on steeper slopes
	float flatness = smoothstep(sand_flat_max, sand_flat_min, slope);
	// Flat  surfaces: sand↔grass transition by warped height (beach as now)
	// Angled surfaces: rock↔grass transition (no sand – low non-flat areas are rocky)
	vec3 flat_color  = mix(beach_color.rgb, grass_region, beach_t);
	vec3 rocky_color = mix(rock_region,     grass_region, beach_t);
	vec3 base_color  = mix(rocky_color, flat_color, flatness);
	// Bare rock: blotchy lichen/weathering, dark joints and a mossy rim where it meets the turf
	float rock_blotch = fbm(warped_xz * 0.3 + vec2(31.0, 17.0));
	float joints = 1.0 - smoothstep(0.0, 0.03, abs(fbm(world_pos.xz * 0.11 + vec2(5.0, 9.0)) - 0.5));
	vec3 rock_surface = rock_region * (0.8 + rock_blotch * 0.4) * (1.0 - joints * 0.22);
	float rock_rim = clamp(rock_t * (1.0 - rock_t) * 4.0, 0.0, 1.0);
	float lichen_thr = mix(lichen_threshold_grey, lichen_threshold_red, red_t);
	float lichen = smoothstep(lichen_thr, lichen_thr + 0.05, fbm(world_pos.xz * 0.6 + vec2(13.0, 77.0)));
	lichen *= smoothstep(0.35, 0.55, fbm(world_pos.xz * 2.7 + vec2(3.0, 41.0)));
	rock_surface = mix(rock_surface, lichen_color.rgb * (0.85 + rock_blotch * 0.3), lichen * lichen_strength * (1.0 - joints));
	float moss = smoothstep(moss_threshold, moss_threshold + 0.06, fbm(world_pos.xz * 0.35 + vec2(57.0, 19.0)));
	moss *= smoothstep(0.3, 0.5, fbm(world_pos.xz * 1.9 + vec2(71.0, 3.0))) * (1.0 - lichen);
	rock_surface = mix(rock_surface, moss_col * (0.85 + rock_blotch * 0.3), moss * 0.85);
	rock_surface = mix(rock_surface, mix(rock_moss.rgb, moss_col, 0.5) * 0.85, rock_rim * 0.5);
	vec3 terrain_color = mix(base_color, rock_surface, rock_t);

	// --- Snow Cover ---
	// Apply snow before underwater, so underwater isn't affected.
	terrain_color = mix(terrain_color, snow_color.rgb, snow_amount);

	// --- Underwater: mud, sand, rock, seaweed in large organic patches ---
	vec3 underwater_region = blend_underwater_four(fbm(warped_xz * underwater_variation_scale + height * 0.012));
	underwater_region = mix(underwater_sand.rgb, underwater_region, 0.92);
	vec3 underwater_base = mix(underwater_rock.rgb, underwater_region, flatness);
	float underwater_t = smoothstep(water_level, water_level - 2.5, height);
	terrain_color = mix(terrain_color, underwater_base, underwater_t);
	float wet_t = (1.0 - smoothstep(water_level, water_level + wet_band_height * (0.6 + 0.8 * fbm(world_pos.xz * 0.15)), height))
		* (1.0 - underwater_t) * (1.0 - snow_amount * 0.5);
	terrain_color *= mix(1.0, 0.75, wet_t);

	// --- Farmland (soft weight across tile edges; skip when underwater) ---
	if (farmland_blend > 0.01 && underwater_t < 0.5) {
		float farm_noise = fbm(world_pos.xz * 0.08);
		vec3 farm_color = farmland_color.rgb * (0.92 + farm_noise * 0.16);
		// Mild irregularity so the soft falloff does not look circular; keep amplitude low
		// so neighbour bleed stays visible and square tile silhouettes do not return.
		float edge_noise = (fbm(warped_xz * 0.045 + 300.0) - 0.5) * 0.28 * farmland_blend;
		float fb = clamp(farmland_blend + edge_noise, 0.0, 1.0);
		terrain_color = mix(terrain_color, farm_color, fb);
	}

	// Micro detail (fade out on solid farmland so the field stays calmer)
	if (farmland_blend < 0.99) {
		float detail = fbm(world_pos.xz * detail_scale * 5.0);
		float detail_mix = 1.0 - smoothstep(0.4, 0.99, farmland_blend);
		vec3 detailed = terrain_color * (0.85 + detail * detail_strength);
		detailed = mix(detailed, detailed * 1.1, fbm(world_pos.xz * 0.02) * 0.2);
		terrain_color = mix(terrain_color, detailed, detail_mix);
	}

	// Edge fade at outer extent of seabed expanse (center ± edge_fade_outer)
	float center = world_size * 0.5;
	float edge_left = center - edge_fade_outer;
	float edge_right = center + edge_fade_outer;
	float edge_dx = min(world_pos.x - edge_left, edge_right - world_pos.x);
	float edge_dz = min(world_pos.z - edge_left, edge_right - world_pos.z);
	float edge_alpha = smoothstep(0.0, edge_fade_world, min(edge_dx, edge_dz));

	// Deep water: blend toward very dark blue when approaching outer edge (far from center)
	float dist_from_center = length(world_pos.xz - vec2(center, center));
	float deep_water_t = smoothstep(deep_water_blend_start, deep_water_blend_start + deep_water_blend_extent, dist_from_center);
	terrain_color = mix(terrain_color, deep_water_color, deep_water_t);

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

	float roughness_value = mix(base_roughness - slope * 0.2, 0.92, farmland_blend);
	ROUGHNESS = mix(roughness_value, 0.5, wet_t);
	METALLIC = 0.0;

	float nx = fbm(world_pos.xz * detail_scale * 10.0 + vec2(0.1, 0.0)) - 0.5;
	float nz = fbm(world_pos.xz * detail_scale * 10.0 + vec2(0.0, 0.1)) - 0.5;
	NORMAL = normalize(NORMAL + vec3(nx, 0.0, nz) * 0.15);
	if (exploration_enabled) {
		vec3 deck = exploration_deck(world_pos, CAMERA_POSITION_WORLD);
		float cloud = exploration_cloud(deck.xy, TIME);
		vec2 fog = exploration_amounts(exploration_known(world_pos.xz), cloud);
		float memory = mix(1.0, exploration_memory_brightness, fog.y);
		ALBEDO = mix(ALBEDO, vec3(dot(ALBEDO, vec3(0.3, 0.59, 0.11))), fog.y * 0.4) * memory;
		EMISSION *= memory;
		SPECULAR *= memory;
		ALBEDO = mix(ALBEDO, vec3(0.0), fog.x);
		EMISSION = mix(EMISSION, exploration_cloud_color(cloud), fog.x);
		METALLIC = mix(METALLIC, 0.0, fog.x);
		SPECULAR = mix(SPECULAR, 0.0, fog.x);
		ROUGHNESS = mix(ROUGHNESS, 1.0, fog.x);
		ALPHA = mix(ALPHA, exploration_horizon_alpha(deck.z), fog.x);
	}
}
