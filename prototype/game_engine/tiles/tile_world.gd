class_name WorldGrid
extends Node
## Tile world (GameEngine): logical grid for terrain.
## Variable grid_size; settlements (one per player) are placed by GameSession.start_new_game on Meadow tiles adjacent to Coast.

signal terrain_generated()

# Variable grid size (set via set_grid_size; from NewGame or load)
var grid_size: int = 32
# Meters per tile (variable for dev; default 32)
var TILE_SIZE: float = 32.0

# 2D array of terrain type IDs
var terrain: Array[Array] = []

# Heightmap for 3D rendering (per-tile base height)
var heightmap: Array[Array] = []

# Noise generators
var elevation_noise: FastNoiseLite
var moisture_noise: FastNoiseLite
var forest_noise: FastNoiseLite
var coastline_noise: FastNoiseLite

# Random seed
var world_seed: int = 0

# Settlements: one tile per player (Meadow adjacent to Coast), set by GameSession after generate_world()
var settlement_tiles: Array[Vector2i] = []
var _human_settlement_index: int = 0


func _ready() -> void:
	if GameSession:
		GameSession.set_tile_world(self)


func set_grid_size(size: int) -> void:
	grid_size = maxi(5, size)
	_initialize_grid()


## Set tile size in meters (e.g. for dev tools). Clamped to 16–64.
func set_tile_size_meters(size: float) -> void:
	TILE_SIZE = clampf(size, 16.0, 64.0)


func _initialize_grid() -> void:
	terrain.clear()
	heightmap.clear()
	var s = grid_size
	for x in range(s):
		terrain.append([])
		heightmap.append([])
		for y in range(s):
			terrain[x].append(Tiles.Meadow.Id)
			heightmap[x].append(5.0)


func _is_langhus_tile(x: int, y: int) -> bool:
	var p = Vector2i(x, y)
	for t in settlement_tiles:
		if t == p:
			return true
	return false


## Grid position of the human player's settlement (Meadow adjacent to Coast). Set by GameSession after generate_world().
func get_start_center_tile() -> Vector2i:
	if _human_settlement_index >= 0 and _human_settlement_index < settlement_tiles.size():
		return settlement_tiles[_human_settlement_index]
	if settlement_tiles.size() > 0:
		return settlement_tiles[0]
	return Vector2i(-1, -1)


## Meadow tiles that have at least one Coast neighbor, sorted by distance to map center (nearest first).
## Used by GameSession to place one settlement per player.
func get_meadow_adjacent_to_coast_candidates() -> Array[Vector2i]:
	var candidates: Array[Vector2i] = []
	var center_x = (grid_size - 1) / 2.0
	var center_y = (grid_size - 1) / 2.0
	var dirs: Array[Vector2i] = []
	dirs.append(Vector2i(0, -1))
	dirs.append(Vector2i(0, 1))
	dirs.append(Vector2i(1, 0))
	dirs.append(Vector2i(-1, 0))
	for x in range(grid_size):
		for y in range(grid_size):
			if terrain[x][y] != Tiles.Meadow.Id:
				continue
			for d in dirs:
				var nx = x + d.x
				var ny = y + d.y
				if _is_valid_pos(Vector2i(nx, ny)) and terrain[nx][ny] == Tiles.Coast.Id:
					candidates.append(Vector2i(x, y))
					break
	candidates.sort_custom(func(a: Vector2i, b: Vector2i) -> bool:
		var da = sqrt((a.x - center_x) * (a.x - center_x) + (a.y - center_y) * (a.y - center_y))
		var db = sqrt((b.x - center_x) * (b.x - center_x) + (b.y - center_y) * (b.y - center_y))
		return da < db
	)
	return candidates


