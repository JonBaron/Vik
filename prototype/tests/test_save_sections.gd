extends "res://tests/test_suite.gd"
## R4: pre-refactor save fixture still loads; new saves keep the same game_state keys.


const FIXTURE := "res://tests/fixtures/save_pre_r4.json"
const EXPECTED_KEYS := [
	"tick_count",
	"season",
	"resources",
	"langhus_population",
	"active_langhus_slots",
	"ship_colors",
	"fleet",
	"exploration",
	"family_states",
	"settlement_honor",
	"families",
	"family_serial",
]


func _run_tests() -> void:
	_test_fixture_keys_and_load()
	_test_new_save_keys()


func _test_fixture_keys_and_load() -> void:
	check(FileAccess.file_exists(FIXTURE), "pre-R4 fixture is in the repo")
	var raw := FileAccess.get_file_as_string(FIXTURE)
	var parsed = JSON.parse_string(raw)
	check(parsed is Dictionary, "fixture parses as JSON object")
	if not (parsed is Dictionary):
		return
	var data: Dictionary = parsed
	check(data.has("game_state"), "fixture has game_state")
	var gs: Dictionary = data.get("game_state", {})
	for key in EXPECTED_KEYS:
		check(gs.has(key), "fixture game_state has %s" % key)

	var grid := WorldGrid.new()
	grid.set_grid_size(WorldGrid.DEFAULT_GRID_SIZE)
	add_child(grid)
	GameSession.pending_new_game_grid_size = WorldGrid.DEFAULT_GRID_SIZE
	GameSession.pending_player_count = 2
	GameSession.start_new_game(grid)
	GameState.apply_loaded_state(gs)
	check_eq(GameState.tick_count, int(gs.tick_count), "fixture tick loads")
	check_eq(GameState.get_local_player().langhus_population, int(gs.langhus_population), "fixture population loads")
	check_eq(GameState.fleet.ships.size(), (gs.fleet as Dictionary).get("ships", []).size(), "fixture fleet size loads")
	var roundtrip: Dictionary = SaveSystem._serialize_game_state()
	for key in EXPECTED_KEYS:
		check(roundtrip.has(key), "round-trip save keeps %s" % key)
	check_eq(int(roundtrip.tick_count), int(gs.tick_count), "round-trip tick matches fixture")
	GameState.clear_ships()
	GameSession.clear_tile_world()
	grid.queue_free()


func _test_new_save_keys() -> void:
	var grid := WorldGrid.new()
	grid.set_grid_size(WorldGrid.DEFAULT_GRID_SIZE)
	add_child(grid)
	GameSession.pending_new_game_grid_size = WorldGrid.DEFAULT_GRID_SIZE
	GameSession.pending_player_count = 2
	GameSession.start_new_game(grid)
	GameState.spawn_starter_boats()
	var saved: Dictionary = SaveSystem._serialize_game_state()
	var keys: Array = saved.keys()
	keys.sort()
	var expected := EXPECTED_KEYS.duplicate()
	expected.sort()
	check_eq(keys, expected, "new save exposes exactly the pre-R4 game_state keys")
	GameState.apply_loaded_state(saved)
	check_eq(GameState.tick_count, int(saved.tick_count), "fresh save reloads")
	GameState.clear_ships()
	GameSession.clear_tile_world()
	grid.queue_free()
