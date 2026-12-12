extends "res://tests/test_suite.gd"
## WorldGrid.generate_world over many fixed seeds: one empty slot per player, enough coast
## for a farm later, and the same seed yields the same sites and the same edge starts.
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
	var players := maxi(1, (GRID_SIZE / 10) - 1)
	var again := _grid(12345, GRID_SIZE, players)
	var first := _grid(12345, GRID_SIZE, players)
	check_eq(again.settlement_tiles, first.settlement_tiles, "the same seed reserves the same slots")
	check_eq(SettlementSite.packed_centers(again), SettlementSite.packed_centers(first), "the same seed finds the same sites")
	check_eq(SettlementSite.edge_starts(again, players, 12345), SettlementSite.edge_starts(first, players, 12345),
		"the same seed puts the ships on the same edge tiles")
	again.free()
	first.free()


## Returns empty string if OK, else error message.
func _test_single_generation(seed_val: int) -> String:
	return _test_generation(seed_val, GRID_SIZE, maxi(1, (GRID_SIZE / 10) - 1))


func _test_generation(seed_val: int, grid_size: int, player_count: int) -> String:
	var wg := _grid(seed_val, grid_size, player_count)
	var result := _validate(wg, player_count)
	wg.free()
	return result


func _grid(seed_val: int, grid_size: int, player_count: int) -> WorldGrid:
	var wg := WorldGrid.new()
	wg.set_grid_size(grid_size)
	wg.generate_world(seed_val, {}, player_count)
	return wg


func _validate(wg: WorldGrid, player_count: int) -> String:

	if wg.settlement_tiles.size() != player_count:
		return "Slots %d != player_count %d" % [wg.settlement_tiles.size(), player_count]
	for pos in wg.settlement_tiles:
		if pos != Vector2i(-1, -1):
			return "Farm placed at generation: %s" % str(pos)
	var packed := SettlementSite.packed_centers(wg)
	if packed.size() < player_count:
		return "Only %d viable sites for %d players" % [packed.size(), player_count]
	var starts := SettlementSite.edge_starts(wg, player_count, wg.world_seed)
	if starts.size() != player_count:
		return "Edge starts %d != %d" % [starts.size(), player_count]
	var seen := {}
	for pos in starts:
		if seen.has(pos):
			return "Two ships start on %s" % str(pos)
		seen[pos] = true
		if wg.get_terrain_at(pos) not in [Tiles.DeepSea.Id, Tiles.Coast.Id]:
			return "Start %s is not water" % str(pos)
		if pos.x != 0 and pos.x != wg.grid_size - 1 and pos.y != 0 and pos.y != wg.grid_size - 1:
			return "Start %s is not on the edge" % str(pos)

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

	for a in packed.size():
		for b in range(a + 1, packed.size()):
			var d: Vector2i = packed[a] - packed[b]
			if maxi(absi(d.x), absi(d.y)) < SettlementSite.MIN_SEPARATION:
				return "Sites %s and %s are closer than %d" % [str(packed[a]), str(packed[b]), SettlementSite.MIN_SEPARATION]
	return ""