## From sorted candidates (e.g. get_meadow_adjacent_to_coast_candidates), pick up to count positions
## that are at least min_radius tiles apart (Euclidean). Returns only valid candidates (no center fallback).
## Used by GameSession.start_new_game and by tile_world_map_test to show chosen settlements.
func pick_settlement_positions_from_candidates(candidates: Array, count: int, min_radius: float) -> Array[Vector2i]:
	var result: Array[Vector2i] = []
	for c in candidates:
		if result.size() >= count:
			break
		var ok := true
		for p in result:
			var dx: float = c.x - p.x
			var dy: float = c.y - p.y
			if sqrt(dx * dx + dy * dy) < min_radius:
				ok = false
				break
		if ok:
			result.append(c)
	return result


## Set settlement tiles (one per player, same order as GameSession.players). human_index = index of human player.
func set_settlements(positions: Array[Vector2i], human_index: int = 0) -> void:
	settlement_tiles.clear()
	for pos in positions:
		settlement_tiles.append(pos)
	_human_settlement_index = clampi(human_index, 0, maxi(0, settlement_tiles.size() - 1))


## Settlement tile for player at index (same order as GameSession.players). Returns (-1,-1) if out of range.
func get_settlement_tile(player_index: int) -> Vector2i:
	if player_index < 0 or player_index >= settlement_tiles.size():
		return Vector2i(-1, -1)
	return settlement_tiles[player_index]


func generate_world(seed_value: int = 0) -> void:
	if seed_value == 0:
		seed_value = randi()
	world_seed = seed_value
	seed(world_seed)

	_setup_noise()
	_generate_terrain()
	_ensure_ocean_ring()
	_carve_small_inlets()
	_validate_map()
	_calculate_heightmap()
	_smooth_heightmap()

	terrain_generated.emit()
	print("TileWorld: Generated world %dx%d with seed %d" % [grid_size, grid_size, world_seed])


func _setup_noise() -> void:
	elevation_noise = FastNoiseLite.new()
	elevation_noise.seed = world_seed
	elevation_noise.noise_type = FastNoiseLite.TYPE_SIMPLEX
	elevation_noise.frequency = 0.03
	elevation_noise.fractal_octaves = 4

	moisture_noise = FastNoiseLite.new()
	moisture_noise.seed = world_seed + 1
	moisture_noise.noise_type = FastNoiseLite.TYPE_SIMPLEX
	moisture_noise.frequency = 0.04
	moisture_noise.fractal_octaves = 3

	forest_noise = FastNoiseLite.new()
	forest_noise.seed = world_seed + 2
	forest_noise.noise_type = FastNoiseLite.TYPE_SIMPLEX
	forest_noise.frequency = 0.05
	forest_noise.fractal_octaves = 2

	coastline_noise = FastNoiseLite.new()
	coastline_noise.seed = world_seed + 3
	coastline_noise.noise_type = FastNoiseLite.TYPE_SIMPLEX
	coastline_noise.frequency = 0.09
	coastline_noise.fractal_octaves = 2


func _generate_terrain() -> void:
	var center_x = (grid_size - 1) / 2.0
	var center_y = (grid_size - 1) / 2.0
	var max_dist = sqrt(center_x * center_x + center_y * center_y)

	for x in range(grid_size):
		for y in range(grid_size):
			if _is_langhus_tile(x, y):
				continue
			var noise_elevation = elevation_noise.get_noise_2d(x, y)
			var moisture = moisture_noise.get_noise_2d(x, y)
			var forest = forest_noise.get_noise_2d(x, y)
			var dx = x - center_x
			var dy = y - center_y
			var dist = sqrt(dx * dx + dy * dy)
			var normalized_dist = dist / max_dist
			var island_base = 1.0 - (normalized_dist * 1.38)
			var coast_band = 1.0 - abs(normalized_dist - 0.65) * 3.5
			coast_band = clampf(coast_band, 0.0, 1.0)
			var coast_jitter = coastline_noise.get_noise_2d(x * 1.2, y * 1.2) * 0.38 * coast_band
			var elevation = island_base * 0.95 + (noise_elevation * 0.45) - 0.1 + coast_jitter
			terrain[x][y] = _determine_terrain_type(elevation, moisture, forest)


func _ensure_ocean_ring() -> void:
	var margin = 1
	for x in range(grid_size):
		for y in range(grid_size):
			var at_edge = x < margin or x >= grid_size - margin or y < margin or y >= grid_size - margin
			if at_edge:
				terrain[x][y] = Tiles.DeepSea.Id


