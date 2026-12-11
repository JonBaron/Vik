shader_type spatial;
render_mode blend_mix, depth_draw_always, cull_back, diffuse_burley, specular_schlick_ggx;

#include "res://game_rendering/shaders/exploration_fog.gdshaderinc"

// Water colors - Nordic fjord palette (muted teal-gray)
uniform vec4 deep_color : source_color = vec4(0.05, 0.12, 0.22, 0.88);
uniform vec4 mid_color : source_color = vec4(0.10, 0.22, 0.34, 0.82);
uniform vec4 shallow_color : source_color = vec4(0.16, 0.32, 0.42, 0.76);
uniform vec4 foam_color : source_color = vec4(1.0, 1.0, 1.0, 1.0);

// Material properties
uniform float metallic : hint_range(0.0, 1.0) = 0.3;
uniform float roughness : hint_range(0.0, 1.0) = 0.1;
uniform float water_alpha : hint_range(0.0, 1.0) = 0.60;  // Overall water transparency (0 = invisible, 1 = opaque)

// Wave parameters - spectrum-inspired cascades
uniform float wave_speed : hint_range(0.0, 2.0) = 0.4;
uniform float wave_height : hint_range(0.0, 3.0) = 0.25;
uniform float wave_frequency : hint_range(0.001, 0.1) = 0.015;
uniform float wind_direction : hint_range(-3.14159, 3.14159) = 0.2;  // radians, main wave direction

// Small detail waves (ripples) - kept for compatibility, used in foam noise
uniform float ripple_speed : hint_range(0.0, 5.0) = 1.2;
uniform float ripple_scale : hint_range(0.0, 0.5) = 0.08;
uniform float ripple_frequency : hint_range(0.01, 1.0) = 0.1;

// Wave crest foam
uniform float foam_amount : hint_range(0.0, 1.0) = 0.15;
uniform float foam_sharpness : hint_range(1.0, 20.0) = 8.0;
// Seamless world-space foam variation (NoiseTexture2D); default white = no change if unset
uniform sampler2D foam_noise : hint_default_white, filter_linear_mipmap, repeat_enable;
uniform float foam_noise_strength : hint_range(0.0, 1.0) = 0.55;
uniform float foam_noise_scale : hint_range(0.002, 1.0) = 0.09;

// Effect toggles (runtime)
uniform bool enable_wave_foam = true;   // foam on wave crests
uniform bool enable_shore_foam = true;  // depth-based shoreline foam
uniform bool enable_ship_foam = true;   // hull foam + short wake (per-ship)

// Shoreline foam: white foam where water is shallow (depth texture required)
uniform float shore_foam_depth : hint_range(0.0, 10.0) = 2.5;   // Water depth (m) at which foam begins
uniform float shore_foam_strength : hint_range(0.0, 1.0) = 0.85; // Max foam opacity at shore edge
uniform float shore_foam_noise_scale : hint_range(0.005, 0.2) = 0.06; // Noise scale for jagged foam edge
uniform float shore_foam_opacity : hint_range(0.0, 1.0) = 0.6;  // Shore foam is broken lace, never a solid band

// Sun/sky reflection (toned down to avoid harsh flashes)
uniform vec3 sun_direction = vec3(0.3, 0.8, 0.3);
uniform float sun_intensity : hint_range(0.0, 1.0) = 0.25;

// Screen-space reflection: sample the rendered scene with perturbed UVs for a reflection effect
uniform float reflection_strength : hint_range(0.0, 1.0) = 0.35;
uniform float reflection_distortion : hint_range(0.0, 0.1) = 0.025;

// Planar reflection: mirrored SubViewport texture (ships only)
uniform sampler2D reflection_texture : hint_default_transparent;
uniform bool has_reflection_texture = false;
uniform float planar_reflection_strength : hint_range(0.0, 1.0) = 0.6;
uniform mat4 reflection_vp_matrix;
// World Y of the mirror plane (must match WaterRenderer WATER_LEVEL); UVs use flat XZ on this plane — not wave-displaced Y
uniform float reflection_plane_y = 0.0;

// Opacity follows the water the view ray passes through (depth buffer): shallow coast shows its bed at
// water_alpha, deep water is opaque. The same everywhere, so the open sea inside the map and the ocean
// outside it read as one surface.
uniform float opaque_depth_start : hint_range(0.0, 50.0) = 2.0;  // metres of water before opacity starts rising
uniform float opaque_depth_end : hint_range(0.0, 100.0) = 14.0;  // fully opaque from here
uniform vec2 fade_center = vec2(0.0, 0.0);

