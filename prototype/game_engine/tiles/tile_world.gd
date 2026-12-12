class_name WorldGrid
extends Node
## Tile world (GameEngine): logical grid for terrain.
## Variable grid_size; settlements (one per player) are placed on a coastal 3x3 with the boathouse side toward open sea.

@warning_ignore("unused_signal")
signal terrain_generated()

## Default grid size (single source of truth). Set once by GameSession at new game or from save.
const DEFAULT_GRID_SIZE: int = 60

# Variable grid size (set via set_grid_size; from GameSession or load)
var grid_size: int = DEFAULT_GRID_SIZE
# Meters per tile (variable for dev; default 32)
var TILE_SIZE: float = 32.0

# Terrain from height (sjø nivå = 0). Heightmap from HeightmapGenerator.
const DEEP_SEA_HEIGHT_THRESHOLD: float = -50.0
var _heightmap_config: Dictionary = {}
## Only heights above this count as Coast (shallow water); below this is DeepSea.
const COAST_HEIGHT_MAX: float = -15.0
## Steep slope (m per tile): good drainage → Rocks. Relative, not absolute height.
const ROCKS_SLOPE_THRESHOLD_M: float = 14.0
## Peak curvature: avg_neighbor - center < this = peak (drains all sides) → Rocks.
const ROCKS_CURVATURE_THRESHOLD: float = -6.0

## Moisture from slope and curvature. Flat + valley = high moisture; steep or peak = low.
const MOISTURE_SLOPE_SCALE_M: float = 20.0
## Curvature scale: avg_neighbor - center. Positive = valley (water collects), negative = peak (drains).
const MOISTURE_CURVATURE_SCALE_M: float = 12.0

## Bog (myr): only in valleys where water collects. Curvature = avg_neighbor - center; positive = valley.
const BOG_CURVATURE_MIN_M: float = 5.0
## Bog: max slope (flat valleys only).
const BOG_SLOPE_MAX_M: float = 4.0
## Bog: height threshold for growing from local minima (strict = true valleys only).
const BOG_DEPRESSION_GROWTH_M: float = 2.0
## Min tiles in a valley to qualify as bog.
const BOG_MIN_TILES: int = 6

## The eight tiles around a settlement, clockwise from north. Same order as SettlementWorkView.RING_TILES,
## so the boathouse ring index means the same tile in the world.
const SETTLEMENT_RING: Array[Vector2i] = [Vector2i(0, -1), Vector2i(1, -1), Vector2i(1, 0), Vector2i(1, 1),
	Vector2i(0, 1), Vector2i(-1, 1), Vector2i(-1, 0), Vector2i(-1, -1)]
## A 3x3 steeper than this is not terraced into a farm.
const SETTLEMENT_MAX_RISE: float = 16.0
## Shores steeper than this are cliffs and are not eased into a landing. Between the two, the gentlest
## shortfall is lowered so the map has enough places. See _ease_coastal_shelves.
const SHELF_MAX_RISE: float = 48.0
## The farm sits this far above sea level (WaveModel.WATER_LEVEL). Must clear the default ocean crest
## WaveModel.SURFACE_OFFSET + WaveModel.height ≈ -0.3 + 1.5 = 1.2, with margin for mesh smoothing
## toward the beach and residual surface noise so the yard stays dry (#168 / #165). Still low enough
## that a boathouse wall can step down to the foreshore without floating.
const SETTLEMENT_TERRACE: float = 2.0
## Water tiles this far below sea level form the beach in front of the boathouse.
const SETTLEMENT_BEACH_DEPTH: float = 0.25
## How many tiles out from the farm center the beach is raised. Two water rings keep mesh
## smoothing from pulling the terrace down into deep water.
const SETTLEMENT_BEACH_REACH: int = 3
## Land set to one height: the 3x3 yard only. The ring outside it is left alone, so a neighbor
## at MIN_SEPARATION is not rewritten. See SettlementSite.MIN_SEPARATION.
const SETTLEMENT_TERRACE_REACH: int = 1

# 2D array of terrain type IDs
var terrain: Array[Array] = []

