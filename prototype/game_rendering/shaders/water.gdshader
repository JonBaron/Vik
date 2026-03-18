shader_type spatial;
render_mode blend_mix, depth_draw_always, cull_back, diffuse_burley, specular_schlick_ggx;

// Water colors - Nordic fjord palette (muted teal-gray)
uniform vec4 deep_color : source_color = vec4(0.05, 0.12, 0.22, 0.88);
uniform vec4 mid_color : source_color = vec4(0.10, 0.22, 0.34, 0.82);
uniform vec4 shallow_color : source_color = vec4(0.16, 0.32, 0.42, 0.76);
uniform vec4 foam_color : source_color = vec4(0.80, 0.85, 0.90, 0.94);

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

// Effect toggles (runtime)
uniform bool enable_wave_foam = true;   // foam on wave crests
uniform bool enable_shore_foam = true;  // depth-based shoreline foam
uniform bool enable_ship_foam = true;   // hull foam + bow wave + wake (per-ship)
uniform bool enable_kelvin_wake = true; // Kelvin V-wake arms inside ship_foam_contribution()
uniform bool enable_trail_foam = true;  // persistent wake trail foam

// Shoreline foam: white foam where water is shallow (depth texture required)
uniform float shore_foam_depth : hint_range(0.0, 10.0) = 2.5;   // Water depth (m) at which foam begins
uniform float shore_foam_strength : hint_range(0.0, 1.0) = 0.85; // Max foam opacity at shore edge
uniform float shore_foam_noise_scale : hint_range(0.005, 0.2) = 0.06; // Noise scale for jagged foam edge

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

// Map edge: blend to fully opaque outside the play area
uniform vec2 fade_center = vec2(0.0, 0.0);
uniform float map_radius : hint_range(0.0, 10000.0) = 512.0;     // Half of play area; water goes opaque outside this
uniform float map_edge_blend : hint_range(0.0, 500.0) = 150.0;   // Blend zone in world units at map boundary

// Horizon fade: outer edge of ocean fades to transparent, blending with skybox
uniform float horizon_fade_start : hint_range(0.0, 5000.0) = 800.0;   // Distance from fade_center where full alpha ends
uniform float horizon_fade_extent : hint_range(0.0, 3000.0) = 1200.0; // Fade zone width; beyond start+extent alpha=0

// Ship wake + hull foam: positions/headings passed from world.gd each frame.
// ship_data[i] = vec4(world_x, world_z, fwd_x, fwd_z)  fwd = normalized bow direction in XZ
uniform int ship_count : hint_range(0, 8) = 0;
uniform vec4 ship_data[8];

// Wake trail: ring buffer of recent ship positions for persistent wake tracks.
// 8 ships x 16 trail points = 128 entries. Layout: ship i starts at i*16.
uniform vec4 ship_trail_data[128];
uniform float ship_trail_counts[8];
uniform float trail_foam_strength : hint_range(0.0, 1.0) = 0.05;

// Tile grid: line exactly at tile boundaries (toggle with T; default off)
uniform bool show_grid = false;
uniform float tile_size : hint_range(0.1, 128.0) = 32.0;
uniform vec4 grid_line_color : source_color = vec4(0.08, 0.12, 0.18, 0.7);  // Dark blue line on water
uniform float grid_line_width : hint_range(0.001, 0.2) = 0.015;  // As fraction of tile

// Depth-based light absorption (like GodotOceanWaves): red/green/blue absorbed at different depths.
// Requires depth_texture and screen_texture (engine provides when available). Higher = that channel fades over longer distance.
uniform bool use_depth_color_tint = false;  // Set true when depth/screen textures are provided (e.g. by engine or viewport)
uniform vec3 depth_color_consumption = vec3(7.5, 22.0, 38.0);  // R, G, B: shallow→turquoise, deep→blue. Coastal: e.g. blue=18 for greener.
uniform sampler2D depth_texture : hint_depth_texture, filter_linear;
uniform sampler2D screen_texture : hint_screen_texture, filter_linear_mipmap;

varying vec3 world_pos;
varying float wave_crest;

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

