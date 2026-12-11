extends RefCounted
class_name HeightmapGenerator
## Vestland skjærgård heightmap.
## Three-tier island hierarchy:
##   1. Main island   – large, elongated ellipsoid (~NW-SE axis like Vestland)
##   2. Medium islands – smaller, rounder, scattered near the main island
##   3. Skjær          – tiny rocks, scattered along main island perimeter
## Domain warp applied to main island for organic coasts (NOT to skjær – they are too small).
## Meadow-flatten pass creates flat lowlands suitable for buildings.
## Returns 2D array heightmap[x][y] in metres; sea level = 0.

# ── Main islands ──────────────────────────────────────────────────────────────
const MAIN_COUNT_MIN: int = 2           ## Min number of main islands
const MAIN_COUNT_MAX: int = 4           ## Max number of main islands
const MAIN_RADIUS_FRAC: float = 0.15    ## Radius = grid_size × this (smaller → fit more)
const MAIN_MIN_DIST_MULT: float = 3.5   ## Min distance between main island centres (× radius)
const MAIN_ELONGATION: float = 2.0      ## Long axis / short axis ratio
const MAIN_ANGLE_BIAS: float = -0.52    ## Radians: approx. NW-SE direction
const MAIN_ANGLE_VAR: float = 0.45      ## Seed-driven rotation variation (±radians)

# ── Medium islands ────────────────────────────────────────────────────────────
const MED_COUNT_MIN: int = 3
const MED_COUNT_MAX: int = 5
const MED_RADIUS_FRAC_MIN: float = 0.10  ## Min radius as fraction of grid_size
const MED_RADIUS_FRAC_MAX: float = 0.20  ## Max radius as fraction of grid_size

# ── Skjær (tiny rocks/islets along perimeter) ─────────────────────────────────
const SKAER_COUNT_MIN: int = 8
const SKAER_COUNT_MAX: int = 20
const SKAER_RADIUS_MIN: float = 1.0     ## Tiles
const SKAER_RADIUS_MAX: float = 5.0      ## Tiles
const SKAER_SCATTER_RANGE: float = 2.5   ## Distance beyond main edge (multiplier of main_radius)

# ── Height ─────────────────────────────────────────────────────────────────────
const SHORE_THRESHOLD: float = 0.3      ## Field value at waterline
## Metres of height per tile inland from the shore, so an island's height follows its size
## (a 60-tile map gives about 100 m at the centre of a main island, a 16-tile map about 27 m).
const LAND_RISE: float = 11.5
## Each world is flatter or more rugged than LAND_RISE by up to this fraction (from the seed).
const LAND_RISE_VARIATION: float = 0.3
## Sea depths are for a SEA_REFERENCE_GRID map and scale with map size, like the islands do.
const HEIGHT_SEA_DEEP: float = -25.0     ## Open sea floor (far from all islands)
const HEIGHT_SEA_EDGE: float = -50.0    ## At map boundary
const SEA_REFERENCE_GRID: float = 60.0
## Land peaks where islands overlap are capped at this many main island radii of rise.
const LAND_PEAK_RADII: float = 1.25
const EDGE_FALLOFF_START: float = 0.25   ## Edge fade begins at this fraction of max_dist

# ── Shape noise ────────────────────────────────────────────────────────────────
const FBM_FREQ: float = 0.025
const WARP_STRENGTH: float = 4.0         ## Tiles; domain warp for main island organic coast
const COAST_NOISE: float = 0.20          ## FBM added to field → wiggles waterline

# ── Meadow / eng (flat buildable lowland) ────────────────────────────────────
const MEADOW_SLOPE_THRESH: float = 1.5   ## Max height diff (m) with any 4-neighbour
const MEADOW_H_MIN: float = 0.5
const MEADOW_H_MAX: float = 18.0
const MEADOW_TARGET: float = 4.5
const MEADOW_FLATTEN: float = 0.75       ## Blend per pass (higher = harder flatten per iteration)
const MEADOW_FLATTEN_ITERS: int = 3      ## Number of flatten passes (runs again after final smooth)