# Heightmap for 3D rendering (per-tile base height)
var heightmap: Array[Array] = []

# Random seed
var world_seed: int = 0

# Settlements: one coastal 3x3 per player, placed by generate_world().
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


## Sea level offset used for terrain generation. Use same value for display to avoid mismatch.
func get_sea_level_offset() -> float:
	return _heightmap_config.get("sea_level_offset", 0.0)


## Grid position of the human player's settlement tile. Set by GameSession via set_settlement_tiles().
func get_human_settlement_tile() -> Vector2i:
	var idx := _human_settlement_index
	if idx < 0 or idx >= settlement_tiles.size():
		idx = 0
	if idx < 0 or idx >= settlement_tiles.size():
		return Vector2i(-1, -1)
	var tile: Vector2i = settlement_tiles[idx]
	if tile.x < 0 or tile.y < 0:
		return Vector2i(-1, -1)
	return tile


## Any non-water tile within 2 tiles of any water tile (Coast or DeepSea), sorted nearest map center first.
## Replaces the old meadow-only version; accepts all land tile types so settlements can be placed anywhere near the sea.
func get_meadow_adjacent_to_coast_candidates() -> Array[Vector2i]:
	return get_land_near_coast_candidates()


## Any non-water tile within 2 tiles of any water tile (Coast or DeepSea), sorted nearest map center first.
## Used by GameSession to place one settlement per player.
func get_land_near_coast_candidates() -> Array[Vector2i]:
	var candidates: Array[Vector2i] = []
	var center_x := (grid_size - 1) / 2.0
	var center_y := (grid_size - 1) / 2.0
	var dirs: Array[Vector2i] = [Vector2i(0, -1), Vector2i(0, 1), Vector2i(1, 0), Vector2i(-1, 0)]

	for x in range(grid_size):
		for y in range(grid_size):
			if _is_water(Vector2i(x, y)):
				continue
			var found := false
			# Check within Manhattan distance 2 for any water tile
			for d1 in dirs:
				if found:
					break
				var n1 := Vector2i(x + d1.x, y + d1.y)
				if not _is_valid_pos(n1):
					continue
				if _is_water(n1):
					found = true
					break
				for d2 in dirs:
					var n2 := Vector2i(n1.x + d2.x, n1.y + d2.y)
					if _is_valid_pos(n2) and _is_water(n2):
						found = true
						break
			if found:
				candidates.append(Vector2i(x, y))

	candidates.sort_custom(func(a: Vector2i, b: Vector2i) -> bool:
		var da := sqrt((a.x - center_x) * (a.x - center_x) + (a.y - center_y) * (a.y - center_y))
		var db := sqrt((b.x - center_x) * (b.x - center_x) + (b.y - center_y) * (b.y - center_y))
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


## Add a settlement at pos (for heightmap dev tool click-to-place). Flattens 3x3 to langhus base.
## Returns true if added. Fails if water, invalid, or overlaps existing settlement.
func add_settlement_at(pos: Vector2i) -> bool:
	if not _is_valid_pos(pos) or _is_water(pos):
		return false
	for s in settlement_tiles:
		if s.x < 0 or s.y < 0:
			continue
		if abs(pos.x - s.x) <= 1 and abs(pos.y - s.y) <= 1:
			return false  # Overlaps existing
	settlement_tiles.append(pos)
	_flatten_to_settlement(pos)
	return true


## Remove settlement at pos. Restores terrain to Meadow (heightmap dev tool).
func remove_settlement_at(pos: Vector2i) -> bool:
	var idx := settlement_tiles.find(pos)
	if idx < 0:
		return false
	settlement_tiles.remove_at(idx)
	for dx in range(-1, 2):
		for dy in range(-1, 2):
			var p := Vector2i(pos.x + dx, pos.y + dy)
			if _is_valid_pos(p) and not _is_water(p):
				terrain[p.x][p.y] = Tiles.Meadow.Id
	return true


## Set human settlement index. Settlements are already placed by generate_world. human_index=-1 = all AI.
func set_settlements(_positions: Array[Vector2i], human_index: int = 0) -> void:
	# Positions ignored; settlements placed in generate_world. Only human_index matters.
	if human_index < 0:
		_human_settlement_index = -1
	else:
		_human_settlement_index = clampi(human_index, 0, maxi(0, settlement_tiles.size() - 1))


## Flatten the 3x3 to a low terrace and raise the water in front of it to a beach, so the boathouse
## gable meets shallow water instead of a cliff. Land just outside the farm is terraced too, so
## idle families have dry, gentle ground beyond the yard. Meadow ring, Farmland center.
func _flatten_to_settlement(center: Vector2i) -> void:
	var sea_level := get_sea_level_offset()
	var flat := sea_level + SETTLEMENT_TERRACE
	for dx in range(-SETTLEMENT_TERRACE_REACH, SETTLEMENT_TERRACE_REACH + 1):
		for dy in range(-SETTLEMENT_TERRACE_REACH, SETTLEMENT_TERRACE_REACH + 1):
			var p := center + Vector2i(dx, dy)
			if not _is_valid_pos(p) or _is_water(p):
				continue
			heightmap[p.x][p.y] = flat
			var inside := maxi(absi(dx), absi(dy)) <= 1
			if not inside:
				continue
			if dx == 0 and dy == 0:
				terrain[p.x][p.y] = Tiles.Farmland.Id
			else:
				terrain[p.x][p.y] = Tiles.Meadow.Id
	var beach := sea_level - SETTLEMENT_BEACH_DEPTH
	for dx in range(-SETTLEMENT_BEACH_REACH, SETTLEMENT_BEACH_REACH + 1):
		for dy in range(-SETTLEMENT_BEACH_REACH, SETTLEMENT_BEACH_REACH + 1):
			if maxi(absi(dx), absi(dy)) <= 1:
				continue
			var p := center + Vector2i(dx, dy)
			if not _is_valid_pos(p) or not _is_water(p):
				continue
			if heightmap[p.x][p.y] < beach:
				heightmap[p.x][p.y] = beach
				terrain[p.x][p.y] = Tiles.Coast.Id


## Ring index whose next tile outward is open sea, or -1. Several sides: the one with the most water
## beside it, then the lowest index. Recomputed from the terrain, so it is not stored in the save.
func sea_ring_index(center: Vector2i) -> int:
	_ensure_sea_reach()
	var best := -1
	var best_water := -1
	for k in SETTLEMENT_RING.size():
		var n := _open_sea_beside(center, SETTLEMENT_RING[k])
		if n > best_water:
			best = k
			best_water = n
	return best if best_water > 0 else -1


## Open-sea tiles touching this ring tile from outside the 3x3. A one-tile cove counts; a pond does not.
func _open_sea_beside(center: Vector2i, offset: Vector2i) -> int:
	var ring := center + offset
	var n := 0
	for dx in range(-1, 2):
		for dy in range(-1, 2):
			if dx == 0 and dy == 0:
				continue
			var p := ring + Vector2i(dx, dy)
			if maxi(absi(p.x - center.x), absi(p.y - center.y)) <= 1:
				continue
			if _sea_reach.get(p, false):
				n += 1
	return n


var _sea_reach: Dictionary = {}


func _ensure_sea_reach() -> void:
	if not _sea_reach.is_empty():
		return
	var dirs: Array[Vector2i] = [Vector2i(0, -1), Vector2i(0, 1), Vector2i(1, 0), Vector2i(-1, 0)]
	var queue: Array[Vector2i] = []
	for x in range(grid_size):
		for y in range(grid_size):
			var edge := x == 0 or y == 0 or x == grid_size - 1 or y == grid_size - 1
			var p := Vector2i(x, y)
			if edge and _is_water(p):
				_sea_reach[p] = true
				queue.append(p)
	while not queue.is_empty():
		var cur: Vector2i = queue.pop_front()
		for d in dirs:
			var n := cur + d
			if _is_water(n) and not _sea_reach.get(n, false):
				_sea_reach[n] = true
				queue.append(n)
	if _sea_reach.is_empty():
		_sea_reach[Vector2i(-1, -1)] = false


## Settlement tile for player at index (same order as GameSession.players).
## (-1, -1) while that player is still at sea, and when the index is out of range. Indices do not shift.
func get_settlement_tile(player_index: int) -> Vector2i:
	if player_index < 0 or player_index >= settlement_tiles.size():
		return Vector2i(-1, -1)
	return settlement_tiles[player_index]


## True if pos is within any settlement's 3x3 area (langhus + meadow ring). Use to exclude foliage/buildings.
func is_tile_in_settlement(pos: Vector2i) -> bool:
	for center in settlement_tiles:
		if center.x < 0 or center.y < 0:
			continue
		if abs(pos.x - center.x) <= 1 and abs(pos.y - center.y) <= 1:
			return true
	return false


## Returns the index of the settlement whose water radius (1–5 tiles) contains `pos`.
## Returns -1 if no settlement is near. Used to determine which player a ship is visiting.
func get_settlement_player_at_tile(pos: Vector2i, search_radius: float = 5.0) -> int:
	for i in settlement_tiles.size():
		if settlement_tiles[i].x < 0 or settlement_tiles[i].y < 0:
			continue
		var water := get_water_tiles_in_radius(settlement_tiles[i], 0.0, search_radius, [])
		if pos in water:
			return i
	return -1


## Water tiles near a player's settlement, sorted by distance (closest first).
## Convenience wrapper around get_water_tiles_in_radius for settlement-based ship routing.
func get_water_tiles_near_settlement(player_index: int, min_r: float, max_r: float, exclude: Array = []) -> Array[Vector2i]:
	var settlement := get_settlement_tile(player_index)
	if settlement.x < 0:
		return []
	return get_water_tiles_in_radius(settlement, min_r, max_r, exclude)


## heightmap_config: optional dict. player_count: settlements to place (fail-safe: always at least 1).
func generate_world(seed_value: int = 0, heightmap_config: Dictionary = {}, player_count: int = 1) -> void:
	if seed_value == 0:
		seed_value = randi()
	world_seed = seed_value
	seed(world_seed)

	_heightmap_config = heightmap_config
	var raw = HeightmapGenerator.generate_heightmap(grid_size, world_seed, heightmap_config)
	for x in range(grid_size):
		for y in range(grid_size):
			heightmap[x][y] = raw[x][y]
	_sea_reach.clear()
	_generate_terrain()
	var bog_tiles: Array[Vector2i] = _find_depressions_above_sea()
	_apply_bogs(bog_tiles)
	_apply_rocks()
	_validate_map()
	_ease_coastal_shelves(maxi(1, player_count))
	_reserve_settlement_slots(maxi(1, player_count))


## Regenerate terrain types from current heightmap with new config (e.g. sea_level_offset).
## Preserves settlements. Call when water level changes in dev tool.
func regenerate_terrain_from_heightmap(config: Dictionary = {}) -> void:
	_heightmap_config.merge(config)
	_sea_reach.clear()
	_generate_terrain()
	var bog_tiles: Array[Vector2i] = _find_depressions_above_sea()
	_apply_bogs(bog_tiles)
	_apply_rocks()
	for pos in settlement_tiles:
		if pos.x < 0 or pos.y < 0:
			continue
		_flatten_to_settlement(pos)
	_validate_map()


## Build terrain from pre-computed heightmap (e.g. from image). heightmap_data[x][y] in metres.
## config: optional { sea_level_offset: float } - shifts water/land boundary (0 = default).
## Used by heightmap_image_test dev tool.
func build_from_heightmap(heightmap_data: Array, config: Dictionary = {}) -> void:
	world_seed = randi()
	seed(world_seed)
	_heightmap_config = {
		"sea_level_offset": config.get("sea_level_offset", 0.0),
		"skip_settlements": config.get("skip_settlements", false)
	}
	for x in range(grid_size):
		for y in range(grid_size):
			if x < heightmap_data.size() and y < heightmap_data[x].size():
				heightmap[x][y] = float(heightmap_data[x][y])
	_generate_terrain()
	var bog_tiles: Array[Vector2i] = _find_depressions_above_sea()
	_apply_bogs(bog_tiles)
	_apply_rocks()
	_validate_map()
	if not config.get("skip_settlements", false):
		var player_count := maxi(1, (grid_size / 10) - 1)
		_place_settlements(player_count)
	print("TileWorld: Built from heightmap %dx%d, seed %d, %d settlements" % [grid_size, grid_size, world_seed, settlement_tiles.size()])


## Max absolute height difference to 4 neighbors (meters). Steep = water runs off.
func _get_tile_slope(px: int, py: int) -> float:
	var h: float = heightmap[px][py]
	var max_diff: float = 0.0
	for d in [Vector2i(0, -1), Vector2i(0, 1), Vector2i(1, 0), Vector2i(-1, 0)]:
		var nx: int = px + d.x
		var ny: int = py + d.y
		if nx >= 0 and nx < grid_size and ny >= 0 and ny < grid_size:
			var diff := absf(h - heightmap[nx][ny])
			max_diff = maxf(max_diff, diff)
	return max_diff


## Avg neighbor height minus center. Positive = valley (water collects), negative = peak (all sides drain).
func _get_curvature(px: int, py: int) -> float:
	var h: float = heightmap[px][py]
	var sum: float = 0.0
	var n_count: int = 0
	for d in [Vector2i(0, -1), Vector2i(0, 1), Vector2i(1, 0), Vector2i(-1, 0)]:
		var nx: int = px + d.x
		var ny: int = py + d.y
		if nx >= 0 and nx < grid_size and ny >= 0 and ny < grid_size:
			sum += heightmap[nx][ny]
			n_count += 1
	if n_count == 0:
		return 0.0
	return (sum / float(n_count)) - h


## Moisture from slope and curvature. Valleys (water collects) = fertile; peaks (drains) = dry.
func _get_moisture_from_slope(slope: float, curvature: float = 0.0) -> float:
	var from_slope := clampf(1.0 - slope / MOISTURE_SLOPE_SCALE_M, 0.0, 1.0)
	var from_curvature := clampf(1.0 + curvature / MOISTURE_CURVATURE_SCALE_M, 0.3, 1.5)
	return clampf(from_slope * from_curvature, 0.0, 1.0)


## Assigns terrain from heightmap: DeepSea / Coast from height; land from _determine_land_type (no height).
## sea_level_offset shifts the water/land boundary (from heightmap dev tool).
func _generate_terrain() -> void:
	var sea_level: float = _heightmap_config.get("sea_level_offset", 0.0)
	var deep_thresh: float = sea_level + DEEP_SEA_HEIGHT_THRESHOLD  # -50 relative to sea
	var coast_max: float = sea_level + COAST_HEIGHT_MAX  # -15 relative to sea
	for x in range(grid_size):
		for y in range(grid_size):
			var h = heightmap[x][y]
			if h <= deep_thresh:
				terrain[x][y] = Tiles.DeepSea.Id
			elif h < coast_max:
				terrain[x][y] = Tiles.DeepSea.Id
			elif h < sea_level:
				terrain[x][y] = Tiles.Coast.Id
			else:
				terrain[x][y] = _determine_land_type(x, y)


## Finds valleys (daler) in the heightmap where water collects. Returns tiles to become bog.
## Requires: local minimum, positive curvature (concave), flat, substantial size.
func _find_depressions_above_sea() -> Array[Vector2i]:
	var sea_level: float = _heightmap_config.get("sea_level_offset", 0.0)
	var result: Array[Vector2i] = []
	var in_bog: Dictionary = {}  # Vector2i -> bool for O(1) lookup
	var dirs_4: Array[Vector2i] = [Vector2i(0, -1), Vector2i(0, 1), Vector2i(1, 0), Vector2i(-1, 0)]
	var dirs_8: Array[Vector2i] = []
	for dx in range(-1, 2):
		for dy in range(-1, 2):
			if dx != 0 or dy != 0:
				dirs_8.append(Vector2i(dx, dy))

	for x in range(grid_size):
		for y in range(grid_size):
			if heightmap[x][y] < sea_level:
				continue
			var p := Vector2i(x, y)
			if p in in_bog:
				continue
			var h: float = heightmap[x][y]
			var curvature: float = _get_curvature(x, y)
			if curvature < BOG_CURVATURE_MIN_M:
				continue
			var is_min := true
			for d in dirs_8:
				var nx: int = x + d.x
				var ny: int = y + d.y
				if nx >= 0 and nx < grid_size and ny >= 0 and ny < grid_size:
					if heightmap[nx][ny] < h:
						is_min = false
						break
			if not is_min:
				continue
			var seed_h: float = h
			var region: Array[Vector2i] = []
			var queue: Array[Vector2i] = [p]
			var visited: Dictionary = {p: true}
			while queue.size() > 0:
				var cur: Vector2i = queue.pop_back()
				region.append(cur)
				for d in dirs_4:
					var n: Vector2i = cur + d
					if n.x < 0 or n.x >= grid_size or n.y < 0 or n.y >= grid_size:
						continue
					if n in visited:
						continue
					var n_h: float = heightmap[n.x][n.y]
					if n_h < sea_level:
						continue
					if n_h <= seed_h + BOG_DEPRESSION_GROWTH_M:
						visited[n] = true
						queue.append(n)
			if region.size() >= BOG_MIN_TILES:
				var valley_tiles: Array[Vector2i] = []
				for pos in region:
					in_bog[pos] = true
					var slope: float = _get_tile_slope(pos.x, pos.y)
					var pos_curvature: float = _get_curvature(pos.x, pos.y)
					if slope <= BOG_SLOPE_MAX_M and pos_curvature >= BOG_CURVATURE_MIN_M:
						valley_tiles.append(pos)
				if valley_tiles.size() >= BOG_MIN_TILES:
					for pos in valley_tiles:
						result.append(pos)
	return result


## Sets terrain to Bog for the given tiles. Skips langhus and water. Does not modify heightmap.
func _apply_bogs(bog_tiles: Array[Vector2i]) -> void:
	for p in bog_tiles:
		if _is_valid_pos(p) and not _is_water(p):
			terrain[p.x][p.y] = Tiles.Bog.Id


## Land tile type from moisture (slope + curvature). Valleys = fertile forest; peaks/slopes = meadow.
func _determine_land_type(x: int, y: int) -> String:
	var slope := _get_tile_slope(x, y)
	var curvature := _get_curvature(x, y)
	var moisture := _get_moisture_from_slope(slope, curvature)
	if moisture > 0.6:
		return Tiles.HardWoodForest.Id
	if moisture > 0.35:
		return Tiles.SoftWoodForest.Id
	return Tiles.Meadow.Id


## Overwrites land tiles to Rocks: steep (good drainage), peaks (drain all sides), or low+steep near water (skerries).
func _apply_rocks() -> void:
	for x in range(grid_size):
		for y in range(grid_size):
			var t = terrain[x][y]
			if t in [Tiles.DeepSea.Id, Tiles.Coast.Id]:
				continue
			var slope := _get_tile_slope(x, y)
			var curvature := _get_curvature(x, y)
			var is_steep := slope >= ROCKS_SLOPE_THRESHOLD_M
			var is_peak := curvature <= ROCKS_CURVATURE_THRESHOLD
			if is_steep or is_peak:
				terrain[x][y] = Tiles.Rocks.Id


func _has_water_neighbor(px: int, py: int) -> bool:
	for dx in [-1, 0, 1]:
		for dy in [-1, 0, 1]:
			if dx == 0 and dy == 0:
				continue
			var nx = px + dx
			var ny = py + dy
			if _is_valid_pos(Vector2i(nx, ny)) and terrain[nx][ny] in [Tiles.DeepSea.Id, Tiles.Coast.Id]:
				return true
	return false


func _validate_map() -> bool:
	var counts: Dictionary = {}
	for x in range(grid_size):
		for y in range(grid_size):
			var t = terrain[x][y]
			counts[t] = counts.get(t, 0) + 1
	var valid = true
#	var requirements = {Tiles.HardWoodForest.Id: 3, Tiles.SoftWoodForest.Id: 3, Tiles.Bog.Id: 2, Tiles.Meadow.Id: 2}
#	for terrain_type in requirements:
#		if counts.get(terrain_type, 0) < requirements[terrain_type]:
#			push_warning("TileWorld: Not enough %s tiles" % terrain_type)
#			valid = false
	print("TileWorld: Terrain distribution: %s" % str(counts))
	return valid


## Find and place settlements: a flat 3x3 of land whose boathouse side has open sea on the next tile.
## 3x3: low terrace, meadow ring, Farmland center, and a beach on the water in front.
func _place_settlements(count: int) -> void:
	settlement_tiles.clear()
	_sea_reach.clear()
	var candidates: Array[Dictionary] = []  # {pos: Vector2i, score: float}
	for x in range(grid_size):
		for y in range(grid_size):
			var p := Vector2i(x, y)
			var rise := _settlement_rise(p)
			if rise < 0.0 or rise > SETTLEMENT_MAX_RISE:
				continue
			var sea := sea_ring_index(p)
			if sea < 0:
				continue
			var beside := _open_sea_beside(p, SETTLEMENT_RING[sea])
			candidates.append({"pos": p, "score": 3.0 / (1.0 + rise) + float(beside) * 0.15})

	if candidates.is_empty():
		for x in range(grid_size):
			for y in range(grid_size):
				var p := Vector2i(x, y)
				if _settlement_rise(p) >= 0.0:
					candidates.append({"pos": p, "score": 0.0})
					break
			if not candidates.is_empty():
				break

	candidates.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		if a.score != b.score:
			return a.score > b.score
		var pa: Vector2i = a.pos
		var pb: Vector2i = b.pos
		return pa.x < pb.x or (pa.x == pb.x and pa.y < pb.y)
	)

	var min_radius := float(grid_size) / 6.0
	if min_radius < 3.0:
		min_radius = 3.0
	var picked: Array[Vector2i] = []
	for c in candidates:
		if picked.size() >= count:
			break
		var pos: Vector2i = c.pos
		var ok := true
		for p in picked:
			var d := sqrt(float((pos.x - p.x) * (pos.x - p.x) + (pos.y - p.y) * (pos.y - p.y)))
			if d < min_radius:
				ok = false
				break
		if ok:
			picked.append(pos)

	if picked.is_empty() and not candidates.is_empty():
		picked.append(candidates[0].pos)
	if picked.size() < count:
		_fill_settlements(picked, count, min_radius)

	for pos in picked:
		settlement_tiles.append(pos)
		_flatten_to_settlement(pos)


