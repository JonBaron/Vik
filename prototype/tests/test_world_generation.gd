extends "res://tests/test_suite.gd"
## WorldGrid.generate_world over many fixed seeds: settlements >= player count, terrain
## distribution (forest, meadow), settlements on farmland, not on water.
## Run: godot --headless --path prototype res://tests/test_runner.tscn -- res://tests/test_world_generation.gd

const NUM_RUNS: int = 30
const GRID_SIZE: int = WorldGrid.DEFAULT_GRID_SIZE
const MIN_SETTLEMENTS: int = 1
const MIN_HARD_WOOD: int = 3
const MIN_SOFT_WOOD: int = 3
const MIN_MEADOW: int = 2


func _run_tests() -> void:
	# Fixed seeds so a failure is reproducible.
	for i in NUM_RUNS:
		var seed_val := 12345 + i * 7919
		var result := _test_single_generation(seed_val)
		check(result.is_empty(), "seed %d: %s" % [seed_val, result])
	for size in [24, 48]:
		for seed_val in [1, 2, 3, 42, 777]:
			var result := _test_generation(seed_val, size, maxi(1, size / 12))
			check(result.is_empty(), "grid %d seed %d: %s" % [size, seed_val, result])
	var again := _tiles(12345, GRID_SIZE, maxi(1, (GRID_SIZE / 10) - 1))
	var first := _tiles(12345, GRID_SIZE, maxi(1, (GRID_SIZE / 10) - 1))
	check_eq(again, first, "the same seed places the same settlements")


## Returns empty string if OK, else error message.
func _test_single_generation(seed_val: int) -> String:
	return _test_generation(seed_val, GRID_SIZE, maxi(1, (GRID_SIZE / 10) - 1))


func _test_generation(seed_val: int, grid_size: int, player_count: int) -> String:
	var wg := _grid(seed_val, grid_size, player_count)
	var result := _validate(wg, player_count)
	wg.free()
	return result


func _tiles(seed_val: int, grid_size: int, player_count: int) -> Array[Vector2i]:
	var wg := _grid(seed_val, grid_size, player_count)
	var tiles := wg.settlement_tiles.duplicate()
	wg.free()
	return tiles


func _grid(seed_val: int, grid_size: int, player_count: int) -> WorldGrid:
	var wg := WorldGrid.new()
	wg.set_grid_size(grid_size)
	wg.generate_world(seed_val, {}, player_count)
	return wg


func _validate(wg: WorldGrid, player_count: int) -> String:

	# Check settlements
	if wg.settlement_tiles.size() < MIN_SETTLEMENTS:
		return "Too few settlements: %d (min %d)" % [wg.settlement_tiles.size(), MIN_SETTLEMENTS]
	if wg.settlement_tiles.size() < player_count:
		return "Settlements %d < player_count %d" % [wg.settlement_tiles.size(), player_count]

	# Check terrain distribution (same as _validate_map)
	var counts: Dictionary = {}
	for x in range(wg.grid_size):
		for y in range(wg.grid_size):
			var t: String = wg.terrain[x][y]
			counts[t] = counts.get(t, 0) + 1

	if counts.get(Tiles.HardWoodForest.Id, 0) < MIN_HARD_WOOD:
		return "Too few hard_wood_forest: %d (min %d)" % [counts.get(Tiles.HardWoodForest.Id, 0), MIN_HARD_WOOD]
	if counts.get(Tiles.SoftWoodForest.Id, 0) < MIN_SOFT_WOOD:
		return "Too few soft_wood_forest: %d (min %d)" % [counts.get(Tiles.SoftWoodForest.Id, 0), MIN_SOFT_WOOD]
	if counts.get(Tiles.Meadow.Id, 0) < MIN_MEADOW:
		return "Too few meadow: %d (min %d)" % [counts.get(Tiles.Meadow.Id, 0), MIN_MEADOW]

	# Check settlements are on land (not water)
	for pos in wg.settlement_tiles:
		if wg.terrain[pos.x][pos.y] in [Tiles.DeepSea.Id, Tiles.Coast.Id]:
			return "Settlement at %s is on water" % str(pos)

	# Check settlement centers are Farmland
	for pos in wg.settlement_tiles:
		if wg.terrain[pos.x][pos.y] != Tiles.Farmland.Id:
			return "Settlement center at %s is %s, expected farmland" % [str(pos), wg.terrain[pos.x][pos.y]]

	# #88: the 3x3 is land, and the boathouse side has open sea on the next tile.
	for pos in wg.settlement_tiles:
		for dx in range(-1, 2):
			for dy in range(-1, 2):
				var t := Vector2i(pos.x + dx, pos.y + dy)
				if wg.get_terrain_at(t) in [Tiles.DeepSea.Id, Tiles.Coast.Id]:
					return "Settlement %s has water inside its 3x3 at %s" % [str(pos), str(t)]
		var sea := wg.sea_ring_index(pos)
		if sea < 0:
			return "Settlement %s has no open sea beside the boathouse" % str(pos)
		var terrace := wg.get_sea_level_offset() + WorldGrid.SETTLEMENT_TERRACE
		for dx in range(-WorldGrid.SETTLEMENT_BEACH_REACH, WorldGrid.SETTLEMENT_BEACH_REACH + 1):
			for dy in range(-WorldGrid.SETTLEMENT_BEACH_REACH, WorldGrid.SETTLEMENT_BEACH_REACH + 1):
				var t := Vector2i(pos.x + dx, pos.y + dy)
				if t.x < 0 or t.y < 0 or t.x >= wg.grid_size or t.y >= wg.grid_size:
					continue
				if wg.get_terrain_at(t) in [Tiles.DeepSea.Id, Tiles.Coast.Id]:
					continue
				var h := wg.get_height_at(t)
				if absf(h - terrace) > 0.02:
					return "Settlement %s land %s is %.2f m, expected terrace %.2f" % [str(pos), str(t), h, terrace]
		var beach_err := _boathouse_beach(wg, pos, sea)
		if beach_err != "":
			return beach_err
	for a in wg.settlement_tiles.size():
		for b in range(a + 1, wg.settlement_tiles.size()):
			var d: Vector2i = wg.settlement_tiles[a] - wg.settlement_tiles[b]
			if maxi(absi(d.x), absi(d.y)) < 3:
				return "Settlements %s and %s overlap" % [str(wg.settlement_tiles[a]), str(wg.settlement_tiles[b])]
	return ""


## The water touching the boathouse tile from outside the farm is a beach, not deep sea.
func _boathouse_beach(wg: WorldGrid, center: Vector2i, sea: int) -> String:
	var ring := center + WorldGrid.SETTLEMENT_RING[sea]
	var beach := wg.get_sea_level_offset() - WorldGrid.SETTLEMENT_BEACH_DEPTH
	var saw := false
	for dx in range(-1, 2):
		for dy in range(-1, 2):
			if dx == 0 and dy == 0:
				continue
			var p := ring + Vector2i(dx, dy)
			if maxi(absi(p.x - center.x), absi(p.y - center.y)) <= 1:
				continue
			if wg.get_terrain_at(p) not in [Tiles.DeepSea.Id, Tiles.Coast.Id]:
				continue
			saw = true
			if wg.get_height_at(p) < beach - 0.02:
				return "Settlement %s has deep water %s beside the boathouse (%.2f m)" % [str(center), str(p), wg.get_height_at(p)]
	if not saw:
		return "Settlement %s has no water beside the boathouse tile" % str(center)
	return ""