func _determine_terrain_type(elevation: float, moisture: float, forest: float) -> String:
	if elevation < -0.1:
		return Tiles.DeepSea.Id
	elif elevation < 0.05:
		return Tiles.Coast.Id
	elif elevation < 0.1:
		return Tiles.Coast.Id
	elif elevation < 0.2:
		if moisture > 0.5:
			return Tiles.Bog.Id
		elif forest > -0.3:
			return Tiles.SoftWoodForest.Id
		else:
			return Tiles.Meadow.Id
	elif elevation < 0.35:
		if moisture > 0.4:
			return Tiles.Bog.Id
		elif forest > 0.2:
			return Tiles.HardWoodForest.Id
		elif forest > -0.4:
			return Tiles.SoftWoodForest.Id
		else:
			return Tiles.Meadow.Id
	elif elevation < 0.55:
		if forest > 0.0:
			return Tiles.SoftWoodForest.Id
		elif forest > -0.5:
			return Tiles.SoftWoodForest.Id
		elif moisture < -0.3:
			return Tiles.Meadow.Id
		else:
			return Tiles.Meadow.Id
	elif elevation < 0.75:
		if forest > -0.3:
			return Tiles.SoftWoodForest.Id
		else:
			return Tiles.Meadow.Id
	elif elevation < 0.95:
		if forest > -0.2:
			return Tiles.SoftWoodForest.Id
		elif moisture > 0.3:
			return Tiles.Bog.Id
		else:
			return Tiles.Meadow.Id
	else:
		return Tiles.Mountain.Id


func _carve_fjords() -> void:
	var num_fjords = randi_range(5, 8)
	for i in range(num_fjords):
		var start = _find_coast_tile()
		if start == Vector2i(-1, -1):
			continue
		var direction = _get_inland_direction(start)
		var length = randi_range(10, 18)
		_carve_fjord_path(start, direction, length, 2)


func _find_coast_tile() -> Vector2i:
	var coast_tiles: Array[Vector2i] = []
	var m = margin_for_coast()
	for x in range(m, grid_size - m):
		for y in range(m, grid_size - m):
			if terrain[x][y] == Tiles.Coast.Id:
				coast_tiles.append(Vector2i(x, y))
	if coast_tiles.is_empty():
		return Vector2i(-1, -1)
	return coast_tiles[randi() % coast_tiles.size()]


func margin_for_coast() -> int:
	return 3


func _get_inland_direction(pos: Vector2i) -> Vector2i:
	var directions = [
		Vector2i(0, -1), Vector2i(0, 1), Vector2i(1, 0), Vector2i(-1, 0),
		Vector2i(1, -1), Vector2i(-1, -1), Vector2i(1, 1), Vector2i(-1, 1)
	]
	var best_dir = directions[0]
	var best_score = 0
	for dir in directions:
		var score = 0
		for i in range(1, 10):
			var check = pos + dir * i
			if _is_valid_pos(check) and not _is_water(check):
				score += 1
		if score > best_score:
			best_score = score
			best_dir = dir
	return best_dir


func _carve_fjord_path(start: Vector2i, direction: Vector2i, length: int, width: int) -> void:
	var pos = start
	var perp = Vector2i(-direction.y, direction.x)
	for i in range(length):
		if randf() < 0.28:
			pos.x += randi() % 3 - 1
		pos += direction
		if not _is_valid_pos(pos):
			break
		if terrain[pos.x][pos.y] == Tiles.Mountain.Id:
			break
		if _is_langhus_tile(pos.x, pos.y):
			continue
		for w in range(-(width - 1), width):
			var t = pos + perp * w
			if _is_valid_pos(t) and not _is_langhus_tile(t.x, t.y) and terrain[t.x][t.y] != Tiles.Mountain.Id:
				terrain[t.x][t.y] = Tiles.Coast.Id