## Height span of a 3x3 that is entirely land and on the map; -1 when it is not.
func land_rise(center: Vector2i) -> float:
	return _settlement_rise(center)


## Navigable water connected to the map edge. A pond is water and still returns false.
func is_open_sea(pos: Vector2i) -> bool:
	if not _is_valid_pos(pos) or not _is_water(pos):
		return false
	_ensure_sea_reach()
	return _sea_reach.get(pos, false)


## Lower the shortest steep coasts until there are `needed` places a farm could stand. The 3x3 becomes
## one height (its lowest cell), still the terrain it already was. Cliffs above SHELF_MAX_RISE are left.
func _ease_coastal_shelves(needed: int) -> void:
	var kept: Array[Vector2i] = []
	var extra: Array[Dictionary] = []
	for x in grid_size:
		for y in grid_size:
			var center := Vector2i(x, y)
			var rise := _settlement_rise(center)
			if rise < 0.0 or sea_ring_index(center) < 0:
				continue
			if rise <= SETTLEMENT_MAX_RISE:
				if _shelf_clear(center, kept):
					kept.append(center)
			elif rise <= SHELF_MAX_RISE:
				extra.append({"pos": center, "rise": rise})
	if kept.size() >= needed:
		return
	extra.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		var ra: float = a.rise
		var rb: float = b.rise
		if absf(ra - rb) > 0.001:
			return ra < rb
		var pa: Vector2i = a.pos
		var pb: Vector2i = b.pos
		return pa.x < pb.x or (pa.x == pb.x and pa.y < pb.y))
	for row in extra:
		if kept.size() >= needed:
			break
		var pos: Vector2i = row.pos
		if not _shelf_clear(pos, kept):
			continue
		var low := INF
		for dx in range(-1, 2):
			for dy in range(-1, 2):
				var p := pos + Vector2i(dx, dy)
				low = minf(low, float(heightmap[p.x][p.y]))
		for dx in range(-1, 2):
			for dy in range(-1, 2):
				var p := pos + Vector2i(dx, dy)
				heightmap[p.x][p.y] = low
		kept.append(pos)


