extends Node
## Unit tests for generate_world. Runs 100 generations and validates each.
##
## Run from editor: Open test/test_generate_world.tscn, then Run Current Scene (F6).
## Run from CLI: godot --path . --headless res://test/test_generate_world.tscn
##
## Validates: settlements >= player_count, terrain distribution (forest, bog, meadow), settlements on land.

const NUM_RUNS: int = 100
const GRID_SIZE: int = 40
const MIN_SETTLEMENTS: int = 1
const MIN_HARD_WOOD: int = 3
const MIN_SOFT_WOOD: int = 3
const MIN_BOG: int = 2
const MIN_MEADOW: int = 2


func _ready() -> void:
	_run_all_tests()


func _run_all_tests() -> void:
	var passed := 0
	var failed := 0
	var failures: Array[String] = []

	for i in NUM_RUNS:
		var seed_val := randi() if i > 0 else 12345
		var result := _test_single_generation(seed_val)
		if result.is_empty():
			passed += 1
		else:
			failed += 1
			failures.append("Seed %d: %s" % [seed_val, result])

	print("")
	print("=== generate_world test: %d runs ===" % NUM_RUNS)
	print("  Passed: %d" % passed)
	print("  Failed: %d" % failed)
	if not failures.is_empty():
		print("  First 5 failures:")
		for j in range(mini(5, failures.size())):
			print("    %s" % failures[j])
	print("================================")
	if failed > 0:
		push_error("generate_world test: %d/%d failed" % [failed, NUM_RUNS])
	else:
		print("All %d generations passed." % NUM_RUNS)

	# Exit if run headless (e.g. CI)
	if Engine.is_editor_hint() == false and OS.has_feature("headless"):
		get_tree().quit(failed)


## Returns empty string if OK, else error message.
func _test_single_generation(seed_val: int) -> String:
	var wg := WorldGrid.new()
	wg.set_grid_size(GRID_SIZE)
	var player_count := maxi(1, (GRID_SIZE / 10) - 1)
	wg.generate_world(seed_val, {}, player_count)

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
	if counts.get(Tiles.Bog.Id, 0) < MIN_BOG:
		return "Too few bog: %d (min %d)" % [counts.get(Tiles.Bog.Id, 0), MIN_BOG]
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

	wg.free()
	return ""