# ── Coast ridged detail ────────────────────────────────────────────────────────
const RIDGED_FREQ: float = 0.09
const COAST_DETAIL_R: float = 2.5
const DETAIL_AMP: float = 3.5

# ── Smoothing ─────────────────────────────────────────────────────────────────
const SMOOTH_ITERS: int = 1


static func get_default_config() -> Dictionary:
	return {
		"main_count_min": MAIN_COUNT_MIN,
		"main_count_max": MAIN_COUNT_MAX,
		"main_radius_frac": MAIN_RADIUS_FRAC,
		"main_min_dist_mult": MAIN_MIN_DIST_MULT,
		"main_elongation": MAIN_ELONGATION,
		"main_angle_bias": MAIN_ANGLE_BIAS,
		"main_angle_var": MAIN_ANGLE_VAR,
		"med_count_min": MED_COUNT_MIN,
		"med_count_max": MED_COUNT_MAX,
		"med_radius_frac_min": MED_RADIUS_FRAC_MIN,
		"med_radius_frac_max": MED_RADIUS_FRAC_MAX,
		"skaer_count_min": SKAER_COUNT_MIN,
		"skaer_count_max": SKAER_COUNT_MAX,
		"skaer_radius_min": SKAER_RADIUS_MIN,
		"skaer_radius_max": SKAER_RADIUS_MAX,
		"skaer_scatter_range": SKAER_SCATTER_RANGE,
		"shore_threshold": SHORE_THRESHOLD,
		"land_rise": LAND_RISE,
		"land_rise_variation": LAND_RISE_VARIATION,
		"height_sea_deep": HEIGHT_SEA_DEEP,
		"height_sea_edge": HEIGHT_SEA_EDGE,
		"edge_falloff_start": EDGE_FALLOFF_START,
		"fbm_freq": FBM_FREQ,
		"warp_strength": WARP_STRENGTH,
		"coast_noise": COAST_NOISE,
		"meadow_slope_thresh": MEADOW_SLOPE_THRESH,
		"meadow_h_min": MEADOW_H_MIN,
		"meadow_h_max": MEADOW_H_MAX,
		"meadow_target": MEADOW_TARGET,
		"meadow_flatten": MEADOW_FLATTEN,
		"meadow_flatten_iters": MEADOW_FLATTEN_ITERS,
		"ridged_freq": RIDGED_FREQ,
		"coast_detail_r": COAST_DETAIL_R,
		"detail_amp": DETAIL_AMP,
		"smooth_iters": SMOOTH_ITERS,
	}


static func _cfg(config: Dictionary, key: String, default_val) -> Variant:
	return config[key] if key in config else default_val


