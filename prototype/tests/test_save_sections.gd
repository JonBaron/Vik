extends "res://tests/test_suite.gd"
## A save written before save sections still loads, and a new save keeps the same game_state keys.


const FIXTURE := "res://tests/fixtures/pre_r4_save.json"


func _run_tests() -> void:
	var file := FileAccess.open(FIXTURE, FileAccess.READ)
	check(file != null, "the pre-change save file is present")
	if file == null:
		return
	var json := JSON.new()
	check_eq(json.parse(file.get_as_text()), OK, "the pre-change save parses")
	file.close()
	var fixture: Dictionary = json.data
	var fixture_state: Dictionary = fixture.get("game_state", {})
	check(fixture.has("world") and fixture.has("farm_notices") and fixture.has("version"), "the file has the historical top-level keys")
	check_eq(int(fixture.get("version", 0)), 1, "save version stays 1")

	var grid := WorldGrid.new()
	add_child(grid)
	GameSession.pending_load_ai_observation = true
	SaveSystem.apply_world_data(grid, fixture)
	SaveSystem.apply_game_state(fixture)
	check_eq(GameState.tick_count, int(fixture_state.get("tick_count", -1)), "the turn is restored")
	check_eq(GameState.get_player("ai_0").get_resource("honor"), 3, "the first settlement keeps its honor")
	check_eq(GameState.get_player("ai_2").get_resource("honor"), 9, "the third settlement keeps its honor")
	check(Vector2i(1, 2) in GameState.get_player("ai_0").rejected_sites, "a rejected site is restored")
	check_eq(GameState.ships.size(), int(fixture_state.get("fleet", {}).get("ships", []).size()), "the fleet is restored")
	check_eq(GameState.get_player("ai_0").langhus_population, 1, "the household size is restored")
	check(not GameState.get_player("ai_0").settlement_founded, "a seeker stays unfounded")
	var saved_ships: Array = fixture_state.get("fleet", {}).get("ships", [])
	var loaded_names: Array = []
	for unit in GameState.ships:
		loaded_names.append(unit.name)
	var saved_names: Array = []
	for ship in saved_ships:
		saved_names.append(str(ship.get("name", "")))
	check_eq(loaded_names, saved_names, "ship names stay in fleet order")
	check_eq(grid.world_seed, int(fixture.get("world", {}).get("seed", -1)), "the world seed is restored")
	check_eq(grid.grid_size, int(fixture.get("world", {}).get("grid_size", -1)), "the grid size is restored")
	var terrain: Array = fixture.get("world", {}).get("terrain", [])
	if not terrain.is_empty() and not terrain[0].is_empty():
		check_eq(grid.get_terrain_at(Vector2i(0, 0)), str(terrain[0][0]), "the first tile's terrain is restored")

	var reloaded: Dictionary = SaveSystem._serialize_game_state()
	_same_keys(reloaded, fixture_state, "game_state")
	GameState.clear_ships()
	GameSession.clear_tile_world()
	GameSession.pending_load_ai_observation = false


func _same_keys(actual: Variant, expected: Variant, what: String) -> void:
	if not expected is Dictionary:
		return
	check(actual is Dictionary, "%s is an object" % what)
	if not actual is Dictionary:
		return
	var actual_keys: Array = actual.keys()
	var expected_keys: Array = expected.keys()
	actual_keys.sort()
	expected_keys.sort()
	check_eq(actual_keys, expected_keys, "%s keys" % what)
	for key in expected_keys:
		var expected_value: Variant = expected[key]
		var actual_value: Variant = actual[key]
		if expected_value is Dictionary:
			_same_keys(actual_value, expected_value, "%s.%s" % [what, str(key)])
		elif expected_value is Array and actual_value is Array and not expected_value.is_empty() and expected_value[0] is Dictionary:
			_same_keys(actual_value[0], expected_value[0], "%s.%s[0]" % [what, str(key)])