// Returns foam intensity [0,1] for hull + Kelvin V-wake of one ship.
// ship: xy = world XZ position, zw = normalized bow direction in XZ plane.
float ship_foam_contribution(vec4 ship, vec2 pos, float time) {
    vec2 ship_xz = ship.xy;
    vec2 fwd     = ship.zw;                    // bow direction
    vec2 side    = vec2(-fwd.y, fwd.x);        // perpendicular (starboard)

    vec2  to_pixel    = pos - ship_xz;
    float dist        = length(to_pixel);
    float fwd_dot     = dot(to_pixel, fwd);    // + ahead, - behind
    float side_dot    = abs(dot(to_pixel, side));

    // Hull foam: tight circle around hull, noise-broken edge
    float hull_n = snoise(pos * 0.18 + time * 0.12) * 0.5 + 0.5;
    float hull_r = 10.0 + hull_n * 6.0;       // 10–16 m radius
    float hull   = 1.0 - smoothstep(hull_r * 0.35, hull_r, dist);

    // Bow wave: small crescent ahead of hull
    float bow_dist   = max(0.0, fwd_dot);
    float bow_spread = bow_dist * 0.55;
    float bow        = (1.0 - smoothstep(bow_spread, bow_spread + 5.0, side_dot))
                     * (1.0 - smoothstep(4.0, 18.0, bow_dist));

    // Kelvin wake (V-shape behind): half-angle ≈ 19.5°, tan ≈ 0.35
    float wake_dist   = max(0.0, -fwd_dot);
    float wake_spread = wake_dist * 0.35;
    float wake_n      = snoise(pos * 0.09 - vec2(time * 0.08, 0.0)) * 0.5 + 0.5;
    float wake_w      = wake_spread + 4.0 + wake_n * 5.0;  // noisy edge
    float wake        = (1.0 - smoothstep(wake_w * 0.3, wake_w, side_dot))
                      * smoothstep(6.0,  18.0, wake_dist)               // fade in
                      * (1.0 - smoothstep(28.0, 80.0, wake_dist));      // fade out

    // Suppress center streak: wake should mainly appear in the Kelvin V arms
    float wake_center_damp = smoothstep(0.0, 3.0, side_dot);
    wake *= wake_center_damp;

    float kelvin = enable_kelvin_wake ? wake * 0.45 : 0.0;
    return clamp(hull * 0.85 + bow * 0.65 + kelvin, 0.0, 1.0);
}


// Foam from a single trail point: subtle Kelvin V-wake, no center streak.
// age: 0.0 = freshest, 1.0 = oldest. Returns intensity [0,1].
float trail_point_foam(vec4 pt, vec2 pos, float time, float age) {
    vec2 pt_xz = pt.xy;
    vec2 fwd   = pt.zw;
    if (length(pt_xz) < 0.1) return 0.0;
    if (length(fwd) < 0.5) return 0.0;

    vec2 side  = vec2(-fwd.y, fwd.x);
    vec2  to_pixel = pos - pt_xz;
    float dist     = length(to_pixel);
    if (dist > 50.0) return 0.0;

    float fwd_dot  = dot(to_pixel, fwd);
    float side_dot = abs(dot(to_pixel, side));

    float wake_dist   = max(0.0, -fwd_dot);
    float wake_spread = wake_dist * 0.25;
    float wake_n      = snoise(pos * 0.08 - vec2(time * 0.05, 0.0)) * 0.5 + 0.5;
    float wake_w      = wake_spread + 2.0 + wake_n * 2.5;
    float wake        = (1.0 - smoothstep(wake_w * 0.4, wake_w, side_dot))
                      * smoothstep(2.0, 8.0, wake_dist)
                      * (1.0 - smoothstep(18.0, 40.0, wake_dist));

    // Suppress center streak: foam only appears in V-arms
    float center_damp = smoothstep(0.0, 3.0, side_dot);
    wake *= center_damp;

    float fade = (1.0 - age) * (1.0 - age);
    return wake * 0.3 * fade;
}


