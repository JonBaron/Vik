shader_type spatial;
render_mode blend_mix, depth_prepass_alpha, cull_back, diffuse_burley, specular_schlick_ggx;

// Terrain colors (slope-driven: flat = grass, steep = rock; height only for beach/bog)
uniform vec4 beach_color : source_color = vec4(0.76, 0.70, 0.50, 1.0);
uniform vec4 bog_color : source_color = vec4(0.45, 0.38, 0.25, 1.0);  // Brown bog/myr color
uniform vec4 grass_color : source_color = vec4(0.25, 0.40, 0.18, 1.0);
uniform vec4 grass_moss : source_color = vec4(0.22, 0.38, 0.20, 1.0);  // Mosegrønt
uniform vec4 grass_yellow_green : source_color = vec4(0.38, 0.48, 0.18, 1.0);  // Gul-grønt
uniform vec4 grass_straw : source_color = vec4(0.52, 0.50, 0.28, 1.0);  // Gress-gult / strå
uniform vec4 grass_heather : source_color = vec4(0.28, 0.35, 0.22, 1.0);  // Lyng-grønt
uniform vec4 grass_bilberry : source_color = vec4(0.20, 0.32, 0.24, 1.0);  // Blåbærlyng-grønt
uniform vec4 rock_color : source_color = vec4(0.24, 0.22, 0.20, 1.0);  // Dark rock/fjell (base)
uniform vec4 rock_light : source_color = vec4(0.45, 0.44, 0.42, 1.0);  // Lys grå
uniform vec4 rock_rust : source_color = vec4(0.38, 0.28, 0.22, 1.0);  // Brun/rust
uniform vec4 rock_moss : source_color = vec4(0.28, 0.34, 0.26, 1.0);  // Mose på stein
uniform vec4 farmland_color : source_color = vec4(0.45, 0.35, 0.25, 1.0);  // Season-driven: plowed soil / crop

// Height for water/shore and bog zones
uniform float water_level : hint_range(-20.0, 20.0) = 0.0;  // Below this = under water (flat → beach_color, steep → rock)
uniform float beach_band_height : hint_range(0.0, 30.0) = 4.0;  // Height above water_level over which sand blends to grass; grass starts at water_level + this
uniform vec3 deep_water_color : source_color = vec3(0.02, 0.04, 0.12);  // Deep dark blue; terrain under water blends toward this with depth
uniform float deep_water_depth_range : hint_range(1.0, 100.0) = 25.0;   // Depth (m) under water over which color goes to deep_water_color
uniform float beach_height : hint_range(-10.0, 50.0) = 5.0;  // Used for bog zone lower bound
uniform float bog_height : hint_range(0.0, 50.0) = 15.0;  // Bog zone between beach and grass

// Detail parameters
uniform float detail_scale : hint_range(0.01, 1.0) = 0.1;
uniform float detail_strength : hint_range(0.0, 1.0) = 0.3;
uniform float slope_rock_threshold : hint_range(0.0, 1.0) = 0.15;  // Slope above this → rock (0=flat, 1=vertical); low = more visible on smooth meshes
uniform float bog_flatness_threshold : hint_range(0.0, 0.5) = 0.15;  // How flat for bog
uniform float grass_variation_scale : hint_range(0.005, 0.1) = 0.02;  // FBM scale for grass color regions
uniform float rock_variation_scale : hint_range(0.01, 0.08) = 0.03;  // FBM scale for rock color regions

// Roughness
uniform float base_roughness : hint_range(0.0, 1.0) = 0.85;

// Map edge fade: blend terrain into horizon (infinite depth) at outer edge
uniform float world_size : hint_range(1.0, 2048.0) = 1024.0;
uniform float edge_fade_world : hint_range(0.0, 512.0) = 128.0;  // World units over which alpha goes 0 -> 1
uniform vec3 horizon_blend_color : source_color = vec3(0.22, 0.38, 0.52);  // Match WorldEnvironment ground_horizon

// Tile grid: draw a line exactly on tile boundaries (set tile_size to WorldGrid.TILE_SIZE)
uniform bool show_grid = false;  // Toggle with T key; default off
uniform float tile_size : hint_range(0.1, 128.0) = 32.0;
uniform vec4 grid_line_color : source_color = vec4(0.15, 0.12, 0.1, 0.85);  // Dark line at tile edges
uniform float grid_line_width : hint_range(0.001, 0.2) = 0.015;  // As fraction of tile (0.015 = 1.5% of tile)