func _carve_small_inlets() -> void:
	var num_inlets = randi_range(9, 14)
	var used_starts: Dictionary = {}
	for i in range(num_inlets):
		var start = _find_coast_tile()
		if start == Vector2i(-1, -1):
			break
		var key = start.x * grid_size + start.y
		if key in used_starts:
			continue
		used_starts[key] = true
		var direction = _get_inland_direction(start)
		var pos = start
		var last_tip: Vector2i = Vector2i(-1, -1)
		for step in range(randi_range(4, 7)):
			pos += direction
			if not _is_valid_pos(pos) or terrain[pos.x][pos.y] == Tiles.Mountain.Id:
				break
			if terrain[pos.x][pos.y] in [Tiles.DeepSea.Id, Tiles.Coast.Id]:
				continue
			if _is_langhus_tile(pos.x, pos.y):
				continue
			terrain[pos.x][pos.y] = Tiles.Coast.Id
			last_tip = pos
			# Set 2 more water tiles in a line: either horizontal or vertical
			var offsets: Array[Vector2i] = []
			if randf() < 0.5:
				offsets.append(Vector2i(-1, 0))
				offsets.append(Vector2i(1, 0))
			else:
				offsets.append(Vector2i(0, -1))
				offsets.append(Vector2i(0, 1))
			for off in offsets:
				var t = pos + off
				if _is_valid_pos(t) and terrain[t.x][t.y] != Tiles.Mountain.Id and not _is_langhus_tile(t.x, t.y):
					terrain[t.x][t.y] = Tiles.Coast.Id
		# Set Meadow around the tip of the inlet where there is no water
		if last_tip != Vector2i(-1, -1):
			var around: Array[Vector2i] = [
				Vector2i(-1, -1), Vector2i(0, -1), Vector2i(1, -1),
				Vector2i(-1, 0),           Vector2i(1, 0),
				Vector2i(-1, 1),  Vector2i(0, 1),  Vector2i(1, 1)
			]
			for a in around:
				var n = last_tip + a
				if _is_valid_pos(n) and terrain[n.x][n.y] != Tiles.Mountain.Id and not _is_langhus_tile(n.x, n.y):
					if terrain[n.x][n.y] not in [Tiles.DeepSea.Id, Tiles.Coast.Id]:
						terrain[n.x][n.y] = Tiles.Meadow.Id


## Ensure at least one water path (deep_sea/coast) from map edge to the start area, connecting to its fixed shore tiles.
## Uses boundary tiles adjacent to shore (bottom row) tiles in the 5x5 so the fjord meets the land.
func _ensure_fjord_to_start_area() -> void:
	var boundary = _get_start_area_beach_adjacent_boundary_tiles()
	if boundary.is_empty():
		boundary = _get_start_area_boundary_tiles()
	for pos in boundary:
		if terrain[pos.x][pos.y] in [Tiles.DeepSea.Id, Tiles.Coast.Id]:
			return  # Already have water adjacent to start area
	var ocean = _get_ocean_edge_tiles()
	if ocean.is_empty():
		return
	# Pick boundary tile closest to map edge (shortest BFS to ocean)
	var best_boundary = boundary[0]
	var best_dist = grid_size * 2
	for b in boundary:
		var candidate_path = _find_path_to_water(b, ocean)
		if candidate_path.is_empty():
			continue
		if candidate_path.size() < best_dist:
			best_dist = candidate_path.size()
			best_boundary = b
	var path = _find_path_to_water(best_boundary, ocean)
	if path.is_empty():
		push_warning("TileWorld: Could not find path from start area to ocean")
		return
	var dirs = [Vector2i(0, -1), Vector2i(0, 1), Vector2i(1, 0), Vector2i(-1, 0)]
	for pos in path:
		if _is_langhus_tile(pos.x, pos.y):
			continue
		if terrain[pos.x][pos.y] == Tiles.Mountain.Id:
			continue
		terrain[pos.x][pos.y] = Tiles.Coast.Id
		# Widen path by one tile each side for more ship space
		for d in dirs:
			var t = pos + d
			if _is_valid_pos(t) and not _is_langhus_tile(t.x, t.y) and terrain[t.x][t.y] != Tiles.Mountain.Id:
				terrain[t.x][t.y] = Tiles.Coast.Id
	print("TileWorld: Carved guaranteed fjord to start area (%d tiles)" % path.size())


