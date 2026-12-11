// Exploration fog shared by terrain, water and billboard trees (WorldExplorationFog).
// exploration_map holds one texel per tile: 0 = unexplored, 0.5 = discovered, 1 = visible now.
// Linear filtering blends neighbouring tiles; noise makes the edges uneven instead of tile-shaped.
// Unexplored ground is drawn as an unlit, slowly drifting cloud cover so its relief stays hidden.
// The cloud pattern lies on a flat deck at sea level: each pixel samples it where its view ray crosses
// the deck, not where the ray hits the ground, so hills and the coast leave no edge or stretch in it.

uniform bool exploration_enabled = false;
uniform sampler2D exploration_map : filter_linear, repeat_disable;
uniform float exploration_extent = 1.0;
uniform vec3 exploration_cloud_light : source_color = vec3(0.78, 0.80, 0.83);
uniform vec3 exploration_cloud_shadow : source_color = vec3(0.47, 0.50, 0.56);
// Brightness left on discovered tiles that nobody sees right now.
uniform float exploration_memory_brightness : hint_range(0.0, 1.0) = 0.55;
uniform float exploration_cloud_plane_y = 0.0;
// Farthest the deck is sampled (m from the camera); beyond it the pattern would only shimmer.
const float EXPLORATION_CLOUD_MAX_REACH = 6000.0;
// The cloud cover fades into the sky before the camera's far plane (2500 m), on land and sea alike,
// so distant hills never stand out against the sky where the sea beyond them is clipped.
const float EXPLORATION_HORIZON_START = 1700.0;
const float EXPLORATION_HORIZON_END = 2300.0;

// Sine-free hash: sin() of large arguments loses precision on some GPUs and draws stripes.
float _fog_hash(vec2 p) {
	vec3 p3 = fract(vec3(p.xyx) * 0.1031);
	p3 += dot(p3, p3.yzx + 33.33);
	return fract((p3.x + p3.y) * p3.z);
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
	// Each octave is rotated (~37 deg) so the lattices of value noise never line up into squares.
	mat2 octave = mat2(vec2(1.62, 1.18), vec2(-1.18, 1.62));
	for (int i = 0; i < 5; i++) {
		v += a * _fog_noise(p);
		p = octave * p + vec2(17.3, 9.1);
		a *= 0.5;
	}
	return clamp(v, 0.0, 1.0);
}

// Where the view ray from `camera` through `world_pos` meets the cloud deck: xy = world xz, z = distance
// from the camera. Rays that do not descend to the deck (camera below it, looking up) use the surface
// point. Pattern and opacity both depend on the ray only, so a hill and the sea behind it look the same.
vec3 exploration_deck(vec3 world_pos, vec3 camera) {
	vec3 d = world_pos - camera;
	float drop = camera.y - exploration_cloud_plane_y;
	if (drop <= 0.5) {
		return vec3(world_pos.xz, length(d));
	}
	if (d.y >= -0.001) {
		return vec3(world_pos.xz, EXPLORATION_CLOUD_MAX_REACH);
	}
	vec3 dir = normalize(d);
	float reach = min(drop / -dir.y, EXPLORATION_CLOUD_MAX_REACH);
	return vec3(camera.xz + dir.xz * reach, reach);
}

// Opacity of the cloud cover for a deck point `reach` metres from the camera.
float exploration_horizon_alpha(float reach) {
	return 1.0 - smoothstep(EXPLORATION_HORIZON_START, EXPLORATION_HORIZON_END, reach);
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
