extends RefCounted
class_name HeightmapGenerator
## Skjærgård heightmap: Poisson-disc + metaballs for øy-plassering,
## domain-warped FBM for kystform, ridged noise for skjær kun nær kyst.
## Returnerer heightmap i meter (sjønivå = 0).

# Tunables
const POISSON_MIN_RADIUS: float = 5.0
const METABALL_BASE_RADIUS: float = 8.0
const METABALL_RADIUS_VARIATION: float = 0.35
const FBM_FREQUENCY: float = 0.03
const WARP_STRENGTH: float = 20.0
const RIDGED_FREQUENCY: float = 0.12
const COAST_DETAIL_RADIUS: float = 4.0
const DETAIL_AMPLITUDE: float = 12.0
const HEIGHT_LAND_MAX: float = 80.0
const HEIGHT_EDGE: float = -100.0
const EDGE_FALLOFF_POWER: float = 2.5
const DEEP_SEA_THRESHOLD: float = -50.0
const SMOOTH_ITERATIONS: int = 2


static func generate_heightmap(grid_size: int, world_seed: int) -> Array:
	seed(world_seed)
	var base_noise = _create_base_fbm(world_seed)
	var warp_noise = _create_warp_noise(world_seed + 1)
	var ridged_noise = _create_ridged_noise(world_seed + 2)
	var radius_noise = _create_radius_noise(world_seed + 3)

	var cores = _poisson_disc(grid_size, POISSON_MIN_RADIUS, world_seed)
	var radii: Array = []
	for c in cores:
		var n = radius_noise.get_noise_2d(c.x, c.y)
		radii.append(METABALL_BASE_RADIUS + n * METABALL_RADIUS_VARIATION * METABALL_BASE_RADIUS)

	var center_x = (grid_size - 1) / 2.0
	var center_y = (grid_size - 1) / 2.0
	var max_dist = sqrt(center_x * center_x + center_y * center_y)

	var heightmap: Array = []
	for x in range(grid_size):
		heightmap.append([])
		for y in range(grid_size):
			# Domain warp
			var wx = warp_noise.get_noise_2d(x, y) * WARP_STRENGTH
			var wy = warp_noise.get_noise_2d(x + 1000.0, y) * WARP_STRENGTH
			var sx = x + wx
			var sy = y + wy

			# Metaball field
			var field: float = 0.0
			for i in range(cores.size()):
				var c = cores[i]
				var r = maxf(2.0, radii[i])
				var d = sqrt((sx - c.x) * (sx - c.x) + (sy - c.y) * (sy - c.y))
				field += maxf(0.0, r - d)

			# FBM base at warped coords
			var fbm = (base_noise.get_noise_2d(sx, sy) + 1.0) / 2.0

			# Blend: metaball gives islands, FBM modulates shape
			var raw = field * (0.6 + 0.4 * fbm)

			# Normalize to 0..1 range (rough)
			var max_field = METABALL_BASE_RADIUS * 2.5
			var normalized = clampf(raw / max_field, 0.0, 1.2)

			# Edge falloff (ocean ring)
			var dx = x - center_x
			var dy = y - center_y
			var dist = sqrt(dx * dx + dy * dy)
			var normalized_dist = clampf(dist / max_dist, 0.0, 1.0)
			var falloff = pow(normalized_dist, EDGE_FALLOFF_POWER)

			# Scale to meters: land 0..HEIGHT_LAND_MAX, water down to HEIGHT_EDGE
			var height = lerp(normalized * HEIGHT_LAND_MAX, HEIGHT_EDGE, falloff)
			heightmap[x].append(height)

	# SDF for coastline (distance to water)
	var is_water: Array = []
	for x in range(grid_size):
		is_water.append([])
		for y in range(grid_size):
			is_water[x].append(heightmap[x][y] < 0.0)

	var dist_to_coast: Array = _compute_sdf_to_water(is_water, grid_size)

	# Ridged detail only near coast
	for x in range(grid_size):
		for y in range(grid_size):
			if is_water[x][y]:
				continue
			var wx = warp_noise.get_noise_2d(x, y) * WARP_STRENGTH
			var wy = warp_noise.get_noise_2d(x + 1000.0, y) * WARP_STRENGTH
			var sx = x + wx
			var sy = y + wy
			var d = dist_to_coast[x][y]
			var mask = 1.0 - _smoothstep(0.0, COAST_DETAIL_RADIUS, d)
			var ridged_val = ridged_noise.get_noise_2d(sx, sy)
			heightmap[x][y] += ridged_val * mask * DETAIL_AMPLITUDE

	# Smooth land-water transition
	_smooth_heightmap(heightmap, is_water, grid_size)

	return heightmap


