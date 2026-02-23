shader_type spatial;
render_mode blend_mix, depth_draw_always, cull_back, diffuse_burley, specular_schlick_ggx;

// Water colors - Nordic fjord palette
uniform vec4 deep_color : source_color = vec4(0.02, 0.08, 0.15, 0.85);
uniform vec4 mid_color : source_color = vec4(0.05, 0.18, 0.28, 0.8);
uniform vec4 shallow_color : source_color = vec4(0.08, 0.28, 0.38, 0.75);
uniform vec4 foam_color : source_color = vec4(0.85, 0.92, 0.98, 0.95);

// Material properties
uniform float metallic : hint_range(0.0, 1.0) = 0.3;
uniform float roughness : hint_range(0.0, 1.0) = 0.1;

// Wave parameters - spectrum-inspired cascades
uniform float wave_speed : hint_range(0.0, 2.0) = 0.4;
uniform float wave_height : hint_range(0.0, 3.0) = 0.25;
uniform float wave_frequency : hint_range(0.001, 0.1) = 0.015;
uniform float wind_direction : hint_range(-3.14159, 3.14159) = 0.2;  // radians, main wave direction

// Small detail waves (ripples) - kept for compatibility, used in foam noise
uniform float ripple_speed : hint_range(0.0, 5.0) = 1.2;
uniform float ripple_scale : hint_range(0.0, 0.5) = 0.08;
uniform float ripple_frequency : hint_range(0.01, 1.0) = 0.1;

// Foam parameters
uniform float foam_amount : hint_range(0.0, 1.0) = 0.15;
uniform float foam_sharpness : hint_range(1.0, 20.0) = 8.0;

// Sun/sky reflection (toned down to avoid harsh flashes)
uniform vec3 sun_direction = vec3(0.3, 0.8, 0.3);
uniform float sun_intensity : hint_range(0.0, 1.0) = 0.25;

// Radial opacity: inner area (game world + margin) = opaque, outer ~25% of mesh fades to transparent
// Set fade_center to world center (XZ), fade_outer_radius to water mesh radius. Inner 75% stays opaque.
uniform vec2 fade_center = vec2(0.0, 0.0);
uniform float fade_outer_radius : hint_range(0.0, 10000.0) = 0.0;

// Tile grid: line exactly at tile boundaries (toggle with T; default off)
uniform bool show_grid = false;
uniform float tile_size : hint_range(0.1, 128.0) = 32.0;
uniform vec4 grid_line_color : source_color = vec4(0.08, 0.12, 0.18, 0.7);  // Dark blue line on water
uniform float grid_line_width : hint_range(0.001, 0.2) = 0.015;  // As fraction of tile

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
    
    // Depth-based color mixing (simulated - based on view angle)
    float depth_factor = 1.0 - fresnel;
    vec3 water_base = mix(deep_color.rgb, mid_color.rgb, depth_factor * 0.5);
    water_base = mix(water_base, shallow_color.rgb, fresnel * 0.3);
    
    // No specular flair/flash on water
    vec3 sun_dir = normalize(sun_direction);
    
    // Subsurface scattering approximation (light through waves)
    float sss = pow(max(dot(VIEW, -sun_dir), 0.0), 2.0) * 0.15;
    vec3 sss_color = shallow_color.rgb * sss;
    
    // Foam on wave crests
    float foam_mask = pow(wave_crest, foam_sharpness) * foam_amount;
    foam_mask += snoise(world_pos.xz * 0.5 + TIME * 0.1) * 0.1 * foam_amount;
    foam_mask = clamp(foam_mask, 0.0, 1.0);
    
    // Combine colors
    vec3 final_color = water_base;
    final_color += sss_color;
    final_color = mix(final_color, foam_color.rgb, foam_mask);
    
    // Sky reflection tint
    vec3 sky_color = vec3(0.5, 0.65, 0.8);
    final_color = mix(final_color, sky_color, fresnel * 0.25);
    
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
    
    ALBEDO = final_color;
    METALLIC = metallic * (1.0 - foam_mask);
    ROUGHNESS = mix(roughness, 0.8, foam_mask);
    SPECULAR = 0.3;
    
    // Inner area (game world + margin) = fully opaque; outer ~25% of mesh fades to transparent
    float dist = length(world_pos.xz - fade_center);
    float inner_radius = fade_outer_radius * 0.75; // opaque from center to 75% of radius
    float edge_alpha = (fade_outer_radius > 0.0)
        ? smoothstep(fade_outer_radius, inner_radius, dist)
        : 1.0;
    ALPHA = edge_alpha;
    
    EMISSION = vec3(0.0);
}