## Tiles adjacent to the human settlement. Fjord will connect to one of these if not already water.
func _get_start_area_beach_adjacent_boundary_tiles() -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	var center = get_start_center_tile()
	if center.x < 0:
		return out
	var dirs: Array[Vector2i] = []
	dirs.append(Vector2i(0, -1))
	dirs.append(Vector2i(0, 1))
	dirs.append(Vector2i(1, 0))
	dirs.append(Vector2i(-1, 0))
	for d in dirs:
		var t = center + d
		if _is_valid_pos(t):
			out.append(t)
	return out


static func _add_boundary_tile(pos: Vector2i, seen: Dictionary, out: Array) -> void:
	var key = pos.x * 1000 + pos.y
	if key in seen:
		return
	seen[key] = true
	out.append(pos)


## Tiles adjacent to the Langhus (same as beach-adjacent when start is single tile).
func _get_start_area_boundary_tiles() -> Array[Vector2i]:
	return _get_start_area_beach_adjacent_boundary_tiles()


func _get_ocean_edge_tiles() -> Array[Vector2i]:
	var m = margin_for_coast()
	var out: Array[Vector2i] = []
	for x in range(grid_size):
		for y in range(grid_size):
			var at_edge = x < m or x >= grid_size - m or y < m or y >= grid_size - m
			if at_edge and terrain[x][y] in [Tiles.DeepSea.Id, Tiles.Coast.Id]:
				out.append(Vector2i(x, y))
	return out


## BFS from start to any tile in water_tiles; avoid mountain and 5x5 interior. Returns path (including start, excluding water_tiles).
func _find_path_to_water(from: Vector2i, water_tiles: Array) -> Array:
	if terrain[from.x][from.y] in [Tiles.DeepSea.Id, Tiles.Coast.Id]:
		return [from]
	var queue: Array = [[from]]
	var seen: Dictionary = {}
	seen[from.x * grid_size + from.y] = true
	var dirs = [Vector2i(0, -1), Vector2i(0, 1), Vector2i(1, 0), Vector2i(-1, 0)]
	while queue.size() > 0:
		var path: Array = queue.pop_front()
		var pos: Vector2i = path[-1]
		for d in dirs:
			var n = pos + d
			if not _is_valid_pos(n):
				continue
			var key = n.x * grid_size + n.y
			if key in seen:
				continue
			if terrain[n.x][n.y] == Tiles.Mountain.Id:
				continue
			if _is_langhus_tile(n.x, n.y):
				continue
			seen[key] = true
			var new_path: Array = path.duplicate()
			new_path.append(n)
			if terrain[n.x][n.y] in [Tiles.DeepSea.Id, Tiles.Coast.Id]:
				return new_path
			queue.append(new_path)
	return []


func _validate_map() -> bool:
	var counts: Dictionary = {}
	for x in range(grid_size):
		for y in range(grid_size):
			var t = terrain[x][y]
			counts[t] = counts.get(t, 0) + 1
	var valid = true
	var requirements = {Tiles.HardWoodForest.Id: 3, Tiles.SoftWoodForest.Id: 3, Tiles.Bog.Id: 2, Tiles.Meadow.Id: 2}
	for terrain_type in requirements:
		if counts.get(terrain_type, 0) < requirements[terrain_type]:
			push_warning("TileWorld: Not enough %s tiles" % terrain_type)
			valid = false
	print("TileWorld: Terrain distribution: %s" % str(counts))
	return valid


func _calculate_heightmap() -> void:
	for x in range(grid_size):
		for y in range(grid_size):
			var terrain_type = terrain[x][y]
			var tile_type = Tiles.get_by_id(terrain_type)
			var height_range = Vector2(tile_type.HeightMin, tile_type.HeightMax) if tile_type else Vector2(0, 10)
			var t = (elevation_noise.get_noise_2d(x * 2, y * 2) + 1.0) / 2.0
			if terrain_type == Tiles.Mountain.Id:
				var t2 = (elevation_noise.get_noise_2d(x * 4.0 + 100, y * 4.0) + 1.0) / 2.0
				t = (t + t2) / 2.0
			heightmap[x][y] = lerp(height_range.x, height_range.y, t)