static func _poisson_disc(grid_size: int, min_radius: float, world_seed: int) -> Array:
	var cell_size = min_radius / sqrt(2.0)
	var grid: Dictionary = {}
	var active: Array = []
	var points: Array = []

	var first = Vector2(randf() * grid_size, randf() * grid_size)
	active.append(first)
	points.append(first)
	var gi = int(first.x / cell_size)
	var gj = int(first.y / cell_size)
	grid[gi * 10000 + gj] = first

	var k = 30
	while active.size() > 0:
		var idx = randi() % active.size()
		var p = active[idx]
		var found = false
		for _i in range(k):
			var angle = randf() * TAU
			var r = min_radius + randf() * min_radius
			var q = p + Vector2(cos(angle), sin(angle)) * r
			if q.x < 0 or q.x >= grid_size or q.y < 0 or q.y >= grid_size:
				continue
			var qi = int(q.x / cell_size)
			var qj = int(q.y / cell_size)
			var ok = true
			for di in range(-2, 3):
				for dj in range(-2, 3):
					var key = (qi + di) * 10000 + (qj + dj)
					if key in grid:
						var g = grid[key]
						if q.distance_to(g) < min_radius:
							ok = false
							break
				if not ok:
					break
			if ok:
				active.append(q)
				points.append(q)
				grid[qi * 10000 + qj] = q
				found = true
				break
		if not found:
			active.remove_at(idx)
	return points


static func _compute_sdf_to_water(is_water: Array, grid_size: int) -> Array:
	var dist: Array = []
	for x in range(grid_size):
		dist.append([])
		for y in range(grid_size):
			dist[x].append(999.0 if not is_water[x][y] else 0.0)

	# Multi-pass propagation (cheap SDF approximation)
	for _pass in range(8):
		for x in range(grid_size):
			for y in range(grid_size):
				if is_water[x][y]:
					continue
				var d = dist[x][y]
				for dx in [-1, 0, 1]:
					for dy in [-1, 0, 1]:
						var nx = x + dx
						var ny = y + dy
						if nx >= 0 and nx < grid_size and ny >= 0 and ny < grid_size:
							var nd = dist[nx][ny] + sqrt(dx * dx + dy * dy)
							d = minf(d, nd)
				dist[x][y] = d
	return dist


static func _smooth_heightmap(heightmap: Array, is_water: Array, grid_size: int) -> void:
	for _iter in range(SMOOTH_ITERATIONS):
		var smoothed: Array = []
		for x in range(grid_size):
			smoothed.append([])
			for y in range(grid_size):
				smoothed[x].append(heightmap[x][y])
		for x in range(grid_size):
			for y in range(grid_size):
				if is_water[x][y]:
					continue
				var total = heightmap[x][y]
				var count = 1.0
				for dx in [-1, 0, 1]:
					for dy in [-1, 0, 1]:
						if dx == 0 and dy == 0:
							continue
						var nx = x + dx
						var ny = y + dy
						if nx >= 0 and nx < grid_size and ny >= 0 and ny < grid_size:
							total += heightmap[nx][ny]
							count += 1.0
				var blend = 0.38
				smoothed[x][y] = lerp(heightmap[x][y], total / count, blend)
		for x in range(grid_size):
			for y in range(grid_size):
				heightmap[x][y] = smoothed[x][y]


static func _smoothstep(edge0: float, edge1: float, x: float) -> float:
	var t = clampf((x - edge0) / (edge1 - edge0), 0.0, 1.0)
	return t * t * (3.0 - 2.0 * t)


static func _create_base_fbm(seed_val: int) -> FastNoiseLite:
	var n = FastNoiseLite.new()
	n.seed = seed_val
	n.noise_type = FastNoiseLite.TYPE_SIMPLEX
	n.fractal_type = FastNoiseLite.FRACTAL_FBM
	n.frequency = FBM_FREQUENCY
	n.fractal_octaves = 4
	n.fractal_lacunarity = 2.0
	n.fractal_gain = 0.5
	return n


static func _create_warp_noise(seed_val: int) -> FastNoiseLite:
	var n = FastNoiseLite.new()
	n.seed = seed_val
	n.noise_type = FastNoiseLite.TYPE_SIMPLEX
	n.fractal_type = FastNoiseLite.FRACTAL_FBM
	n.frequency = 0.05
	n.fractal_octaves = 3
	return n


static func _create_ridged_noise(seed_val: int) -> FastNoiseLite:
	var n = FastNoiseLite.new()
	n.seed = seed_val
	n.noise_type = FastNoiseLite.TYPE_SIMPLEX
	n.fractal_type = FastNoiseLite.FRACTAL_RIDGED
	n.frequency = RIDGED_FREQUENCY
	n.fractal_octaves = 3
	n.fractal_lacunarity = 2.0
	n.fractal_gain = 0.5
	return n


static func _create_radius_noise(seed_val: int) -> FastNoiseLite:
	var n = FastNoiseLite.new()
	n.seed = seed_val
	n.noise_type = FastNoiseLite.TYPE_SIMPLEX
	n.frequency = 0.08
	n.fractal_octaves = 1
	return n
