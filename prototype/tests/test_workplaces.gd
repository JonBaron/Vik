extends "res://tests/test_suite.gd"
## Workplaces are paid for once. Logging is free, and a new farm cuts lumber before it plants.


func _run_tests() -> void:
	_test_payment()
	_test_staffing()
	_test_naust_gate()
	_test_legacy_facilities()
	_test_startup_does_not_starve()
	check_eq(str(Resources.get_by_id(ResourceConstants.Id.PLANKS).name), "Planker", "planks are shown as planker")


func _test_payment() -> void:
	var grid := _founded()
	var pid := _id(0)
	var player := GameState.get_player(pid)
	player.resources[ResourceConstants.Id.LUMBER] = 3
	var short := PlayerCommand.apply(pid, "build_workplace", {"slot_id": "SlotFarmer"})
	check(not short.ok, "three lumber does not buy a field")
	check_eq(str(short.reason), PlayerCommand.INSUFFICIENT_RESOURCES, "the reason is missing lumber")
	check_eq(player.get_resource(ResourceConstants.Id.LUMBER), 3, "a refusal keeps the lumber")
	check(not Workplace.is_built(player, "SlotFarmer"), "a refusal builds nothing")
	player.resources[ResourceConstants.Id.LUMBER] = 4
	check(PlayerCommand.apply(pid, "build_workplace", {"slot_id": "SlotFarmer"}).ok, "four lumber builds the field")
	check_eq(player.get_resource(ResourceConstants.Id.LUMBER), 0, "the field costs four lumber")
	check(not player.is_slot_active("SlotFarmer"), "building does not staff the field")
	var again := PlayerCommand.apply(pid, "build_workplace", {"slot_id": "SlotFarmer"})
	check_eq(str(again.reason), PlayerCommand.DUPLICATE, "the field is not bought twice")
	check_eq(str(PlayerCommand.apply(pid, "build_workplace", {"slot_id": "SlotLumber"}).reason), PlayerCommand.DUPLICATE, "logging is already free")
	check_eq(str(PlayerCommand.apply(pid, "build_workplace", {"slot_id": "SlotNowhere"}).reason), PlayerCommand.UNKNOWN_ID, "an unknown workplace is refused")
	player.resources[ResourceConstants.Id.LUMBER] = 6
	player.resources[ResourceConstants.Id.PLANKS] = 1
	var weave := PlayerCommand.apply(pid, "build_workplace", {"slot_id": "SlotWeaver"})
	check(not weave.ok, "the weaver needs two planks as well")
	check_eq(player.get_resource(ResourceConstants.Id.LUMBER), 6, "a short weaver spends no lumber")
	check_eq(player.get_resource(ResourceConstants.Id.PLANKS), 1, "a short weaver spends no planks")
	_cleanup(grid)


func _test_staffing() -> void:
	var grid := _founded()
	var pid := _id(0)
	var player := GameState.get_player(pid)
	check(not GameState.perform_action(pid, "langhus_slot_toggle", {"slot_id": "SlotFarmer", "active": true}), "an unbuilt field cannot be staffed")
	player.resources[ResourceConstants.Id.LUMBER] = 4
	check(PlayerCommand.apply(pid, "build_workplace", {"slot_id": "SlotFarmer"}).ok, "the field is built")
	player.set_slot_active(PlayerConstants.LanghusSlot.LUMBER, false)
	check(GameState.perform_action(pid, "langhus_slot_toggle", {"slot_id": "SlotFarmer", "active": true}), "a built field can be staffed")
	player.set_slot_active("SlotFarmer", false)
	check(Workplace.is_built(player, "SlotFarmer"), "an empty field stays built")
	_cleanup(grid)


func _test_naust_gate() -> void:
	var grid := _founded()
	var pid := _id(0)
	var player := GameState.get_player(pid)
	var cost := BuildingConstants.get_ship_cost(2, true)
	for rid in cost:
		player.resources[str(rid)] = int(cost[rid])
	var before := player.resources.duplicate()
	var refused := PlayerCommand.apply(pid, "build_ship", {"rom": 2, "with_sail": true})
	check(not refused.ok, "a ship needs a built naust")
	check_eq(player.resources, before, "the refusal spends nothing")
	player.built_workplaces[PlayerConstants.LanghusSlot.SHIPBUILDER] = true
	var priced: String = str(cost.keys()[0])
	player.resources[priced] = 0
	var short := PlayerCommand.apply(pid, "build_ship", {"rom": 2, "with_sail": true})
	check_eq(str(short.reason), PlayerCommand.INSUFFICIENT_RESOURCES, "with a naust the cost is still checked")
	check(Workplace.is_built(player, PlayerConstants.LanghusSlot.SHIPBUILDER), "the naust stays when the ship is refused")
	_cleanup(grid)


func _test_legacy_facilities() -> void:
	var grid := _founded()
	var pid := _id(0)
	var saved: Dictionary = SaveSystem._serialize_game_state()
	saved.family_states[pid].erase("built_workplaces")
	GameState.get_player(pid).built_workplaces.clear()
	GameState.apply_loaded_state(saved)
	var loaded := GameState.get_player(pid)
	check(Workplace.is_built(loaded, "SlotFarmer"), "an old farm keeps its field")
	check(Workplace.is_built(loaded, "SlotShipbuilder"), "an old farm keeps its naust")
	check(not Workplace.is_built(loaded, "SlotFarmer8"), "a closed farm is not granted")
	_cleanup(grid)


func _test_startup_does_not_starve() -> void:
	for month in range(TurnClock.TICKS_PER_YEAR):
		var grid := _founded()
		var pid := _id(0)
		var player := GameState.get_player(pid)
		check_eq(player.get_resource(ResourceConstants.Id.CROPS), 5, "month %d starts with five crops" % month)
		check_eq(player.get_resource(ResourceConstants.Id.LUMBER), 0, "month %d starts without lumber" % month)
		check(player.is_slot_active(PlayerConstants.LanghusSlot.LUMBER), "month %d starts logging" % month)
		var alive := true
		for step in range(24):
			AiWorkplace.guard_startup(pid)
			GameState.economy.process_turn(month + step)
			if player.langhus_population < 1:
				alive = false
				break
		check(alive, "month %d still has its family after two years" % month)
		check(Workplace.is_built(player, "SlotFarmer"), "month %d planted the field" % month)
		check(player.is_slot_active("SlotFarmer"), "month %d works the field" % month)
		_cleanup(grid)


func _founded() -> WorldGrid:
	var grid := WorldGrid.new()
	add_child(grid)
	GameSession.create_ai_only_session(grid, 8)
	GameState.spawn_starter_boats()
	var sites := SettlementSite.packed_centers(grid)
	var landings := SettlementSite.open_landings(grid, sites[0])
	var ship: ShipUnit = GameState.get_player_ships(0)[0]
	var owner := GameState.get_player(_id(0))
	for dx in range(-1, 2):
		for dy in range(-1, 2):
			owner.exploration.reveal(grid, sites[0] + Vector2i(dx, dy), 0)
	owner.exploration.reveal(grid, landings[0], 1)
	ship.tile_pos = landings[0]
	check(PlayerCommand.apply(_id(0), "found_settlement", {"ship_id": ship.id, "center": sites[0]}).ok, "the farm exists")
	return grid


func _id(index: int) -> String:
	return GameState.get_player_id_at_index(index)


func _cleanup(grid: WorldGrid) -> void:
	GameState.clear_ships()
	GameSession.clear_tile_world()
	grid.free()
