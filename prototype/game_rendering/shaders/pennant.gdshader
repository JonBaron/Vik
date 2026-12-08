shader_type spatial;
render_mode cull_disabled, diffuse_burley;

// Long pointed masthead pennant (vimpel). The mesh runs along local +Z from the mast (UV.x = 0) to the tip
// (UV.x = 1); Pennant.gd turns it downwind. Here it only flutters: a travelling sideways wave that grows
// toward the tip, plus a slight sag.
uniform vec4 color : source_color = vec4(0.8, 0.1, 0.1, 1.0);
uniform float flutter_amplitude = 0.12;  // sideways swing at the tip, as a fraction of the pennant length
uniform float flutter_waves = 1.6;       // waves along the length
uniform float flutter_speed = 7.0;
uniform float sag = 0.06;                // tip drop, as a fraction of the length
uniform float length_m = 4.0;
uniform float phase_offset = 0.0;        // per-ship, so pennants don't flutter in sync

void vertex() {
	float a = UV.x;
	float phi = TAU * flutter_waves * a - flutter_speed * TIME + phase_offset;
	float amp = flutter_amplitude * length_m * a * a;
	VERTEX.x += sin(phi) * amp;
	VERTEX.y -= sag * length_m * a * a;
	// Slope of the sideways wave along the length, to bend the normal with it
	float dxdz = (cos(phi) * TAU * flutter_waves * a * a + sin(phi) * 2.0 * a) * flutter_amplitude;
	NORMAL = normalize(vec3(1.0, 0.0, -dxdz));
}

void fragment() {
	ALBEDO = color.rgb;
	ROUGHNESS = 0.95;
}
