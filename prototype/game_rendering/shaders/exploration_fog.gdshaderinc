// Exploration fog shared by terrain, water and billboard trees (WorldExplorationFog).
// exploration_map holds one texel per tile: 0 = unexplored, 0.5 = discovered, 1 = visible now.
// Linear filtering blends neighbouring tiles; noise makes the edges uneven instead of tile-shaped.
// Unexplored ground is drawn as an unlit, slowly drifting cloud cover so its relief stays hidden.

uniform bool exploration_enabled = false;
uniform sampler2D exploration_map : filter_linear, repeat_disable;
uniform float exploration_extent = 1.0;
uniform vec3 exploration_cloud_light : source_color = vec3(0.78, 0.80, 0.83);
uniform vec3 exploration_cloud_shadow : source_color = vec3(0.47, 0.50, 0.56);
// Brightness left on discovered tiles that nobody sees right now.
uniform float exploration_memory_brightness : hint_range(0.0, 1.0) = 0.55;

float _fog_hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

float _fog_noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	vec2 u = f * f * (3.0 - 2.0 * f);
	return mix(mix(_fog_hash(i), _fog_hash(i + vec2(1.0, 0.0)), u.x),
		mix(_fog_hash(i + vec2(0.0, 1.0)), _fog_hash(i + vec2(1.0, 1.0)), u.x), u.y);
}

// Cloud density 0..1 at world xz (metres), drifting with the wind over time.
float exploration_cloud(vec2 xz, float time) {
	vec2 p = xz * 0.012 + vec2(time * 0.010, time * 0.004);
	float v = 0.0;
	float a = 0.5;
	for (int i = 0; i < 5; i++) {
		v += a * _fog_noise(p);
		p = p * 2.03 + vec2(17.3, 9.1);
		a *= 0.5;
	}
	return clamp(v, 0.0, 1.0);
}

// Knowledge 0..1 at world xz, 0 outside the map.
float exploration_known(vec2 xz) {
	vec2 uv = xz / max(exploration_extent, 1.0);
	if (any(lessThan(uv, vec2(0.0))) || any(greaterThanEqual(uv, vec2(1.0)))) {
		return 0.0;
	}
	return texture(exploration_map, uv).r;
}

// x = cloud cover (1 over unexplored ground), y = memory dimming (1 on discovered, unseen tiles).
vec2 exploration_amounts(float known, float cloud) {
	float wobble = (cloud - 0.5) * 0.22;
	float cover = 1.0 - smoothstep(0.02, 0.30, known + wobble);
	float memory = 1.0 - smoothstep(0.58, 0.92, known + wobble * 0.5);
	return vec2(cover, memory);
}

vec3 exploration_cloud_color(float cloud) {
	return mix(exploration_cloud_shadow, exploration_cloud_light, smoothstep(0.25, 0.75, cloud));
}
