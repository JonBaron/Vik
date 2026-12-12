extends "res://tests/test_suite.gd"
## Ships are spawned by the engine alone: an AI-only game without the world scene gets ships and plays turns.

const TURNS: int = 180


func _run_tests() -> void:
	var grid := WorldGrid.new()
	add_child(grid)
	GameSession.create_ai_only_session(grid, 1)
	var spawned: Array[ShipUnit] = []
	var on_spawned := func(unit: ShipUnit): spawned.append(unit)
	GameState.ship_spawned.connect(on_spawned)

	GameState.spawn_starter_boats()
	check_eq(GameState.ships.size(), GameSession.players.size(), "starter boats spawned without the world scene, one per player")
	for pid in GameState.players.ids():
		var owner := GameState.get_player(pid)
		check_eq(owner.langhus_population, SettlementEconomy.START_FAMILIES, "each player starts with one family")
		check(not owner.settlement_founded, "no farm at the start")
		check(owner.active_langhus_slots.is_empty(), "no workplace before a farm")
	check_eq(spawned.size(), GameState.ships.size(), "ship_spawned emitted per ship")
	var starts := {}
	for unit in GameState.ships:
		check(grid.get_terrain_at(unit.tile_pos) in ["deep_sea", "coast"], "ship on water")
		check(not starts.has(unit.tile_pos), "ships do not start on the same tile")
		starts[unit.tile_pos] = true
		check(unit.look != null, "ship has a look")
		check(not unit.name.is_empty(), "ship has a name")
		check(unit.home_player_index >= 0, "player ship has a home")
		check(not unit.is_outside, "the start ship belongs to the player")
		check_eq(unit.rom, FamilyCrew.STARTER_BOAT_ROM, "starter boat is a færing")
		check_eq(unit.crew_ids.size(), 1, "one person sails the færing")
		check_eq(unit.task, ShipUnit.TASK_SEEK, "the start ship is looking for a farm")
		check(unit.cargo_total() > 0 and unit.cargo_total() <= unit.cargo_capacity, "provisions fit in the hold")

	var visitor := GameState.spawn_outside_ship(0, BuildingConstants.MIN_SHIP_ROM)
	check(visitor == null, "no visitor before a farm exists")

	var before := spawned.size()
	for t in TURNS:
		GameState.advance_turn()
	check(spawned.size() > before, "ships built during %d turns" % TURNS)

	GameState.ship_spawned.disconnect(on_spawned)
	GameState.clear_ships()
	GameSession.clear_tile_world()
	await get_tree().process_frame