// Horizon fade: outer edge of ocean fades to transparent, blending with skybox
uniform float horizon_fade_start : hint_range(0.0, 5000.0) = 800.0;   // Distance from fade_center where full alpha ends
uniform float horizon_fade_extent : hint_range(0.0, 3000.0) = 1200.0; // Fade zone width; beyond start+extent alpha=0

// Ship foam: positions/headings/speeds passed from world.gd each frame.
// ship_data[i] = vec4(world_x, world_z, fwd_x, fwd_z)  fwd = normalized bow direction in XZ
// ship_speeds[i] = speed in m/s (0 = stationary, wake only appears when moving)
uniform int ship_count : hint_range(0, 8) = 0;
uniform vec4 ship_data[8];
uniform float ship_speeds[8];
// ship_plane[i] = (hull up vector xyz, world Y of the ship origin): the waterline plane of the hull
// ship_extent[i] = (length, beam) in meters
uniform vec4 ship_plane[8];
uniform vec2 ship_extent[8];
// Around each hull the waves settle onto its waterline plane, so the sea never cuts through the planking.
// Fully on the plane within calm_inner of the hull (covers the mesh cell that touches it), back to open sea at calm_outer.
uniform float calm_inner : hint_range(0.0, 20.0) = 4.0;
uniform float calm_outer : hint_range(0.0, 40.0) = 14.0;
// Shore foam is depth-based and would trace submerged hulls and oar blades; keep it away from ships.
uniform float ship_shore_foam_clear : hint_range(0.0, 20.0) = 8.0;

// Tile grid: line exactly at tile boundaries (toggle with T; default off)
uniform bool show_grid = false;
uniform float tile_size : hint_range(0.1, 128.0) = 32.0;
uniform vec4 grid_line_color : source_color = vec4(0.08, 0.12, 0.18, 0.7);  // Dark blue line on water
uniform float grid_line_width : hint_range(0.001, 0.2) = 0.015;  // As fraction of tile

// Depth-based light absorption (like GodotOceanWaves): red/green/blue absorbed at different depths.
// Requires depth_texture and screen_texture (engine provides when available). Higher = that channel fades over longer distance.
uniform bool use_depth_color_tint = false;  // Set true when depth/screen textures are provided (e.g. by engine or viewport)
uniform vec3 depth_color_consumption = vec3(7.5, 22.0, 38.0);  // R, G, B: shallow→turquoise, deep→blue. Coastal: e.g. blue=18 for greener.
// Nearest: linear filtering blends depths across silhouette edges of thin objects (ropes, shrouds).
uniform sampler2D depth_texture : hint_depth_texture, filter_nearest;
uniform sampler2D screen_texture : hint_screen_texture, filter_linear_mipmap;

varying vec3 world_pos;
// World Y of the wave-displaced surface (world_pos stays on the still-water plane)
varying float wave_surface_y;

// Simplex noise (kept for foam detail in fragment)
vec3 mod289(vec3 x) { return x - floor(x * (1.0 / 289.0)) * 289.0; }
vec2 mod289v2(vec2 x) { return x - floor(x * (1.0 / 289.0)) * 289.0; }
vec3 permute(vec3 x) { return mod289(((x * 34.0) + 1.0) * x); }

float snoise(vec2 v) {
    const vec4 C = vec4(0.211324865405187, 0.366025403784439,
                       -0.577350269189626, 0.024390243902439);
    vec2 i  = floor(v + dot(v, C.yy));
    vec2 x0 = v - i + dot(i, C.xx);
    vec2 i1 = (x0.x > x0.y) ? vec2(1.0, 0.0) : vec2(0.0, 1.0);
    vec4 x12 = x0.xyxy + C.xxzz;
    x12.xy -= i1;
    i = mod289v2(i);
    vec3 p = permute(permute(i.y + vec3(0.0, i1.y, 1.0)) + i.x + vec3(0.0, i1.x, 1.0));
    vec3 m = max(0.5 - vec3(dot(x0, x0), dot(x12.xy, x12.xy), dot(x12.zw, x12.zw)), 0.0);
    m = m * m;
    m = m * m;
    vec3 x = 2.0 * fract(p * C.www) - 1.0;
    vec3 h = abs(x) - 0.5;
    vec3 ox = floor(x + 0.5);
    vec3 a0 = x - ox;
    m *= 1.79284291400159 - 0.85373472095314 * (a0 * a0 + h * h);
    vec3 g;
    g.x = a0.x * x0.x + h.x * x0.y;
    g.yz = a0.yz * x12.xz + h.yz * x12.yw;
    return 130.0 * dot(m, g);
}