func _shelf_clear(center: Vector2i, kept: Array[Vector2i]) -> bool:
	for other in kept:
		if maxi(absi(center.x - other.x), absi(center.y - other.y)) < SettlementSite.MIN_SEPARATION:
			return false
	return true


## One empty slot per player. Farms are founded later; the index stays aligned with GameSession.players.
func _reserve_settlement_slots(count: int) -> void:
	settlement_tiles.clear()
	var n := maxi(1, count)
	for _i in n:
		settlement_tiles.append(Vector2i(-1, -1))
	var viable := SettlementSite.packed_centers(self)
	if viable.size() < n:
		push_warning("TileWorld: %d viable sites for %d players (seed %d)" % [viable.size(), n, world_seed])
	print("TileWorld: Generated world %dx%d with seed %d, %d players, %d viable sites" % [grid_size, grid_size, world_seed, n, viable.size()])


## Founding writes this player's slot and terraces a site that already passed the rise and sea checks.
func place_founded_settlement(index: int, center: Vector2i) -> void:
	while settlement_tiles.size() <= index:
		settlement_tiles.append(Vector2i(-1, -1))
	settlement_tiles[index] = center
	_sea_reach.clear()
	_flatten_to_settlement(center)


## Height span of a 3x3 that is entirely land and on the map; -1 when it is not.
func _settlement_rise(center: Vector2i) -> float:
	var h_min := INF
	var h_max := -INF
	for dx in range(-1, 2):
		for dy in range(-1, 2):
			var p := Vector2i(center.x + dx, center.y + dy)
			if not _is_valid_pos(p) or _is_water(p):
				return -1.0
			var h: float = heightmap[p.x][p.y]
			h_min = minf(h_min, h)
			h_max = maxf(h_max, h)
	return h_max - h_min


