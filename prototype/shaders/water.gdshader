shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back, diffuse_burley, specular_schlick_ggx;

// Water parameters
uniform vec4 deep_color : source_color = vec4(0.05, 0.15, 0.25, 1.0);
uniform vec4 shallow_color : source_color = vec4(0.1, 0.3, 0.4, 1.0);
uniform float metallic : hint_range(0.0, 1.0) = 0.1;  // Low metallic to reduce harsh reflections
uniform float roughness : hint_range(0.0, 1.0) = 0.4;  // Higher roughness for softer look

// Wave parameters
uniform float wave_speed : hint_range(0.0, 2.0) = 0.3;
uniform float wave_scale : hint_range(0.001, 0.1) = 0.02;
uniform float wave_height : hint_range(0.0, 2.0) = 0.15;

// Time (passed from script or use TIME)
varying vec3 world_pos;

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	
	// Simple wave animation using multiple sine waves
	float wave1 = sin(world_pos.x * wave_scale * 10.0 + TIME * wave_speed) * wave_height;
	float wave2 = sin(world_pos.z * wave_scale * 8.0 + TIME * wave_speed * 0.8) * wave_height * 0.7;
	float wave3 = sin((world_pos.x + world_pos.z) * wave_scale * 5.0 + TIME * wave_speed * 1.2) * wave_height * 0.5;
	
	VERTEX.y += wave1 + wave2 + wave3;
	
	// Calculate normals from wave gradients
	float dx = cos(world_pos.x * wave_scale * 10.0 + TIME * wave_speed) * wave_height * wave_scale * 10.0;
	float dz = cos(world_pos.z * wave_scale * 8.0 + TIME * wave_speed * 0.8) * wave_height * 0.7 * wave_scale * 8.0;
	
	NORMAL = normalize(vec3(-dx, 1.0, -dz));
}

void fragment() {
	// Fresnel effect - more reflection at grazing angles (reduced intensity)
	float fresnel = pow(1.0 - dot(NORMAL, VIEW), 4.0);
	fresnel = clamp(fresnel, 0.0, 0.6);  // Cap fresnel to prevent too much reflection
	
	// Mix deep and shallow color based on fresnel
	vec3 water_color = mix(deep_color.rgb, shallow_color.rgb, fresnel * 0.3);
	
	// No sparkle - removed to prevent blinding highlights
	
	ALBEDO = water_color;
	METALLIC = metallic;
	ROUGHNESS = roughness;  // Constant roughness for matte water look
	SPECULAR = 0.2;  // Reduced specular reflection
	
	// No rim lighting - removed to reduce white edges
}
