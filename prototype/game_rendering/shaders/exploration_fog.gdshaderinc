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
// Beyond the map edge the cloud cover thins out over this many metres (5 tiles) into open ocean.
const float EXPLORATION_EDGE_FADE = 160.0;
// How strongly the cloud noise stretches that fade (+-40 %), so the border follows the clouds, not the square map.
const float EXPLORATION_EDGE_WOBBLE = 0.8;
// Memory dimming fades out over this many metres inside the edge (2 tiles), so there is no visible seam.
const float EXPLORATION_MEMORY_EDGE_FADE = 64.0;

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

// Tile knowledge 0..1 at world xz. Outside the map the nearest edge tile continues, so the cloud cover and
// the memory dimming reach the map edge unchanged; exploration_open_sea() then lets the open ocean through.
float exploration_known(vec2 xz) {
	vec2 uv = clamp(xz / max(exploration_extent, 1.0), vec2(0.0), vec2(1.0));
	return texture(exploration_map, uv).r;
}

// Metres beyond the map edge (negative inside), a square distance.
float exploration_edge_distance(vec2 xz) {
	vec2 beyond = max(-xz, xz - vec2(exploration_extent));
	return max(beyond.x, beyond.y);
}

// x = share of the cloud cover that is let through, y = share of the memory dimming kept, both 0..1.
// The map edge is not a tile: cover is only drawn over undiscovered tiles inside the map and fades out
// over EXPLORATION_EDGE_FADE just beyond it, with the cloud noise bending the border so it is no square line.
// Nothing changes inside the map, so undiscovered land stays screened.
// Memory dimming is gone at the edge itself, so discovered water meets the eternal ocean at full brightness.
vec2 exploration_open_sea(vec2 xz, float cloud) {
	float d = exploration_edge_distance(xz);
	float reach = max(d, 0.0) * (1.0 + (cloud - 0.5) * EXPLORATION_EDGE_WOBBLE);
	float cover = 1.0 - smoothstep(0.0, EXPLORATION_EDGE_FADE, reach);
	float memory = 1.0 - smoothstep(-EXPLORATION_MEMORY_EDGE_FADE, 0.0, d);
	return vec2(cover, memory);
}

// x = cloud cover (1 over unexplored ground), y = memory dimming (1 on discovered, unseen tiles).
vec2 exploration_amounts(float known, float cloud) {
	float wobble = (cloud - 0.5) * 0.22;
	float cover = 1.0 - smoothstep(0.02, 0.30, known + wobble);
	float memory = 1.0 - smoothstep(0.58, 0.92, known + wobble * 0.5);
	return vec2(cover, memory);
}

// Fog at world xz for terrain and water: tile knowledge limited to the playable map.
vec2 exploration_map_amounts(vec2 xz, float cloud) {
	return exploration_amounts(exploration_known(xz), cloud) * exploration_open_sea(xz, cloud);
}

vec3 exploration_cloud_color(float cloud) {
	return mix(exploration_cloud_shadow, exploration_cloud_light, smoothstep(0.25, 0.75, cloud));
}