func _smooth_heightmap() -> void:
	var smoothed: Array[Array] = []
	for x in range(grid_size):
		smoothed.append([])
		for y in range(grid_size):
			smoothed[x].append(heightmap[x][y])
	for x in range(grid_size):
		for y in range(grid_size):
			var current_height = heightmap[x][y]
			var current_terrain = terrain[x][y]
			if current_terrain in [Tiles.DeepSea.Id, Tiles.Coast.Id]:
				smoothed[x][y] = current_height
				continue
			var total = current_height
			var count = 1
			var max_neighbor_diff: float = 0.0
			for dx in [-1, 0, 1]:
				for dy in [-1, 0, 1]:
					if dx == 0 and dy == 0:
						continue
					var nx = x + dx
					var ny = y + dy
					if nx >= 0 and nx < grid_size and ny >= 0 and ny < grid_size:
						var neighbor_height = heightmap[nx][ny]
						var neighbor_terrain = terrain[nx][ny]
						if neighbor_terrain in [Tiles.DeepSea.Id, Tiles.Coast.Id]:
							continue
						total += neighbor_height
						count += 1
						max_neighbor_diff = max(max_neighbor_diff, abs(current_height - neighbor_height))
			var avg_height = total / count
			var blend_factor = 0.0
			if current_terrain in [Tiles.Mountain.Id, "hills"]:
				blend_factor = 0.35
			elif max_neighbor_diff > 80:
				blend_factor = 0.15
			elif max_neighbor_diff > 120:
				blend_factor = 0.25
			smoothed[x][y] = lerp(current_height, avg_height, blend_factor)
	for x in range(grid_size):
		for y in range(grid_size):
			heightmap[x][y] = smoothed[x][y]


func _is_valid_pos(pos: Vector2i) -> bool:
	return pos.x >= 0 and pos.x < grid_size and pos.y >= 0 and pos.y < grid_size


func _is_water(pos: Vector2i) -> bool:
	if not _is_valid_pos(pos):
		return false
	return terrain[pos.x][pos.y] in [Tiles.DeepSea.Id, Tiles.Coast.Id]


func get_terrain_at(pos: Vector2i) -> String:
	if not _is_valid_pos(pos):
		return ""
	return terrain[pos.x][pos.y]


func set_terrain_at(pos: Vector2i, terrain_type: String) -> void:
	if _is_valid_pos(pos):
		terrain[pos.x][pos.y] = terrain_type


func get_height_at(pos: Vector2i) -> float:
	if not _is_valid_pos(pos):
		return 0.0
	return heightmap[pos.x][pos.y]


func set_height_at(pos: Vector2i, height: float) -> void:
	if _is_valid_pos(pos):
		heightmap[pos.x][pos.y] = height


## Returns a random deep_sea tile at the map edge (for spawning AI ships).
## Pass exclude to avoid tiles already occupied by another ship.
func get_random_edge_deep_sea_tile(exclude: Array = []) -> Vector2i:
	var candidates: Array[Vector2i] = []
	for x in range(grid_size):
		for y in range(grid_size):
			var at_edge = x == 0 or x == grid_size - 1 or y == 0 or y == grid_size - 1
			if at_edge and terrain[x][y] == Tiles.DeepSea.Id:
				var p = Vector2i(x, y)
				if p not in exclude:
					candidates.append(p)
	if candidates.is_empty():
		return Vector2i(-1, -1)
	return candidates[randi() % candidates.size()]