varying vec3 world_pos;
varying vec3 world_normal;
varying float is_bog_tile;  // From vertex color alpha: 1.0 = bog, 0.0 = not bog
varying float is_steep;    // From vertex color red: 1.0 = steep terrace/cliff → force rock/fjell
varying float is_farmland;  // From UV2.x: 1.0 = farmland tile
varying float farmland_blend;  // From UV2.y: 1.0 = center, 0.0 = edge (blend toward neighbor)

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	world_normal = (MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz;
	is_bog_tile = COLOR.a;  // Read tile type from vertex color alpha
	is_steep = COLOR.r;     // Steep quad flag: mesh sets 1.0 on bratte overganger so shader always uses rock
	is_farmland = (UV2.x > 0.5) ? 1.0 : 0.0;
	farmland_blend = UV2.y;
}

// Simple noise function for detail variation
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

// Soft overlapping bumps (half_width) so transitions are smooth, no hard bands.
float bump(float t, float center, float half_width) {
	return smoothstep(center - half_width, center, t) * smoothstep(center + half_width, center, t);
}

// Six-way grass: wide overlaps so no visible banding.
vec3 blend_grass_six(float t) {
	const float hw = 0.32;
	float w0 = bump(t, 0.08, hw);
	float w1 = bump(t, 0.26, hw);
	float w2 = bump(t, 0.44, hw);
	float w3 = bump(t, 0.58, hw);
	float w4 = bump(t, 0.74, hw);
	float w5 = bump(t, 0.92, hw);
	float sum = w0 + w1 + w2 + w3 + w4 + w5;
	sum = max(sum, 0.0001);
	return (w0 * grass_color.rgb + w1 * grass_moss.rgb + w2 * grass_yellow_green.rgb
		+ w3 * grass_straw.rgb + w4 * grass_heather.rgb + w5 * grass_bilberry.rgb) / sum;
}

// Four-way rock: wide overlaps to avoid sharp stripes on cliffs.
vec3 blend_rock_four(float t) {
	const float hw = 0.38;
	float w0 = bump(t, 0.18, hw);
	float w1 = bump(t, 0.42, hw);
	float w2 = bump(t, 0.64, hw);
	float w3 = bump(t, 0.86, hw);
	float sum = w0 + w1 + w2 + w3;
	sum = max(sum, 0.0001);
	return (w0 * rock_color.rgb + w1 * rock_light.rgb + w2 * rock_rust.rgb + w3 * rock_moss.rgb) / sum;
}

