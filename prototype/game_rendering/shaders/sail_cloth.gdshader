shader_type spatial;
render_mode cull_back;

uniform vec4 cloth_color : source_color = vec4(0.85, 0.8, 0.7, 1.0);
instance uniform float wind_load = 0.8;
instance uniform float phase_offset = 0.0;

// UV.x spans the seven cloth panels; UV.y runs from the yard to the foot.
// The head is fixed to the yard. Motion is bounded and does not modify gameplay.
void vertex() {
	float u = UV.x;
	float v = UV.y;
	float load = clamp(wind_load, 0.0, 1.0);
	float width_m = UV2.x;
	float height_m = max(UV2.y, 0.01);
	float t = TIME + phase_offset;
	float a = 0.035 * width_m * mix(1.25, 0.55, load);
	float p = t * 2.2 - v * 5.5 + u * 3.0;
	float q = t * 3.7 - v * 10.0 - u * 7.0;
	float waves = sin(p) + 0.35 * sin(q);
	float envelope = v * v;
	float displacement = a * envelope * waves;
	float du = a * envelope * (3.0 * cos(p) - 2.45 * cos(q));
	float dv = a * (2.0 * v * waves + envelope * (-5.5 * cos(p) - 3.5 * cos(q)));
	VERTEX.x += displacement;
	// Update normals analytically for the moving cloth, keeping both faces consistent.
	NORMAL = normalize(NORMAL + NORMAL.x * vec3(0.0, dv / height_m, -du / max(width_m, 0.01)));
}

void fragment() {
	ALBEDO = cloth_color.rgb;
	ROUGHNESS = 0.95;
	METALLIC = 0.0;
}
