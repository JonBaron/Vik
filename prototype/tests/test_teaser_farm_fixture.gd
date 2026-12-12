extends "res://tests/test_suite.gd"
## Run: godot --headless --path prototype res://tests/test_runner.tscn -- res://tests/test_teaser_farm_fixture.gd


func _run_tests() -> void:
	_test_fixture_builds_developed_farm()
	_test_new_game_does_not_inherit_teaser()


func _test_fixture_builds_developed_farm() -> void:
	var grid := _founded_world()
	var pid := _id(0)
	var player := GameState.get_player(pid)
	check_eq(player.longhouse_level, 1, "founding starts at level 1")
	check(TeaserFarmFixture.apply(pid), "teaser fixture applies")
	check_eq(player.longhouse_level, TeaserFarmFixture.TARGET_LEVEL, "teaser house is level 5")
	check_eq(player.langhus_population, TeaserFarmFixture.TARGET_FAMILIES, "teaser has five families")
	check_eq(player.families.size(), TeaserFarmFixture.TARGET_FAMILIES, "families stay in sync")
	for slot_id in TeaserFarmFixture.BUILT_SLOTS:
		check(Workplace.is_built(player, slot_id), "%s is built for the teaser" % slot_id)
	check(player.is_slot_active("SlotLumber"), "logging is staffed")
	check(player.is_slot_active("SlotFarmer"), "the field is staffed")
	check(player.is_slot_active("SlotHearder"), "the sheepfold is staffed")
	check(player.is_slot_active("SlotSmith"), "the smithy is staffed")
	check(not player.is_slot_active("SlotCarpenter"), "carpenter stays empty but visible")
	check(not player.is_slot_active("SlotShipbuilder"), "naust stays empty but visible")
	check(player.active_langhus_slots.size() <= player.langhus_population,
		"staffing never exceeds families")
	var plan := SettlementWorkView.building_plan(0, player)
	var workplaces := {}
	for item in plan:
		workplaces[item.workplace] = true
	check(workplaces.has("farm"), "plan shows the field")
	check(workplaces.has("sheep"), "plan shows the sheepfold")
	check(workplaces.has("forest"), "plan shows logging")
	check(workplaces.has("carpenter"), "plan shows the carpenter")
	check(workplaces.has("smithy"), "plan shows the smithy")
	check(workplaces.has("boatwright"), "plan shows the naust")
	var house_len := 0.0
	for item in plan:
		if item.workplace == SettlementWorkView.LONGHOUSE_WORKPLACE:
			house_len = float(item.overrides.length)
	check_eq(house_len, LonghouseAppearance.length_for_level(5), "building plan uses level-5 length")
	_cleanup(grid)


func _test_new_game_does_not_inherit_teaser() -> void:
	var teaser_grid := _founded_world()
	var teaser_id := _id(0)
	check(TeaserFarmFixture.apply(teaser_id), "teaser fixture for isolation check")
	check_eq(GameState.get_player(teaser_id).langhus_population, 5, "teaser left five families")
	GameState.clear_ships()
	GameSession.players.clear()
	GameSession.clear_tile_world()
	teaser_grid.free()
	GameState.players.rebuild_from_session()

	var grid := WorldGrid.new()
	add_child(grid)
	GameSession.create_ai_only_session(grid, 4)
	GameState.spawn_starter_boats()
	var pid := _id(0)
	var player := GameState.get_player(pid)
	check(not player.settlement_founded, "new session has not founded yet")
	check_eq(player.langhus_population, SettlementEconomy.START_FAMILIES, "new game starts with one family")
	check_eq(player.longhouse_level, 0, "no longhouse until founding")
	check(player.built_workplaces.is_empty(), "no workplaces carried over from teaser")
	var ships: Array = GameState.get_player_ships(0)
	check(not ships.is_empty(), "starter boat exists")
	check_eq(int(ships[0].cargo.get(ResourceConstants.Id.CROPS, 0)), FoundingService.START_CROPS,
		"starter hold still has five crops")
	check_eq(int(ships[0].cargo.get(ResourceConstants.Id.LUMBER, 0)), FoundingService.HOUSE_LUMBER,
		"starter hold still has five lumber")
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
	check(PlayerCommand.apply(_id(0), "found_settlement", {
		"ship_id": ship.id, "center": sites[0]
	}).ok, "the farm exists")
	return grid


func _id(index: int) -> String:
	return GameState.get_player_id_at_index(index)


func _cleanup(grid: WorldGrid) -> void:
	GameState.clear_ships()
	GameSession.clear_tile_world()
	grid.free()
