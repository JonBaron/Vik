extends "res://tests/test_suite.gd"
## Longhouse level is the family cap. Upgrades spend five lumber and a full house refuses newcomers.


func _run_tests() -> void:
	_test_upgrade_cost()
	_test_full_house_blocks_marriage()
	_test_population_drop_keeps_level()
	_test_seekers_need_room()
	_test_legacy_level_follows_population()
	_test_ai_saves_lumber_for_the_house()


func _test_upgrade_cost() -> void:
	var grid := _founded_world()
	var pid := _id(0)
	var player := GameState.get_player(pid)
	check_eq(player.longhouse_level, 1, "founding leaves a level 1 house")
	player.resources[ResourceConstants.Id.LUMBER] = 4
	var short := PlayerCommand.apply(pid, "upgrade_longhouse")
	check(not short.ok, "four lumber does not raise the house")
	check_eq(str(short.reason), PlayerCommand.INSUFFICIENT_RESOURCES, "the reason is missing lumber")
	check_eq(player.get_resource(ResourceConstants.Id.LUMBER), 4, "a refusal keeps the lumber")
	check_eq(player.longhouse_level, 1, "a refusal keeps the level")
	player.resources[ResourceConstants.Id.LUMBER] = 5
	check(PlayerCommand.apply(pid, "upgrade_longhouse").ok, "five lumber raises 1 to 2")
	check_eq(player.longhouse_level, 2, "the house is level 2")
	check_eq(player.get_resource(ResourceConstants.Id.LUMBER), 0, "the five lumber were spent")
	player.resources[ResourceConstants.Id.LUMBER] = 5
	check(PlayerCommand.apply(pid, "upgrade_longhouse").ok, "five lumber raises 2 to 3")
	check_eq(player.longhouse_level, 3, "the house is level 3")
	check_eq(player.get_resource(ResourceConstants.Id.LUMBER), 0, "the second upgrade also costs five")
	var saved: Dictionary = SaveSystem._serialize_game_state()
	player.longhouse_level = 1
	GameState.apply_loaded_state(saved)
	check_eq(GameState.get_player(pid).longhouse_level, 3, "the level reloads")
	_cleanup(grid)


func _test_full_house_blocks_marriage() -> void:
	var matched := false
	for n in range(40):
		var open := _pair(n, 4)
		if int(open.serial) <= 2:
			continue
		matched = true
		var shut := _pair(n, 2)
		check_eq(int(shut.serial), 2, "a full house does not found another family")
		check(int(open.serial) > 2, "a free room allows the new household")
		break
	check(matched, "a free room allows the new household for some pair")


func _pair(n: int, level: int) -> Dictionary:
	var owner := Player.new("pair%d" % n)
	owner.settlement_founded = true
	owner.longhouse_level = level
	owner.langhus_population = 2
	owner.resources[ResourceConstants.Id.HONOR] = FamilyDemographics.NEW_HOUSEHOLD_HONOR
	var year := TurnClock.TICKS_PER_YEAR
	var hers := Family.new()
	hers.family_id = "%s:w" % owner.id
	owner.families.append(hers)
	hers.add_person(-25 * year, "female", owner.id)
	var his := Family.new()
	his.family_id = "%s:m" % owner.id
	owner.families.append(his)
	his.add_person(-27 * year, "male", owner.id)
	owner.family_serial = 2
	for y in range(1, 26):
		FamilyDemographics.advance([owner], y * year, {})
	return {"population": owner.langhus_population, "serial": owner.family_serial}


func _test_population_drop_keeps_level() -> void:
	var owner := Player.new("elder")
	owner.settlement_founded = true
	owner.longhouse_level = 2
	owner.langhus_population = 2
	owner.sync_families()
	var year := TurnClock.TICKS_PER_YEAR
	owner.families[1].family_id = "elder:old"
	owner.families[1].people.clear()
	owner.families[1].add_person(-100 * year, "male", owner.id)
	FamilyDemographics.advance([owner], year, {})
	check(owner.langhus_population < 2, "the empty house is gone")
	check_eq(owner.longhouse_level, 2, "a smaller population does not lower the house")


func _test_seekers_need_room() -> void:
	var grid := _founded_world()
	var pid := _id(0)
	var player := GameState.get_player(pid)
	player.longhouse_level = 1
	player.langhus_population = 1
	player.sync_families()
	player.resources[ResourceConstants.Id.LUMBER] = 8
	player.resources[ResourceConstants.Id.HONOR] = FamilyDemographics.NEW_HOUSEHOLD_HONOR
	player.resources[ResourceConstants.Id.CROPS] = 20
	var ev := WorkSeekersEvent.generate(pid)
	var lumber_before := player.get_resource(ResourceConstants.Id.LUMBER)
	WorkSeekersEvent.apply(pid, ev, "yes")
	check_eq(player.langhus_population, 1, "seekers are turned away from a full house")
	check_eq(player.get_resource(ResourceConstants.Id.LUMBER), lumber_before, "a refused seeker is not paid")
	player.longhouse_level = 2
	WorkSeekersEvent.apply(pid, ev, "yes")
	check_eq(player.langhus_population, 2, "seekers join when there is room, food and honor")
	_cleanup(grid)


func _test_legacy_level_follows_population() -> void:
	var grid := _founded_world()
	var pid := _id(0)
	var player := GameState.get_player(pid)
	player.langhus_population = 4
	player.sync_families()
	var saved: Dictionary = SaveSystem._serialize_game_state()
	saved.family_states[pid].erase("longhouse_level")
	player.longhouse_level = 1
	player.langhus_population = 1
	GameState.apply_loaded_state(saved)
	var loaded := GameState.get_player(pid)
	check_eq(loaded.langhus_population, 4, "the old population is kept")
	check_eq(loaded.longhouse_level, 4, "an old founded farm is at least as large as its families")
	check_eq(loaded.families.size(), 4, "no family is dropped")
	_cleanup(grid)


func _test_ai_saves_lumber_for_the_house() -> void:
	var grid := _founded_world()
	var pid := _id(0)
	var player := GameState.get_player(pid)
	player.resources[ResourceConstants.Id.HONOR] = FamilyDemographics.NEW_HOUSEHOLD_HONOR
	player.resources[ResourceConstants.Id.CROPS] = 3
	player.resources[ResourceConstants.Id.LUMBER] = 5
	AiHousing.consider(pid)
	check_eq(player.longhouse_level, 1, "a thin food reserve does not spend the lumber")
	check_eq(player.get_resource(ResourceConstants.Id.LUMBER), 5, "the lumber stays while food is short")
	player.resources[ResourceConstants.Id.CROPS] = 8
	AiHousing.consider(pid)
	check_eq(player.longhouse_level, 2, "enough food and lumber raises the house")
	check_eq(player.get_resource(ResourceConstants.Id.LUMBER), 0, "the upgrade spent the five lumber")
	player.resources[ResourceConstants.Id.LUMBER] = 0
	player.resources[ResourceConstants.Id.CROPS] = 12
	player.langhus_population = 2
	player.sync_families()
	AiHousing.consider(pid)
	check(player.is_slot_active(PlayerConstants.LanghusSlot.LUMBER), "the family cuts lumber for the next level")
	_cleanup(grid)


func _founded_world() -> WorldGrid:
	var grid := WorldGrid.new()
	add_child(grid)
	GameSession.create_ai_only_session(grid, 4)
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