# ── Main entry point ───────────────────────────────────────────────────────────
static func generate_heightmap(grid_size: int, world_seed: int, config: Dictionary = {}) -> Array:
	seed(world_seed)

	var main_count_min: int      = int(_cfg(config, "main_count_min",    MAIN_COUNT_MIN))
	var main_count_max: int      = int(_cfg(config, "main_count_max",    MAIN_COUNT_MAX))
	var main_radius_frac: float  = _cfg(config, "main_radius_frac",     MAIN_RADIUS_FRAC)
	var main_min_dist: float     = _cfg(config, "main_min_dist_mult",   MAIN_MIN_DIST_MULT)
	var main_elongation: float   = _cfg(config, "main_elongation",      MAIN_ELONGATION)
	var main_angle_bias: float   = _cfg(config, "main_angle_bias",      MAIN_ANGLE_BIAS)
	var main_angle_var: float    = _cfg(config, "main_angle_var",       MAIN_ANGLE_VAR)
	var med_count_min: int       = int(_cfg(config, "med_count_min",   MED_COUNT_MIN))
	var med_count_max: int       = int(_cfg(config, "med_count_max",   MED_COUNT_MAX))
	var med_rad_min: float       = _cfg(config, "med_radius_frac_min", MED_RADIUS_FRAC_MIN)
	var med_rad_max: float       = _cfg(config, "med_radius_frac_max", MED_RADIUS_FRAC_MAX)
	var skaer_min: int           = int(_cfg(config, "skaer_count_min", SKAER_COUNT_MIN))
	var skaer_max: int           = int(_cfg(config, "skaer_count_max", SKAER_COUNT_MAX))
	var skaer_r_min: float       = _cfg(config, "skaer_radius_min",    SKAER_RADIUS_MIN)
	var skaer_r_max: float       = _cfg(config, "skaer_radius_max",    SKAER_RADIUS_MAX)
	var skaer_scatter: float     = _cfg(config, "skaer_scatter_range", SKAER_SCATTER_RANGE)
	var shore_t: float           = _cfg(config, "shore_threshold",     SHORE_THRESHOLD)
	var land_rise: float         = _cfg(config, "land_rise",           LAND_RISE)
	var rise_var: float          = _cfg(config, "land_rise_variation", LAND_RISE_VARIATION)
	var h_sea: float             = _cfg(config, "height_sea_deep",     HEIGHT_SEA_DEEP)
	var h_edge: float            = _cfg(config, "height_sea_edge",     HEIGHT_SEA_EDGE)
	var edge_start: float        = _cfg(config, "edge_falloff_start",  EDGE_FALLOFF_START)
	var fbm_freq: float          = _cfg(config, "fbm_freq",            FBM_FREQ)
	var warp_str: float          = _cfg(config, "warp_strength",       WARP_STRENGTH)
	var coast_noise: float       = _cfg(config, "coast_noise",         COAST_NOISE)
	var meadow_slope: float      = _cfg(config, "meadow_slope_thresh", MEADOW_SLOPE_THRESH)
	var meadow_h_min: float      = _cfg(config, "meadow_h_min",        MEADOW_H_MIN)
	var meadow_h_max: float      = _cfg(config, "meadow_h_max",        MEADOW_H_MAX)
	var meadow_target: float     = _cfg(config, "meadow_target",       MEADOW_TARGET)
	var meadow_flatten: float    = _cfg(config, "meadow_flatten",      MEADOW_FLATTEN)
	var meadow_iters: int        = int(_cfg(config, "meadow_flatten_iters", MEADOW_FLATTEN_ITERS))
	var ridged_freq: float       = _cfg(config, "ridged_freq",         RIDGED_FREQ)
	var coast_r: float           = _cfg(config, "coast_detail_r",      COAST_DETAIL_R)
	var detail_amp: float        = _cfg(config, "detail_amp",          DETAIL_AMP)
	var smooth_iters: int        = int(_cfg(config, "smooth_iters",    SMOOTH_ITERS))

	var main_radius: float = grid_size * main_radius_frac
	var med_r_min: float   = grid_size * med_rad_min
	var med_r_max: float   = grid_size * med_rad_max

	var shape_noise = _make_fbm(world_seed,     fbm_freq)
	var warp_noise  = _make_warp(world_seed + 1)
	var ridged      = _make_ridged(world_seed + 2, ridged_freq)

	# Height scale: land→metres, sea→metres (both anchored at shore_threshold = 0m). Own RNG so the
	# variation does not shift the global sequence that places islands and settlements.
	var rise_rng := RandomNumberGenerator.new()
	rise_rng.seed = world_seed + 3
	var land_scale: float = land_rise * (1.0 + rise_rng.randf_range(-rise_var, rise_var))
	var land_peak: float = land_scale * (main_radius * LAND_PEAK_RADII - shore_t)
	h_sea *= grid_size / SEA_REFERENCE_GRID
	h_edge *= grid_size / SEA_REFERENCE_GRID
	var sea_scale: float  = absf(h_sea) / maxf(0.001, shore_t)

	var cx: float = grid_size * 0.5
	var cy: float = grid_size * 0.5
	var max_dist: float = sqrt(cx * cx + cy * cy)
	var margin: float = grid_size * 0.12

	# ── 1. Place islands ────────────────────────────────────────────────────────

	# Main islands: placed with guaranteed minimum separation to stay distinct
	var num_main: int = randi_range(main_count_min, main_count_max)
	var main_islands: Array = []
	var min_sep: float = main_radius * main_min_dist
	var max_attempts: int = 60
	for _i in range(num_main):
		var angle: float = main_angle_bias + (randf() - 0.5) * main_angle_var * 2.0
		var placed := false
		for _a in range(max_attempts):
			var px: float = margin + randf() * (grid_size - 2.0 * margin)
			var py: float = margin + randf() * (grid_size - 2.0 * margin)
			var pos := Vector2(px, py)
			var ok := true
			for existing: Dictionary in main_islands:
				if pos.distance_to(existing["pos"]) < min_sep:
					ok = false
					break
			if ok:
				main_islands.append({"pos": pos, "radius": main_radius, "angle": angle})
				placed = true
				break
		if not placed and main_islands.size() == 0:
			# Guarantee at least one island
			main_islands.append({"pos": Vector2(cx, cy), "radius": main_radius, "angle": angle})

	# Medium islands: always placed OUTSIDE main island perimeters (1.1–2.2× radius away)
	var num_med: int = randi_range(med_count_min, med_count_max)
	var med_islands: Array = []
	for i in range(num_med):
		var ref: Dictionary = main_islands[i % main_islands.size()]
		var rpos: Vector2 = ref["pos"]
		var rrad: float = ref["radius"]
		# Start beyond the island shore so medium islands are visually separate
		var dist: float = rrad * (1.1 + randf() * 1.1)
		var ang: float = randf() * TAU
		var px: float = clampf(rpos.x + cos(ang) * dist, margin * 0.5, grid_size - margin * 0.5)
		var py: float = clampf(rpos.y + sin(ang) * dist, margin * 0.5, grid_size - margin * 0.5)
		var r: float = med_r_min + randf() * (med_r_max - med_r_min)
		med_islands.append({"pos": Vector2(px, py), "radius": r})

	# Skjær: scatter along main island perimeter
	var num_skaer: int = randi_range(skaer_min, skaer_max)
	var skaer_list: Array = []
	for i in range(num_skaer):
		var ref: Dictionary = main_islands[i % main_islands.size()]
		var rpos: Vector2 = ref["pos"]
		var rrad: float = ref["radius"]
		var ang: float = randf() * TAU
		# Place at island edge + 0–skaer_scatter × radius offshore
		var dist: float = rrad * (1.0 + randf() * skaer_scatter)
		var px: float = clampf(rpos.x + cos(ang) * dist, 0.5, grid_size - 0.5)
		var py: float = clampf(rpos.y + sin(ang) * dist, 0.5, grid_size - 0.5)
		var r: float = skaer_r_min + randf() * (skaer_r_max - skaer_r_min)
		skaer_list.append({"pos": Vector2(px, py), "radius": r})

	# ── 2. Build heightmap ──────────────────────────────────────────────────────
	var heightmap: Array = []
	for x in range(grid_size):
		heightmap.append([])
		for y in range(grid_size):
			var fx := float(x)
			var fy := float(y)

			# Domain warp for main island coast (full strength)
			var wx: float = warp_noise.get_noise_2d(fx, fy) * warp_str
			var wy: float = warp_noise.get_noise_2d(fx + 1000.0, fy) * warp_str
			var sx: float = fx + wx
			var sy: float = fy + wy

			# Light warp for medium islands (survives even with small radius)
			var sx_med: float = fx + wx * 0.3
			var sy_med: float = fy + wy * 0.3

			# Coast FBM: wiggles the waterline for organic shores
			var cfbm: float = shape_noise.get_noise_2d(sx, sy) * coast_noise

			# Main island fields (ellipsoid, full warp)
			var main_field: float = 0.0
			for isl: Dictionary in main_islands:
				var ipos: Vector2 = isl["pos"]
				var ir: float     = isl["radius"]
				var iang: float   = isl["angle"]
				var ddx: float = sx - ipos.x
				var ddy: float = sy - ipos.y
				var dx_r: float = cos(iang) * ddx + sin(iang) * ddy
				var dy_r: float = -sin(iang) * ddx + cos(iang) * ddy
				var ed: float = sqrt((dx_r / main_elongation) * (dx_r / main_elongation) + dy_r * dy_r)
				main_field += maxf(0.0, ir - ed)

			# Medium island fields (circle, light warp)
			var med_field: float = 0.0
			for isl: Dictionary in med_islands:
				var ipos: Vector2 = isl["pos"]
				var ir: float     = isl["radius"]
				var d: float = Vector2(sx_med, sy_med).distance_to(ipos)
				med_field += maxf(0.0, ir - d)

			# Skjær fields (circle, NO warp – too small to survive it)
			var skaer_field: float = 0.0
			for sk: Dictionary in skaer_list:
				var ipos: Vector2 = sk["pos"]
				var ir: float     = sk["radius"]
				var d: float = Vector2(fx, fy).distance_to(ipos)
				# Use coast FBM to slightly vary skjær size/shape
				skaer_field += maxf(0.0, ir - d + cfbm * ir * 0.4)

			var combined: float = main_field + med_field + skaer_field + cfbm

			# Field → height
			var h: float
			if combined >= shore_t:
				h = minf((combined - shore_t) * land_scale, land_peak)
			else:
				h = (combined - shore_t) * sea_scale  # negative: deeper further from islands

			# Edge falloff: blend to h_edge at map boundary
			var edx: float = fx - cx
			var edy: float = fy - cy
			var edge_t: float = clampf((sqrt(edx * edx + edy * edy) / max_dist - edge_start) / (1.0 - edge_start), 0.0, 1.0)
			var edge_fall: float = edge_t * edge_t * (3.0 - 2.0 * edge_t)
			h = lerp(h, h_edge, edge_fall)

			heightmap[x].append(h)

	# ── 3. SDF to water ─────────────────────────────────────────────────────────
	var is_water: Array = []
	for x in range(grid_size):
		is_water.append([])
		for y in range(grid_size):
			is_water[x].append(heightmap[x][y] < 0.0)

	var dist_coast: Array = _compute_sdf(is_water, grid_size)

	# ── 4. Ridged coast detail ────────────────────────────────────────────────
	for x in range(grid_size):
		for y in range(grid_size):
			if is_water[x][y]:
				continue
			var d: float = dist_coast[x][y]
			var mask: float = 1.0 - _smoothstep(0.0, coast_r, d)
			if mask > 0.0:
				var fx := float(x)
				var fy := float(y)
				var wx: float = warp_noise.get_noise_2d(fx, fy) * warp_str
				var wy: float = warp_noise.get_noise_2d(fx + 1000.0, fy) * warp_str
				heightmap[x][y] += ridged.get_noise_2d(fx + wx, fy + wy) * mask * detail_amp

	# ── 5. Meadow flatten (flat lowland → eng for buildings) ────────────────────
	# Multiple passes: each pass pushes qualifying tiles closer to target.
	for _i in range(meadow_iters):
		_apply_meadow_flatten(heightmap, is_water, grid_size,
			meadow_slope, meadow_h_min, meadow_h_max, meadow_target, meadow_flatten)

	# ── 6. Final smooth ──────────────────────────────────────────────────────────
	_smooth_heightmap(heightmap, is_water, grid_size, smooth_iters)

	# ── 7. Post-smooth flatten pass: restore flatness that smooth partially undid ─
	_apply_meadow_flatten(heightmap, is_water, grid_size,
		meadow_slope, meadow_h_min, meadow_h_max, meadow_target, meadow_flatten)

	return heightmap


