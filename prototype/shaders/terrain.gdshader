shader_type spatial;
render_mode blend_mix, depth_prepass_alpha, cull_back, diffuse_burley, specular_schlick_ggx;

// Terrain colors by elevation
uniform vec4 beach_color : source_color = vec4(0.76, 0.70, 0.50, 1.0);
uniform vec4 bog_color : source_color = vec4(0.45, 0.38, 0.25, 1.0);  // Brown bog/myr color
uniform vec4 grass_color : source_color = vec4(0.25, 0.40, 0.18, 1.0);
uniform vec4 forest_color : source_color = vec4(0.15, 0.28, 0.12, 1.0);
uniform vec4 rock_color : source_color = vec4(0.35, 0.33, 0.30, 1.0);
uniform vec4 snow_color : source_color = vec4(0.95, 0.97, 1.0, 1.0);
uniform vec4 farmland_color : source_color = vec4(0.45, 0.35, 0.25, 1.0);  // Season-driven: plowed soil / crop

// Height thresholds (world Y coordinates)
uniform float beach_height : hint_range(-10.0, 50.0) = 5.0;
uniform float bog_height : hint_range(0.0, 50.0) = 15.0;  // Bog zone between beach and grass
uniform float grass_height : hint_range(0.0, 100.0) = 20.0;
uniform float forest_height : hint_range(0.0, 200.0) = 80.0;
uniform float rock_height : hint_range(0.0, 300.0) = 200.0;

// Detail parameters
uniform float detail_scale : hint_range(0.01, 1.0) = 0.1;
uniform float detail_strength : hint_range(0.0, 1.0) = 0.3;
uniform float slope_rock_threshold : hint_range(0.0, 1.0) = 0.7;
uniform float bog_flatness_threshold : hint_range(0.0, 0.5) = 0.15;  // How flat for bog

// Roughness
uniform float base_roughness : hint_range(0.0, 1.0) = 0.85;

// Map edge fade: blend terrain into horizon (infinite depth) at outer edge
uniform float world_size : hint_range(1.0, 2048.0) = 1024.0;
uniform float edge_fade_world : hint_range(0.0, 512.0) = 128.0;  // World units over which alpha goes 0 -> 1
uniform vec3 horizon_blend_color : source_color = vec3(0.22, 0.38, 0.52);  // Match WorldEnvironment ground_horizon

varying vec3 world_pos;
varying vec3 world_normal;
varying float is_bog_tile;  // From vertex color alpha: 1.0 = bog, 0.0 = not bog
varying float is_farmland;  // From UV2.x: 1.0 = farmland tile
varying float farmland_blend;  // From UV2.y: 1.0 = center, 0.0 = edge (blend toward neighbor)

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	world_normal = (MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz;
	is_bog_tile = COLOR.a;  // Read tile type from vertex color alpha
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
	
	// Determine base color by elevation
	vec3 terrain_color;
	
	if (adjusted_height < beach_height) {
		// Beach/shore
		float t = smoothstep(beach_height - 3.0, beach_height, adjusted_height);
		terrain_color = mix(beach_color.rgb, grass_color.rgb, t);
	} else if (is_bog_zone) {
		// Bog/myr - flat lowland areas
		// Add variation within bog for realistic look
		float bog_detail = fbm(world_pos.xz * 0.15);
		vec3 dark_bog = bog_color.rgb * 0.75;  // Darker wet patches
		vec3 light_bog = bog_color.rgb * 1.15;  // Lighter dry patches
		terrain_color = mix(dark_bog, light_bog, bog_detail);
		
		// Add some green tufts
		float tuft_noise = fbm(world_pos.xz * 0.5);
		if (tuft_noise > 0.6) {
			terrain_color = mix(terrain_color, grass_color.rgb * 0.8, (tuft_noise - 0.6) * 2.0);
		}
	} else if (adjusted_height < grass_height) {
		// Grassland
		float t = smoothstep(beach_height, grass_height, adjusted_height);
		terrain_color = mix(grass_color.rgb, forest_color.rgb, t);
	} else if (adjusted_height < forest_height) {
		// Forest zone
		float t = smoothstep(grass_height, forest_height, adjusted_height);
		terrain_color = mix(forest_color.rgb, rock_color.rgb, t);
	} else if (adjusted_height < rock_height) {
		// Rocky highlands
		float t = smoothstep(forest_height, rock_height, adjusted_height);
		terrain_color = mix(rock_color.rgb, snow_color.rgb, t);
	} else {
		// Snow caps
		terrain_color = snow_color.rgb;
	}
	
	// Steep slopes become rocky regardless of height
	if (slope > slope_rock_threshold) {
		float rock_blend = smoothstep(slope_rock_threshold, 1.0, slope);
		terrain_color = mix(terrain_color, rock_color.rgb, rock_blend * 0.7);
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
	
	// Edge fade: blend into horizon color and fade alpha so seabed appears to drop into infinite depth
	float edge_dx = min(world_pos.x, world_size - world_pos.x);
	float edge_dz = min(world_pos.z, world_size - world_pos.z);
	float edge_dist = min(edge_dx, edge_dz);
	float edge_alpha = smoothstep(0.0, edge_fade_world, edge_dist);
	ALBEDO = mix(horizon_blend_color, terrain_color, edge_alpha);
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