void fragment() {
	float height = world_pos.y;
	
	// Calculate slope from normal (0 = flat, 1 = vertical)
	float slope = 1.0 - abs(dot(normalize(world_normal), vec3(0.0, 1.0, 0.0)));
	
	// Add noise variation to height for natural transitions
	float height_noise = fbm(world_pos.xz * detail_scale) * 5.0;
	float adjusted_height = height + height_noise;
	
	// Bog/myr - only on tiles marked as bog (vertex alpha = 1.0)
	// Plus height/slope requirements for natural look
	float bog_noise = fbm(world_pos.xz * 0.03);
	bool is_bog_zone = is_bog_tile > 0.5 
					   && adjusted_height > beach_height && adjusted_height < bog_height 
					   && slope < bog_flatness_threshold;
	
	// Base color: steep → rock (multi-tone); flat → grass (multi-tone) or beach
	// Vertex is_steep (COLOR.r): mesh marks bratte terrasse-overganger so they always get fjellfarge
	float rock_blend = smoothstep(slope_rock_threshold, slope_rock_threshold + 0.25, slope);
	rock_blend = max(rock_blend, (is_steep > 0.5 ? 1.0 : 0.0));
	float grass_start = water_level + beach_band_height;
	// Include height in FBM input to break horizontal banding on cliffs (same xz at different y → different color).
	vec2 grass_uv = world_pos.xz * grass_variation_scale + world_pos.y * 0.015;
	vec2 rock_uv = world_pos.xz * rock_variation_scale + vec2(world_pos.y * 0.02, 0.0) + 50.0;
	vec3 grass_region = blend_grass_six(fbm(grass_uv));
	vec3 rock_region = blend_rock_four(fbm(rock_uv));
	// Light damp toward base only to avoid harsh white patches; keep variation visible.
	grass_region = mix(grass_color.rgb, grass_region, 0.97);
	rock_region = mix(rock_color.rgb, rock_region, 0.97);
	vec3 flat_color;
	if (adjusted_height < water_level) {
		flat_color = beach_color.rgb;
	} else if (adjusted_height < grass_start) {
		float t = smoothstep(water_level, grass_start, adjusted_height);
		flat_color = mix(beach_color.rgb, grass_region, t);
	} else {
		flat_color = grass_region;
	}
	vec3 terrain_color = mix(flat_color, rock_region, rock_blend);
	
	// Under water: blend toward deep dark blue the deeper it gets
	if (adjusted_height < water_level) {
		float depth_under = water_level - adjusted_height;
		float deep_t = smoothstep(0.0, deep_water_depth_range, depth_under);
		terrain_color = mix(terrain_color, deep_water_color, deep_t);
	}
	
	if (is_bog_zone) {
		// Bog/myr - flat lowland areas
		float bog_detail = fbm(world_pos.xz * 0.15);
		vec3 dark_bog = bog_color.rgb * 0.75;
		vec3 light_bog = bog_color.rgb * 1.15;
		terrain_color = mix(dark_bog, light_bog, bog_detail);
		float tuft_noise = fbm(world_pos.xz * 0.5);
		if (tuft_noise > 0.6) {
			terrain_color = mix(terrain_color, grass_region * 0.8, (tuft_noise - 0.6) * 2.0);
		}
	}
	
	// Farmland: blend toward neighbor at tile edges (farmland_blend 0 = edge, 1 = center)
	if (is_farmland > 0.5) {
		float farm_noise = fbm(world_pos.xz * 0.08);
		vec3 farm_color = farmland_color.rgb * (0.92 + farm_noise * 0.16);
		terrain_color = mix(terrain_color, farm_color, farmland_blend);
	}
	
	// Add detail variation (skip for farmland center to keep soil look)
	if (is_farmland <= 0.5 || farmland_blend < 0.99) {
		float detail = fbm(world_pos.xz * detail_scale * 5.0);
		terrain_color *= 0.85 + detail * detail_strength;
		float color_variation = fbm(world_pos.xz * 0.02);
		terrain_color = mix(terrain_color, terrain_color * 1.1, color_variation * 0.2);
	}
	
	// Edge fade: blend terrain to fully transparent at map edge
	float edge_dx = min(world_pos.x, world_size - world_pos.x);
	float edge_dz = min(world_pos.z, world_size - world_pos.z);
	float edge_dist = min(edge_dx, edge_dz);
	float edge_alpha = smoothstep(0.0, edge_fade_world, edge_dist);
	ALBEDO = terrain_color;

	// Tile grid: color exactly at tile boundaries (when show_grid enabled)
	if (show_grid) {
		float frac_x = fract(world_pos.x / tile_size);
		float frac_z = fract(world_pos.z / tile_size);
		float dist_frac_x = min(frac_x, 1.0 - frac_x);
		float dist_frac_z = min(frac_z, 1.0 - frac_z);
		float line_x = 1.0 - smoothstep(0.0, grid_line_width, dist_frac_x);
		float line_z = 1.0 - smoothstep(0.0, grid_line_width, dist_frac_z);
		float line_factor = max(line_x, line_z) * grid_line_color.a;
		ALBEDO = mix(ALBEDO, grid_line_color.rgb, line_factor);
	}

	ALPHA = edge_alpha;
	
	// Bog is rougher/matte; farmland matte (soil); rocky slopes slightly shinier
	float roughness_value = base_roughness;
	if (is_bog_zone) {
		roughness_value = 0.95;  // Very matte bog
	} else if (is_farmland > 0.5) {
		roughness_value = 0.92;  // Matte soil
	} else {
		roughness_value = base_roughness - slope * 0.2;
	}
	ROUGHNESS = roughness_value;
	METALLIC = 0.0;
	
	// Subtle normal perturbation for micro-detail
	float nx = fbm(world_pos.xz * detail_scale * 10.0 + vec2(0.1, 0.0)) - 0.5;
	float nz = fbm(world_pos.xz * detail_scale * 10.0 + vec2(0.0, 0.1)) - 0.5;
	NORMAL = normalize(NORMAL + vec3(nx, 0.0, nz) * 0.15);
}