# ── Meadow flatten: identifies flat low areas and pushes them toward a target height ──
static func _apply_meadow_flatten(
		heightmap: Array, is_water: Array, grid_size: int,
		slope_thresh: float, h_min: float, h_max: float,
		target: float, blend: float) -> void:
	for x in range(grid_size):
		for y in range(grid_size):
			if is_water[x][y]:
				continue
			var h: float = heightmap[x][y]
			if h < h_min or h > h_max:
				continue
			var max_diff: float = 0.0
			for ddx in [-1, 1]:
				var nx: int = x + ddx
				if nx >= 0 and nx < grid_size:
					max_diff = maxf(max_diff, absf(h - heightmap[nx][y]))
			for ddy in [-1, 1]:
				var ny: int = y + ddy
				if ny >= 0 and ny < grid_size:
					max_diff = maxf(max_diff, absf(h - heightmap[x][ny]))
			if max_diff < slope_thresh:
				heightmap[x][y] = lerp(h, target, blend)


# ── Smooth land tiles ────────────────────────────────────────────────────────
static func _smooth_heightmap(heightmap: Array, is_water: Array, grid_size: int, iterations: int) -> void:
	for _iter in range(iterations):
		var buf: Array = []
		for x in range(grid_size):
			buf.append(heightmap[x].duplicate())
		for x in range(grid_size):
			for y in range(grid_size):
				if is_water[x][y]:
					continue
				var total: float = heightmap[x][y]
				var count: float = 1.0
				for ddx in [-1, 0, 1]:
					for ddy in [-1, 0, 1]:
						if ddx == 0 and ddy == 0:
							continue
						var nx: int = x + ddx
						var ny: int = y + ddy
						if nx >= 0 and nx < grid_size and ny >= 0 and ny < grid_size:
							total += heightmap[nx][ny]
							count += 1.0
				buf[x][y] = lerp(heightmap[x][y], total / count, 0.35)
		for x in range(grid_size):
			for y in range(grid_size):
				heightmap[x][y] = buf[x][y]