// Accumulate trail foam for one ship (index i). Returns max foam [0,1].
float trail_foam_for_ship(int ship_idx, vec2 pos, float time) {
    int count = int(ship_trail_counts[ship_idx]);
    if (count < 2) return 0.0;
    int base = ship_idx * 16;
    float foam = 0.0;
    float count_f = float(count - 1);
    // Fixed upper bound for shader loop unrolling; break when past valid points
    for (int j = 1; j < 16; j++) {
        if (j >= count) break;
        float age = float(j) / count_f;
        foam = max(foam, trail_point_foam(ship_trail_data[base + j], pos, time, age));
    }
    return foam;
}


void vertex() {
    world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
    
    float time = TIME * wave_speed;
    float wind = wind_direction;
    
    // Cascade scales: more cycles = clearer, more distinct waves (not higher)
    float scale_large = wave_frequency * 2.5;
    float scale_medium = wave_frequency * 6.0;
    float scale_small = wave_frequency * 18.0;
    
    vec2 uv_large = world_pos.xz * scale_large;
    vec2 uv_medium = world_pos.xz * scale_medium;
    vec2 uv_small = world_pos.xz * scale_small;
    
    // Wave cascades: large swells + medium chop + small detail
    float h_large = wave_sum(uv_large, time, wind);
    float h_medium = wave_sum(uv_medium, time * 1.1, wind + 0.3);
    float h_small = wave_sum(uv_small, time * 1.2, wind - 0.2);
    
    float A_large = 1.0;
    float A_medium = 0.5;
    float A_small = 0.2;
    float total_height_raw = A_large * h_large + A_medium * h_medium + A_small * h_small;
    // Normalize so displacement is in [-wave_height, +wave_height] (e.g. wave_height=3 -> -3 to +3)
    const float WAVE_SUM_RANGE = 2.8;  // approximate max of |total_height_raw|
    float total_height = total_height_raw * (wave_height / WAVE_SUM_RANGE);
    VERTEX.y += total_height;
    
    // Normals from analytical derivatives (same normalization)
    vec2 grad_large = wave_sum_derivatives(uv_large, time, wind) * (A_large * scale_large);
    vec2 grad_medium = wave_sum_derivatives(uv_medium, time * 1.1, wind + 0.3) * (A_medium * scale_medium);
    vec2 grad_small = wave_sum_derivatives(uv_small, time * 1.2, wind - 0.2) * (A_small * scale_small);
    vec2 grad = (grad_large + grad_medium + grad_small) * (wave_height / WAVE_SUM_RANGE);
    NORMAL = normalize(vec3(-grad.x, 1.0, -grad.y));
    
    // Foam on steep crests (gradient magnitude + height above baseline)
    float gradient_strength = length(grad);
    float crest_height = smoothstep(-0.3, 0.5, total_height_raw);
    wave_crest = clamp(smoothstep(0.05, 0.25, gradient_strength) * (0.6 + 0.4 * crest_height), 0.0, 1.0);
}

