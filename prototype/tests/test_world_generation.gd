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


## Returns empty string if OK, else error message.
func _test_single_generation(seed_val: int) -> String:
	var wg := WorldGrid.new()
	wg.set_grid_size(GRID_SIZE)
	var player_count := maxi(1, (GRID_SIZE / 10) - 1)
	wg.generate_world(seed_val, {}, player_count)
	var result := _validate(wg, player_count)
	wg.free()
	return result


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
	return ""