# ── SDF: distance from each land tile to nearest water tile ─────────────────
static func _compute_sdf(is_water: Array, grid_size: int) -> Array:
	var dist: Array = []
	for x in range(grid_size):
		dist.append([])
		for y in range(grid_size):
			dist[x].append(999.0 if not is_water[x][y] else 0.0)
	for _pass in range(8):
		for x in range(grid_size):
			for y in range(grid_size):
				if is_water[x][y]:
					continue
				var d: float = dist[x][y]
				for ddx in [-1, 0, 1]:
					for ddy in [-1, 0, 1]:
						var nx: int = x + ddx
						var ny: int = y + ddy
						if nx >= 0 and nx < grid_size and ny >= 0 and ny < grid_size:
							d = minf(d, dist[nx][ny] + sqrt(float(ddx * ddx + ddy * ddy)))
				dist[x][y] = d
	return dist


static func _smoothstep(edge0: float, edge1: float, x: float) -> float:
	var t: float = clampf((x - edge0) / (edge1 - edge0), 0.0, 1.0)
	return t * t * (3.0 - 2.0 * t)


static func _make_fbm(seed_val: int, freq: float) -> FastNoiseLite:
	var n := FastNoiseLite.new()
	n.seed = seed_val
	n.noise_type = FastNoiseLite.TYPE_SIMPLEX
	n.fractal_type = FastNoiseLite.FRACTAL_FBM
	n.frequency = freq
	n.fractal_octaves = 4
	n.fractal_lacunarity = 2.0
	n.fractal_gain = 0.5
	return n


static func _make_warp(seed_val: int) -> FastNoiseLite:
	var n := FastNoiseLite.new()
	n.seed = seed_val
	n.noise_type = FastNoiseLite.TYPE_SIMPLEX
	n.fractal_type = FastNoiseLite.FRACTAL_FBM
	n.frequency = 0.045
	n.fractal_octaves = 3
	n.fractal_lacunarity = 2.0
	n.fractal_gain = 0.5
	return n


static func _make_ridged(seed_val: int, freq: float) -> FastNoiseLite:
	var n := FastNoiseLite.new()
	n.seed = seed_val
	n.noise_type = FastNoiseLite.TYPE_SIMPLEX
	n.fractal_type = FastNoiseLite.FRACTAL_RIDGED
	n.frequency = freq
	n.fractal_octaves = 3
	n.fractal_lacunarity = 2.0
	n.fractal_gain = 0.5
	return n