## When the spread-out shore sites run out: more shore sites, closer together, still without overlapping 3x3s.
func _fill_settlements(picked: Array[Vector2i], count: int, _min_radius: float) -> void:
	var extra: Array[Dictionary] = []
	for x in range(grid_size):
		for y in range(grid_size):
			var p := Vector2i(x, y)
			if sea_ring_index(p) < 0:
				continue
			var rise := _settlement_rise(p)
			if rise < 0.0:
				continue
			extra.append({"pos": p, "score": -rise})
	extra.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		if a.score != b.score:
			return a.score > b.score
		var pa: Vector2i = a.pos
		var pb: Vector2i = b.pos
		return pa.x < pb.x or (pa.x == pb.x and pa.y < pb.y))
	for c in extra:
		if picked.size() >= count:
			return
		var pos: Vector2i = c.pos
		var ok := true
		for p in picked:
			var d := pos - p
			if maxi(absi(d.x), absi(d.y)) < 3:
				ok = false
				break
		if ok:
			picked.append(pos)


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


## Bedrock biome (BiomeMap.Biome) of a tile, derived from world_seed and the tile position.
func get_biome_at(pos: Vector2i) -> int:
	return BiomeMap.biome_at(world_seed, pos)


## Ground vegetation (BiomeMap.GroundCover) of a tile, derived from world_seed and the tile position.
func get_ground_cover_at(pos: Vector2i) -> int:
	return BiomeMap.ground_cover_at(world_seed, pos)


## Moss on bare rock (BiomeMap.RockCover) of a tile, derived from world_seed and the tile position.
func get_rock_cover_at(pos: Vector2i) -> int:
	return BiomeMap.rock_cover_at(world_seed, pos)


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
