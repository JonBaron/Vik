extends "res://tests/test_suite.gd"
## Ships are spawned by the engine alone: an AI-only game without the world scene gets ships and plays turns.

const TURNS: int = 80


func _run_tests() -> void:
	var grid := WorldGrid.new()
	add_child(grid)
	GameSession.create_ai_only_session(grid)
	var spawned: Array[ShipUnit] = []
	var on_spawned := func(unit: ShipUnit): spawned.append(unit)
	GameState.ship_spawned.connect(on_spawned)

	GameState.spawn_starter_boats()
	check_eq(GameState.ships.size(), GameSession.players.size(), "starter boats spawned without the world scene, one per settlement")
	for pid in GameState.players.ids():
		check_eq(GameState.get_player_langhus_population(pid), SettlementEconomy.START_FAMILIES, "settlement starts with one family")
	check_eq(spawned.size(), GameState.ships.size(), "ship_spawned emitted per ship")
	for unit in GameState.ships:
		check(grid.get_terrain_at(unit.tile_pos) in ["deep_sea", "coast"], "ship on water")
		check(unit.look != null, "ship has a look")
		check(not unit.name.is_empty(), "ship has a name")
		check(unit.home_player_index >= 0, "player ship has a home")
		check_eq(unit.rom, FamilyCrew.STARTER_BOAT_ROM, "starter boat is a færing")
		check_eq(unit.crew_ids.size(), 1, "one man sails the færing")

	var visitor := GameState.spawn_outside_ship(0, BuildingConstants.MIN_SHIP_ROM)
	check(visitor != null and visitor.is_outside, "outside ship spawned at the map edge")

	var before := spawned.size()
	for t in TURNS:
		GameState.advance_turn()
	check(spawned.size() > before, "ships built during %d turns" % TURNS)

	GameState.ship_spawned.disconnect(on_spawned)
	GameState.clear_ships()
	GameSession.clear_tile_world()
	await get_tree().process_frame
