shader_type spatial;
render_mode blend_mix, depth_draw_always, cull_back, diffuse_burley, specular_schlick_ggx;

// Water parameters
uniform vec4 deep_color : source_color = vec4(0.05, 0.15, 0.25, 0.9);  // 10% transparent
uniform vec4 shallow_color : source_color = vec4(0.12, 0.32, 0.42, 0.9);
uniform float metallic : hint_range(0.0, 1.0) = 0.5;  // More metallic for shiny reflections
uniform float roughness : hint_range(0.0, 1.0) = 0.15;  // Lower roughness for shinier look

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
	// Fresnel effect - more reflection at grazing angles
	float fresnel = pow(1.0 - dot(NORMAL, VIEW), 3.5);
	fresnel = clamp(fresnel, 0.0, 0.75);  // Allow more fresnel for livelier look
	
	// Mix deep and shallow color based on fresnel
	vec3 water_color = mix(deep_color.rgb, shallow_color.rgb, fresnel * 0.5);
	
	// Subtle sparkle on wave peaks
	float sparkle = pow(max(0.0, dot(NORMAL, normalize(vec3(0.3, 1.0, 0.2)))), 80.0) * 0.3;
	water_color += vec3(sparkle);
	
	ALBEDO = water_color;
	ALPHA = deep_color.a;  // 10% transparency
	METALLIC = metallic;
	ROUGHNESS = roughness;
	SPECULAR = 0.6;  // Higher specular for shiny reflections
}
