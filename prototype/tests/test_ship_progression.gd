extends "res://tests/test_suite.gd"
## AI fleet size follows honor and crew, not calendar years (#119).


func _run_tests() -> void:
	_test_honor_thresholds()
	_test_chooser_without_year_locks()
	_test_crew_limits()
	_test_build_command_honor_gate()


func _test_honor_thresholds() -> void:
	check_eq(BuildingConstants.ship_honor_threshold(2), 0, "rowboat needs no honor")
	check_eq(BuildingConstants.ship_honor_threshold(3), 10, "first sailship needs 10 honor")
	check_eq(BuildingConstants.ship_honor_threshold(4), 15, "rom 4 needs 15 honor")
	check_eq(BuildingConstants.ship_honor_threshold(8), 35, "rom 8 needs 35 honor")
	check_eq(BuildingConstants.max_rom_for_honor(0), 2, "no honor → rowboats only")
	check_eq(BuildingConstants.max_rom_for_honor(10), 3, "10 honor unlocks rom 3")
	check_eq(BuildingConstants.max_rom_for_honor(35), 8, "35 honor unlocks rom 8")


func _test_chooser_without_year_locks() -> void:
	check_eq(BuildingConstants.choose_ai_ship_rom(8, 0, [], 6), 2, "first paid boat is a rowboat")
	check_eq(BuildingConstants.choose_ai_ship_rom(8, 100, [], 20), 2, "new fleet still starts with a rowboat")
	check_eq(BuildingConstants.choose_ai_ship_rom(8, 0, [2, 2], 20), 2, "without honor, stay on rowboats")
	check_eq(BuildingConstants.choose_ai_ship_rom(8, 10, [2, 2], 20), 3, "with honor, step to sailship")
	check_eq(BuildingConstants.choose_ai_ship_rom(8, 15, [2, 3], 30), 4, "grow one step above largest")
	check_eq(BuildingConstants.choose_ai_ship_rom(1, 100, [], 20), 0, "cannot afford ship")
	check_eq(BuildingConstants.choose_ai_ship_rom(8, 100, [2, 2, 2], 6), 0, "fleet capacity limit")
	check_eq(BuildingConstants.choose_ai_ship_rom(8, 10, [2], 20, true), 2, "food pressure prefers another rowboat")


func _test_crew_limits() -> void:
	check_eq(BuildingConstants.choose_ai_ship_rom(8, 0, [], 4), 0, "first boat needs five rowers")
	check_eq(BuildingConstants.choose_ai_ship_rom(8, 0, [2], 9), 0, "second boat needs ten rowers")
	check_eq(BuildingConstants.choose_ai_ship_rom(8, 0, [2], 10), 2, "two crews of five")
	check_eq(BuildingConstants.choose_ai_ship_rom(8, 10, [2, 2], 16), 2, "too few rowers for sailship: stay small")
	check_eq(BuildingConstants.choose_ai_ship_rom(8, 10, [2, 2], 17), 3, "enough rowers for rom 3")
	check_eq(BuildingConstants.choose_ai_ship_rom(8, 100, [2, 2], 12), 0, "twelve rowers man two boats, not three")
	check_eq(BuildingConstants.choose_ai_ship_rom(4, 0, [FamilyCrew.STARTER_BOAT_ROM], 1 + ShipCrewSpec.crew(2)), 2,
		"the færing takes one man from the crew for a new ship")
	check_eq(BuildingConstants.choose_ai_ship_rom(4, 0, [FamilyCrew.STARTER_BOAT_ROM], ShipCrewSpec.crew(2)), 0,
		"no new ship without crew beside the færing")


func _test_build_command_honor_gate() -> void:
	var grid := WorldGrid.new()
	add_child(grid)
	GameSession.create_ai_only_session(grid, 55)
	GameState.spawn_starter_boats()
	_establish(grid)
	var player_id := GameState.get_player_id_at_index(0)
	var player := GameState.get_player(player_id)
	player.langhus_population = 20
	player.built_workplaces[PlayerConstants.LanghusSlot.SHIPBUILDER] = true
	for family in player.get_families():
		family.ensure_people(player_id, GameState.tick_count)
	for ship in GameState.get_player_ships(0):
		ship.docked = true
		ship.tile_pos = Vector2i(-1, -1)
		FamilyCrew.release(ship)
	var cost := BuildingConstants.get_ship_cost(3, true)
	for rid in cost:
		player.resources[str(rid)] = int(cost[rid]) + 40
	player.built_workplaces[PlayerConstants.LanghusSlot.SHIPBUILDER] = true
	player.resources[ResourceConstants.Id.HONOR] = 0
	check_eq(PlayerCommand.apply(player_id, "build_ship", {"rom": 3, "with_sail": true}).reason,
		PlayerCommand.INSUFFICIENT_HONOR, "sailship refused without honor")
	player.resources[ResourceConstants.Id.HONOR] = 10
	check(GameState.perform_action(player_id, "build_ship", {"rom": 3, "with_sail": true}), "sailship builds with enough honor")
	GameState.clear_ships()
	GameSession.clear_tile_world()


func _establish(grid: WorldGrid) -> void:
	var sites := SettlementSite.packed_centers(grid)
	for index in GameSession.players.size():
		var ships := GameState.get_player_ships(index)
		var owner := GameState.get_player(GameState.get_player_id_at_index(index))
		if owner == null or ships.is_empty():
			continue
		for center in sites:
			var landings := SettlementSite.open_landings(grid, center)
			if landings.is_empty():
				continue
			ships[0].tile_pos = landings[0]
			ships[0].docked = false
			for dx in range(-1, 2):
				for dy in range(-1, 2):
					owner.exploration.reveal(grid, center + Vector2i(dx, dy), 0)
			owner.exploration.reveal(grid, landings[0], 1)
			if GameState.perform_action(owner.id, "found_settlement", {"ship_id": ships[0].id, "center": center}):
				break