// Spectrum-inspired wave sum: N sinusoids with amplitude decay by frequency, wind direction + spread.
// Returns height. Same wave parameters used for analytical derivatives.
const int WAVE_COUNT = 10;
float wave_sum(vec2 uv, float time, float wind_angle) {
    float h = 0.0;
    for (int i = 0; i < WAVE_COUNT; i++) {
        float fi = float(i);
        float angle = wind_angle + (fi - 4.5) * 0.12;  // spread around wind
        float freq = 0.8 + fi * 0.25;
        float amp = 1.0 / (1.0 + fi * 0.4);  // spectrum-like: amplitude decays with frequency
        float phase = fi * 0.7 + fi * fi * 0.1;
        vec2 k = freq * vec2(cos(angle), sin(angle));
        float omega = sqrt(freq) * 1.4;  // dispersion-like
        h += amp * sin(dot(k, uv) - omega * time + phase);
    }
    return h;
}

// Analytical derivatives of wave_sum for normals (d/dx and d/dz).
vec2 wave_sum_derivatives(vec2 uv, float time, float wind_angle) {
    vec2 grad = vec2(0.0, 0.0);
    for (int i = 0; i < WAVE_COUNT; i++) {
        float fi = float(i);
        float angle = wind_angle + (fi - 4.5) * 0.12;
        float freq = 0.8 + fi * 0.25;
        float amp = 1.0 / (1.0 + fi * 0.4);
        float phase = fi * 0.7 + fi * fi * 0.1;
        vec2 k = freq * vec2(cos(angle), sin(angle));
        float omega = sqrt(freq) * 1.4;
        float phi = dot(k, uv) - omega * time + phase;
        grad += amp * cos(phi) * k;
    }
    return grad;
}

// Distance (m) from pos to ship i's hull outline, approximated by a capsule of its length and beam; negative inside.
float ship_hull_distance(int i, vec2 pos) {
    vec2 rel = pos - ship_data[i].xy;
    vec2 fwd = ship_data[i].zw;
    float along = dot(rel, fwd);
    float across = dot(rel, vec2(-fwd.y, fwd.x));
    float half_beam = ship_extent[i].y * 0.5;
    float half_core = max(ship_extent[i].x * 0.5 - half_beam, 0.0);
    return length(vec2(max(abs(along) - half_core, 0.0), across)) - half_beam;
}

// Faint, broken-up wake for slow Viking ships (reference: Draken Harald Hårfagre); oar/sail-powered, not motorboats.
// A widening band of disturbed water from the stern plus two soft Kelvin arms (~19°). Returns opacity 0..1.
float ship_foam_contribution(int i, vec2 pos, float speed) {
    vec2 fwd  = ship_data[i].zw;
    vec2 side = vec2(-fwd.y, fwd.x);
    vec2 rel  = pos - ship_data[i].xy;
    float half_len  = ship_extent[i].x * 0.5;
    float half_beam = ship_extent[i].y * 0.5;
    float behind = -dot(rel, fwd) - half_len * 0.85;  // meters aft of the stern
    if (behind < -2.0 || behind > 70.0) return 0.0;
    float across = abs(dot(rel, side));

    // Speed factor: nothing at rest, gentle ramp (Viking ships top ~5-6 knots ≈ 2.5-3 m/s)
    float spd = smoothstep(0.3, 3.0, speed);
    float fade = smoothstep(-2.0, 3.0, behind) * (1.0 - smoothstep(10.0, 45.0, behind));

    float trail_w = half_beam * (0.5 + behind * 0.05);
    float trail = (1.0 - smoothstep(trail_w * 0.4, trail_w, across)) * fade;

    float arm_w = 0.8 + behind * 0.06;
    float arm = (1.0 - smoothstep(0.0, arm_w, abs(across - half_beam * 0.7 - behind * 0.34)))
              * (1.0 - smoothstep(8.0, 30.0, behind)) * smoothstep(-2.0, 3.0, behind);

    return clamp(max(trail * 0.35, arm * 0.2) * spd, 0.0, 1.0);
}