## Returns the water tile (deep_sea or coast) on the map edge that is closest to from_pos.
## Used when a ship is sent to leave the map; pick the edge tile in the direction of travel.
func get_nearest_edge_water_tile(from_pos: Vector2i) -> Vector2i:
	var candidates: Array[Vector2i] = []
	for x in range(grid_size):
		for y in range(grid_size):
			var at_edge = x == 0 or x == grid_size - 1 or y == 0 or y == grid_size - 1
			if at_edge and terrain[x][y] in [Tiles.DeepSea.Id, Tiles.Coast.Id]:
				candidates.append(Vector2i(x, y))
	if candidates.is_empty():
		return Vector2i(-1, -1)
	var best: Vector2i = candidates[0]
	var best_dist_sq: float = Vector2(from_pos.x - best.x, from_pos.y - best.y).length_squared()
	for i in range(1, candidates.size()):
		var c: Vector2i = candidates[i]
		var d: float = Vector2(from_pos.x - c.x, from_pos.y - c.y).length_squared()
		if d < best_dist_sq:
			best_dist_sq = d
			best = c
	return best


## Number of adjacent tiles (4-neighbour) that are land (not deep_sea or coast). Used so ships avoid stopping next to shore.
func count_adjacent_land_tiles(pos: Vector2i) -> int:
	var count := 0
	var dirs = [Vector2i(0, -1), Vector2i(0, 1), Vector2i(1, 0), Vector2i(-1, 0)]
	for d in dirs:
		var n = pos + d
		if _is_valid_pos(n) and not _is_water(n):
			count += 1
	return count


## Returns adjacent tiles that are navigable water (deep_sea or coast).
func get_adjacent_water_tiles(pos: Vector2i) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	var dirs = [Vector2i(0, -1), Vector2i(0, 1), Vector2i(1, 0), Vector2i(-1, 0)]
	for d in dirs:
		var n = pos + d
		if _is_valid_pos(n) and terrain[n.x][n.y] in [Tiles.DeepSea.Id, Tiles.Coast.Id]:
			out.append(n)
	return out


## Returns water tiles within a radius range, sorted by distance (closest first).
## exclude: Array of Vector2i positions to exclude from results.
func get_water_tiles_in_radius(pos: Vector2i, min_radius: float, max_radius: float, exclude: Array = []) -> Array[Vector2i]:
	var candidates: Array[Dictionary] = []  # {pos: Vector2i, distance: float}
	
	# Iterate through all tiles within max_radius
	var max_radius_int = int(ceil(max_radius))
	for dx in range(-max_radius_int, max_radius_int + 1):
		for dy in range(-max_radius_int, max_radius_int + 1):
			var tile_pos = Vector2i(pos.x + dx, pos.y + dy)
			
			# Check if valid position
			if not _is_valid_pos(tile_pos):
				continue
			
			# Check if water
			if not _is_water(tile_pos):
				continue
			
			# Check if excluded
			if tile_pos in exclude:
				continue
			
			# Calculate distance
			var distance = sqrt(float(dx * dx + dy * dy))
			
			# Check if within radius range
			if distance >= min_radius and distance <= max_radius:
				candidates.append({"pos": tile_pos, "distance": distance})
	
	# Sort by distance (closest first)
	candidates.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return a.distance < b.distance
	)
	
	# Extract positions
	var result: Array[Vector2i] = []
	for candidate in candidates:
		result.append(candidate.pos)
	
	return result


## Checks if a straight-line path from start to end is clear (all water tiles).
## Uses line-of-sight algorithm to check each tile along the path.
func is_path_clear(start: Vector2i, end: Vector2i) -> bool:
	if start == end:
		return _is_water(start)
	
	# Use Bresenham-like line algorithm to check each tile
	var dx = abs(end.x - start.x)
	var dy = abs(end.y - start.y)
	var sx = 1 if start.x < end.x else -1
	var sy = 1 if start.y < end.y else -1
	var err = dx - dy
	
	var x = start.x
	var y = start.y
	
	while true:
		# Check current tile
		var current_pos = Vector2i(x, y)
		if not _is_water(current_pos):
			return false
		
		# Check if we've reached the end
		if x == end.x and y == end.y:
			break
		
		# Bresenham step
		var e2 = 2 * err
		if e2 > -dy:
			err -= dy
			x += sx
		if e2 < dx:
			err += dx
			y += sy
	
	return true