void fragment() {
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
    
    // Foam on wave crests
    float foam_mask = pow(wave_crest, foam_sharpness) * foam_amount;
    foam_mask += snoise(world_pos.xz * 0.5 + TIME * 0.1) * 0.1 * foam_amount;
    foam_mask = clamp(foam_mask, 0.0, 1.0);
    if (!enable_wave_foam) {
        foam_mask = 0.0;
    }
    
    vec3 final_color = water_base;
    final_color += sss_color;
    final_color = mix(final_color, foam_color.rgb, foam_mask);
    
    // Reflection: sample screen texture with wave-normal perturbation for environment reflection
    vec2 reflect_uv = SCREEN_UV + NORMAL.xz * reflection_distortion;
    reflect_uv = clamp(reflect_uv, vec2(0.001), vec2(0.999));
    vec3 reflected_scene = texture(screen_texture, reflect_uv).rgb;
    vec3 sky_tint = vec3(0.45, 0.52, 0.62);
    vec3 reflection = mix(sky_tint, reflected_scene, 0.7);
    final_color = mix(final_color, reflection, fresnel * reflection_strength);
    
    // Planar reflection: sharp ship reflections from mirrored SubViewport
    if (has_reflection_texture && planar_reflection_strength > 0.01) {
        vec4 refl_clip = reflection_vp_matrix * vec4(world_pos, 1.0);
        if (refl_clip.w > 0.001) {
            vec2 planar_uv = (refl_clip.xy / refl_clip.w) * 0.5 + 0.5;
            planar_uv.y = 1.0 - planar_uv.y;
            planar_uv += NORMAL.xz * reflection_distortion * 0.8;
            if (planar_uv.x > 0.001 && planar_uv.x < 0.999
                && planar_uv.y > 0.001 && planar_uv.y < 0.999) {
                vec4 planar_sample = texture(reflection_texture, planar_uv);
                float ship_alpha = planar_sample.a * planar_reflection_strength * fresnel;
                final_color = mix(final_color, planar_sample.rgb, clamp(ship_alpha, 0.0, 1.0));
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

    // Guard 2: object is above water surface.
    // True shoreline terrain is at world Y ≈ [-30, +0.5] (underwater to just above water).
    // Ships, trees, and elevated land are at world Y >> water surface → no foam.
    // world_pos.y is the animated water surface height (~0 + wave offset).
    float seabed_above_surface = seabed_world_y - world_pos.y;
    float above_water_mask = 1.0 - smoothstep(0.3, 1.5, seabed_above_surface);

    float foam_valid = not_far_plane * above_water_mask;

    float seabed_z = view_seabed.z;
    float surface_z = (VIEW_MATRIX * vec4(world_pos, 1.0)).z;
    float water_depth_m = max(0.0, surface_z - seabed_z);

    // Noisy threshold so the foam edge is organic, not a clean line
    float shore_noise = snoise(world_pos.xz * shore_foam_noise_scale + vec2(TIME * 0.18, 0.0)) * 0.5 + 0.5;
    float foam_threshold = shore_foam_depth * (0.6 + 0.4 * shore_noise);
    float shore_foam_t = 1.0 - smoothstep(0.0, foam_threshold, water_depth_m);
    shore_foam_t = pow(shore_foam_t, 1.5);  // sharpen toward shore edge
    shore_foam_t *= foam_valid;             // suppress foam on ships, trees, and mesh edge
    if (!enable_shore_foam) {
        shore_foam_t = 0.0;
    }

    final_color = mix(final_color, foam_color.rgb, shore_foam_t * shore_foam_strength);

    // --- Ship hull foam + Kelvin wake ---
    float ship_foam_total = 0.0;
    float t = TIME * wave_speed;
    if (enable_ship_foam) {
        for (int i = 0; i < ship_count; i++) {
            ship_foam_total = max(ship_foam_total, ship_foam_contribution(ship_data[i], world_pos.xz, t));
        }
    }
    final_color = mix(final_color, foam_color.rgb, ship_foam_total);

    // --- Wake trail: fading foam along recent ship paths ---
    float trail_foam_total = 0.0;
    if (enable_trail_foam) {
        for (int i = 0; i < ship_count; i++) {
            trail_foam_total = max(trail_foam_total, trail_foam_for_ship(i, world_pos.xz, t));
        }
    }
    trail_foam_total *= trail_foam_strength;
    final_color = mix(final_color, foam_color.rgb, trail_foam_total);

    ALBEDO = final_color;
    float all_foam = max(max(foam_mask, shore_foam_t), max(ship_foam_total, trail_foam_total));
    METALLIC = metallic * (1.0 - all_foam);
    ROUGHNESS = mix(roughness, 0.85, all_foam);
    SPECULAR = 0.3;

    // Uniform transparency inside play area; foam at shore is always opaque
    float dist_from_center = length(world_pos.xz - fade_center);
    float edge_t = smoothstep(map_radius - map_edge_blend, map_radius, dist_from_center);
    float base_alpha = mix(water_alpha, 1.0, edge_t);
    ALPHA = mix(base_alpha, 1.0, max(shore_foam_t, max(ship_foam_total, trail_foam_total)));

    // Horizon fade: outer edge fades to transparent, blending with skybox
    float horizon_alpha = smoothstep(horizon_fade_start + horizon_fade_extent, horizon_fade_start, dist_from_center);
    ALPHA *= horizon_alpha;

    EMISSION = vec3(0.0);
}