// Wave cascades shared by vertex (displacement) and fragment (normals, crest foam).
const float WAVE_SUM_RANGE = 2.8;  // approximate max of |raw height|; maps it to ±wave_height
const vec3 CASCADE_SCALE = vec3(2.5, 6.0, 18.0);   // × wave_frequency
const vec3 CASCADE_AMP = vec3(1.0, 0.5, 0.2);
const vec3 CASCADE_TIME = vec3(1.0, 1.1, 1.2);
const vec3 CASCADE_WIND = vec3(0.0, 0.3, -0.2);
const float WAVE_MAX_FREQ = 3.05;  // highest wave_sum frequency

// Per-cascade weight 0..1: cascades whose shortest wave is under ~4 samples of `footprint` metres fade
// out, so the sea looks the same on fine and coarse mesh and far away does not shimmer.
vec3 cascade_weights(float footprint) {
    vec3 shortest = 6.28318 / (CASCADE_SCALE * wave_frequency * WAVE_MAX_FREQ);
    return vec3(1.0) - smoothstep(shortest * 0.12, shortest * 0.3, vec3(footprint));
}

float waves_raw_height(vec2 xz, float time, vec3 w) {
    float h = 0.0;
    for (int c = 0; c < 3; c++) {
        if (w[c] <= 0.0) continue;
        h += w[c] * CASCADE_AMP[c] * wave_sum(xz * wave_frequency * CASCADE_SCALE[c], time * CASCADE_TIME[c], wind_direction + CASCADE_WIND[c]);
    }
    return h;
}

vec2 waves_gradient(vec2 xz, float time, vec3 w) {
    vec2 g = vec2(0.0);
    for (int c = 0; c < 3; c++) {
        if (w[c] <= 0.0) continue;
        float sc = wave_frequency * CASCADE_SCALE[c];
        g += w[c] * CASCADE_AMP[c] * sc * wave_sum_derivatives(xz * sc, time * CASCADE_TIME[c], wind_direction + CASCADE_WIND[c]);
    }
    return g * (wave_height / WAVE_SUM_RANGE);
}

// Waterline plane of the nearest hulls: weight 0..1 (1 = on the plane), its height and slope at xz.
vec4 ship_calm(vec2 xz, float surface_y) {
    float calm = 0.0;
    float plane_h = 0.0;
    vec2 plane_g = vec2(0.0);
    for (int i = 0; i < ship_count; i++) {
        float w = 1.0 - smoothstep(calm_inner, calm_outer, ship_hull_distance(i, xz));
        if (w <= calm) continue;
        vec4 pl = ship_plane[i];
        plane_g = -pl.xz / max(pl.y, 0.2);
        plane_h = pl.w + dot(plane_g, xz - ship_data[i].xy) - surface_y;
        calm = w;
    }
    return vec4(calm, plane_h, plane_g);
}

void vertex() {
    world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
    float time = TIME * wave_speed;
    float total_height = waves_raw_height(world_pos.xz, time, vec3(1.0)) * (wave_height / WAVE_SUM_RANGE);
    // Settle onto each nearby hull's waterline plane, so the sea never cuts through the planking
    vec4 sc = ship_calm(world_pos.xz, world_pos.y);
    VERTEX.y += mix(total_height, sc.y, sc.x);
    wave_surface_y = world_pos.y + mix(total_height, sc.y, sc.x);
}


