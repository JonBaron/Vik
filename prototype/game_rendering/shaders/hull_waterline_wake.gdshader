shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_disabled, diffuse_burley, specular_disabled;

// Hull waterline wake - soft foam band where hull meets water
uniform vec4 foam_color : source_color = vec4(0.95, 0.97, 1.0, 0.5);
uniform float pulse_speed : hint_range(0.0, 5.0) = 1.2;
uniform float pulse_amount : hint_range(0.0, 0.5) = 0.15;
uniform float lap_speed : hint_range(0.0, 3.0) = 0.8;
uniform float lap_height : hint_range(0.0, 0.05) = 0.012;

varying float vert_alpha;

void vertex() {
	// Gentle lapping: vertex moves slightly up/down based on position along strip
	float lap = sin(TIME * lap_speed + UV.x * 6.28318) * lap_height;
	VERTEX.y += lap;
	// Alpha pulse for a soft "breathing" wake
	vert_alpha = 0.5 + pulse_amount * sin(TIME * pulse_speed);
}

void fragment() {
	ALBEDO = foam_color.rgb;
	ALPHA = foam_color.a * vert_alpha;
}