void fragment() {
    // Normals and crest foam per pixel, independent of the mesh resolution (fine in the play area, coarse outside)
    float time = TIME * wave_speed;
    vec3 cw = cascade_weights(length(fwidth(world_pos.xz)));
    vec2 grad = waves_gradient(world_pos.xz, time, cw);
    float total_height_raw = waves_raw_height(world_pos.xz, time, cw);
    vec4 sc = ship_calm(world_pos.xz, world_pos.y);
    float calm = sc.x;
    grad = mix(grad, sc.zw, calm);
    NORMAL = normalize((VIEW_MATRIX * vec4(-grad.x, 1.0, -grad.y, 0.0)).xyz);
    float gradient_strength = length(grad);
    float crest_height = smoothstep(-0.3, 0.5, total_height_raw);
    float wave_crest = clamp(smoothstep(0.05, 0.25, gradient_strength) * (0.6 + 0.4 * crest_height), 0.0, 1.0) * (1.0 - calm);

    // --- What lies behind the water (depth texture): terrain was rendered opaque before water ---
    // Used for opacity, for shore foam, and to keep the seabed (and where it ends) out of the reflection.
    float depth_raw = texture(depth_texture, SCREEN_UV).r;

    // Reconstruct view-space position of whatever is behind the water surface
    vec4 ndc_shore = vec4(SCREEN_UV * 2.0 - 1.0, depth_raw, 1.0);
    vec4 view_seabed = INV_PROJECTION_MATRIX * ndc_shore;
    view_seabed /= view_seabed.w;

    // Reconstruct world-space Y of the depth-buffer object (terrain, ship, tree, etc.)
    vec4 world_seabed_pos = INV_VIEW_MATRIX * view_seabed;
    float seabed_world_y = world_seabed_pos.y;

    // Guard 1: far plane / no geometry (water mesh edge, open sky) — depth_raw near 1.0
    float not_far_plane = 1.0 - smoothstep(0.98, 1.0, depth_raw);

    // Guard 2: suppress shore foam only where the depth hit is clearly above the water plane
    // (masts, sails, upper hull, dry land). Shallow coast often has seabed world Y between
    // -1 and +0.5; the old hard band (-2 .. -0.5) killed almost all real shoreline foam after
    // ship-foam work tightened this path. Anchor to reflection_plane_y (same as WATER_LEVEL).
    // Measured against the wave-displaced surface: a swell running up the beach covers land above the
    // still-water plane, and that land must still get foam right up to where the water ends.
    float shore_suppress = smoothstep(max(wave_surface_y, reflection_plane_y) + 0.3, max(wave_surface_y, reflection_plane_y) + 4.0, seabed_world_y);
    float above_water_mask = 1.0 - shore_suppress;

    float seabed_z = view_seabed.z;
    // The fragment lies on the wave-displaced surface; world_pos is still on the flat plane
    float surface_z = VERTEX.z;

    // Guard 3: depth hit is in front of the water surface (edge pixels of ropes, shrouds, oars).
    // Without this the negative depth clamps to 0 and reads as maximally shallow = full foam.
    float behind_surface = step(0.0, surface_z - seabed_z);

    float foam_valid = not_far_plane * above_water_mask * behind_surface;
    float water_depth_m = max(0.0, surface_z - seabed_z);
    // Shallow water is see-through, deep water (or nothing behind it) opaque
    float depth_opacity = max(smoothstep(opaque_depth_start, opaque_depth_end, water_depth_m), 1.0 - not_far_plane);

    // Fresnel effect - stronger reflections at grazing angles
    float fresnel = pow(1.0 - max(dot(NORMAL, VIEW), 0.0), 4.0);
    fresnel = clamp(fresnel, 0.1, 0.9);
    
    // Base water color: either depth-based absorption (real depth buffer) or view-angle mix
    vec3 water_base;
    if (use_depth_color_tint) {
        // Reconstruct seabed depth from depth buffer (opaque scene behind water)
        float depth_tex = texture(depth_texture, SCREEN_UV).r;
        vec4 ndc = vec4(SCREEN_UV * 2.0 - 1.0, depth_tex, 1.0);
        vec4 view_pos_seabed = INV_PROJECTION_MATRIX * ndc;
        view_pos_seabed /= view_pos_seabed.w;
        float seabed_view_z = view_pos_seabed.z;
        float surface_view_z = (VIEW_MATRIX * vec4(world_pos, 1.0)).z;
        // Depth through water: positive when seabed is behind water surface
        float water_depth = surface_view_z - seabed_view_z;
        water_depth = max(0.0, water_depth);
        // Light absorption: red fades first, then green, then blue (shallow=turquoise, deep=blue)
        float smooth_red = 1.0 - smoothstep(0.0, depth_color_consumption.r, water_depth);
        float smooth_green = 1.0 - smoothstep(0.0, depth_color_consumption.g, water_depth);
        float smooth_blue = 1.0 - smoothstep(0.0, depth_color_consumption.b, water_depth);
        vec3 absorption = vec3(smooth_red, smooth_green, smooth_blue);
        vec3 screen_albedo = texture(screen_texture, SCREEN_UV).rgb;
        float depth_visibility_range = max(depth_color_consumption.r, max(depth_color_consumption.g, depth_color_consumption.b));
        float factor_translucency = 1.0 - smoothstep(0.0, depth_visibility_range, water_depth);
        factor_translucency = clamp(factor_translucency, 0.35, 1.0);
        vec3 depth_water_color = mix(screen_albedo, mid_color.rgb, factor_translucency);
        water_base = max(absorption * depth_water_color, deep_color.rgb);
    } else {
        float depth_factor = 1.0 - fresnel;
        water_base = mix(deep_color.rgb, mid_color.rgb, depth_factor * 0.5);
        water_base = mix(water_base, shallow_color.rgb, fresnel * 0.3);
    }
    
    vec3 sun_dir = normalize(sun_direction);
    float sss = pow(max(dot(VIEW, -sun_dir), 0.0), 2.0) * 0.15;
    vec3 sss_color = shallow_color.rgb * sss;
    
    // Foam on wave crests: base × seamless texture modulation + light procedural detail
    float foam_base = pow(wave_crest, foam_sharpness) * foam_amount;
    vec2 foam_nuv = world_pos.xz * foam_noise_scale + vec2(TIME * 0.035, TIME * 0.022);
    float foam_n = texture(foam_noise, foam_nuv).r;
    float foam_mod = mix(1.0, mix(0.72, 1.28, foam_n), foam_noise_strength);
    float foam_raw = foam_base * foam_mod;
    float detail_w = 1.0 - foam_noise_strength * 0.65;
    foam_raw += snoise(world_pos.xz * 0.5 + TIME * 0.1) * 0.1 * foam_amount * detail_w;
    float foam_mask = smoothstep(0.25, 0.35, foam_raw);
    if (!enable_wave_foam) {
        foam_mask = 0.0;
    }
    
    vec3 final_color = water_base;
    final_color += sss_color;
    final_color = mix(final_color, foam_color.rgb, foam_mask);
    
    // Screen-space reflection: only perturb U (view-space NORMAL.x). NORMAL.z was shifting V and pulling masts/sails into wrong scanlines.
    vec2 reflect_uv = SCREEN_UV + vec2(NORMAL.x, 0.0) * reflection_distortion;
    reflect_uv = clamp(reflect_uv, vec2(0.001), vec2(0.999));
    vec3 reflected_scene = texture(screen_texture, reflect_uv).rgb;
    vec3 sky_tint = vec3(0.45, 0.52, 0.62);
    // The screen sample is what lies behind the water; over deep water keep it out, or the seabed's outline shows
    vec3 reflection = mix(sky_tint, reflected_scene, 0.7 * (1.0 - depth_opacity));
    final_color = mix(final_color, reflection, fresnel * reflection_strength);
    
    // Planar reflection: project XZ at the mirror plane (flat water), not wave-displaced Y — avoids bogus UVs / upright ship ghosts in sky.
    if (has_reflection_texture && planar_reflection_strength > 0.01) {
        vec3 planar_world = vec3(world_pos.x, reflection_plane_y, world_pos.z);
        vec4 refl_clip = reflection_vp_matrix * vec4(planar_world, 1.0);
        if (refl_clip.w > 0.001) {
            vec2 ndc = refl_clip.xy / refl_clip.w;
            if (abs(ndc.x) < 0.96 && abs(ndc.y) < 0.96) {
                vec2 planar_uv = ndc * 0.5 + 0.5;
                planar_uv.y = 1.0 - planar_uv.y;
                planar_uv += vec2(NORMAL.x, 0.0) * reflection_distortion * 0.8;
                if (planar_uv.x > 0.02 && planar_uv.x < 0.98
                    && planar_uv.y > 0.02 && planar_uv.y < 0.98) {
                    vec4 planar_sample = texture(reflection_texture, planar_uv);
                    float ship_alpha = planar_sample.a * planar_reflection_strength * fresnel;
                    final_color = mix(final_color, planar_sample.rgb, clamp(ship_alpha, 0.0, 1.0));
                }
            }
        }
    }
    
    // Tile grid: line exactly at tile boundaries (when show_grid enabled)
    if (show_grid) {
        float frac_x = fract(world_pos.x / tile_size);
        float frac_z = fract(world_pos.z / tile_size);
        float dist_frac_x = min(frac_x, 1.0 - frac_x);
        float dist_frac_z = min(frac_z, 1.0 - frac_z);
        float line_x = 1.0 - smoothstep(0.0, grid_line_width, dist_frac_x);
        float line_z = 1.0 - smoothstep(0.0, grid_line_width, dist_frac_z);
        float line_factor = max(line_x, line_z) * grid_line_color.a;
        final_color = mix(final_color, grid_line_color.rgb, line_factor);
    }
    
    // --- Shoreline foam: depth texture tells us how shallow the water is ---
    // terrain was rendered opaque before water, so depth_texture holds terrain/object depth here.
    // Hull at waterline gets foam; rigging (mast, sail) above water is excluded by Guard 2.

    // Noisy threshold so the foam edge is organic, not a clean line
    float shore_noise = snoise(world_pos.xz * shore_foam_noise_scale + vec2(TIME * 0.18, 0.0)) * 0.5 + 0.5;
    float foam_threshold = shore_foam_depth * (0.6 + 0.4 * shore_noise);
    // Vertical depth, so the foam band keeps its width at grazing camera angles
    float vertical_depth_m = max(0.0, wave_surface_y - seabed_world_y);
    float shore_foam_t = 1.0 - smoothstep(0.0, foam_threshold, vertical_depth_m);
    shore_foam_t = pow(shore_foam_t, 1.5);  // sharpen toward shore edge
    shore_foam_t *= foam_valid;             // suppress foam on ships, rigging, trees
    for (int i = 0; i < ship_count; i++) {
        shore_foam_t *= smoothstep(ship_shore_foam_clear * 0.5, ship_shore_foam_clear, ship_hull_distance(i, world_pos.xz));
    }
    if (!enable_shore_foam) {
        shore_foam_t = 0.0;
    }

    float shore_lace = snoise(world_pos.xz * 0.4 + vec2(TIME * 0.12, -TIME * 0.2)) * 0.5 + 0.5;
    float shore_foam_hard = smoothstep(0.25, 0.6, shore_foam_t * shore_foam_strength)
        * mix(0.3, 1.0, shore_lace) * shore_foam_opacity;
    final_color = mix(final_color, foam_color.rgb, shore_foam_hard);

    // --- Ship wake: soft and broken up by noise, never a solid white stripe ---
    float ship_foam_total = 0.0;
    if (enable_ship_foam) {
        for (int i = 0; i < ship_count; i++) {
            ship_foam_total = max(ship_foam_total, ship_foam_contribution(i, world_pos.xz, ship_speeds[i]));
        }
    }
    float wake_n = texture(foam_noise, world_pos.xz * 0.04 + vec2(TIME * 0.01, TIME * 0.007)).r;
    float ship_foam_hard = ship_foam_total * mix(0.35, 1.0, smoothstep(0.3, 0.7, wake_n));
    final_color = mix(final_color, foam_color.rgb, ship_foam_hard);

    ALBEDO = final_color;
    float all_foam = max(max(foam_mask, shore_foam_hard), ship_foam_hard);
    METALLIC = metallic * (1.0 - all_foam);
    ROUGHNESS = mix(roughness, 0.9, all_foam);
    SPECULAR = 0.3;

    // Foam is always opaque
    float base_alpha = mix(water_alpha, 1.0, depth_opacity);
    ALPHA = mix(base_alpha, 1.0, all_foam);
    float dist_from_center = length(world_pos.xz - fade_center);

    // Horizon fade: outer edge fades to transparent, blending with skybox
    float horizon_alpha = smoothstep(horizon_fade_start + horizon_fade_extent, horizon_fade_start, dist_from_center);
    ALPHA *= horizon_alpha;

    EMISSION = vec3(0.0);
	if (exploration_enabled) {
		vec3 deck = exploration_deck(world_pos, CAMERA_POSITION_WORLD);
		float cloud = exploration_cloud(deck.xy, TIME);
		vec2 fog = exploration_amounts(exploration_known(world_pos.xz), cloud);
		float memory = mix(1.0, exploration_memory_brightness, fog.y);
		ALBEDO = mix(ALBEDO, vec3(dot(ALBEDO, vec3(0.3, 0.59, 0.11))), fog.y * 0.4) * memory;
		EMISSION *= memory;
		SPECULAR *= memory;
		ALBEDO = mix(ALBEDO, vec3(0.0), fog.x);
		EMISSION = mix(EMISSION, exploration_cloud_color(cloud), fog.x);
		METALLIC = mix(METALLIC, 0.0, fog.x);
		SPECULAR = mix(SPECULAR, 0.0, fog.x);
		ROUGHNESS = mix(ROUGHNESS, 1.0, fog.x);
		ALPHA = mix(ALPHA, min(horizon_alpha, exploration_horizon_alpha(deck.z)), fog.x);
	}
}
