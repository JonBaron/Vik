extends "res://tests/test_suite.gd"
## Authoritative ship class, sail cost, speed and save/load (#116).


func _run_tests() -> void:
	_test_rowboat_vs_sailship_class()
	_test_cost_uses_sail_not_cloth()
	_test_speed_and_radius()
	_test_build_mounts_sails()
	_test_save_load_and_legacy()


func _test_rowboat_vs_sailship_class() -> void:
	check(ShipUnit.is_rowboat_rom(1), "1 rom is a rowboat hull")
	check(ShipUnit.is_rowboat_rom(2), "2 rom is a rowboat hull")
	check(not ShipUnit.is_rowboat_rom(3), "3 rom is a sailship hull")
	check_eq(ShipUnit.sail_units_for(2), 0, "rowboats need no sail units")
	check_eq(ShipUnit.sail_units_for(3), 18, "3 rom × 6 sail units")
	var bare := ShipUnit.new(1, "Bare", 4)
	check(bare.is_rowboat(), "unrigged 4-rom still rows")
	bare.mount_full_rig()
	check(not bare.is_rowboat(), "mounted 4-rom is a sailship")
	check_eq(bare.mounted_sails, 24, "4 rom × 6 sails mounted")


func _test_cost_uses_sail_not_cloth() -> void:
	var row := BuildingConstants.get_ship_cost(2, true)
	check(not row.has("cloth"), "rowboat cost has no cloth")
	check(not row.has(ResourceConstants.Id.SAIL), "rowboat cost has no sail")
	check_eq(int(row.get("planks", 0)), 16, "hull planks 8×2")
	var sail := BuildingConstants.get_ship_cost(3, true)
	check(not sail.has("cloth"), "sailship cost has no cloth")
	check_eq(int(sail.get(ResourceConstants.Id.SAIL, 0)), 18, "sailship pays 6 sails per rom")
	check(BuildingConstants.ship_wants_rig(3, true), "3-rom with sail wants a rig")
	check(not BuildingConstants.ship_wants_rig(2, true), "2-rom never wants a rig")
	var hull_only := BuildingConstants.get_ship_cost(4, false)
	check(not hull_only.has(ResourceConstants.Id.SAIL), "with_sail false skips sails")


func _test_speed_and_radius() -> void:
	var row := ShipUnit.new(2, "Faering", 1)
	check_eq(row.tiles_per_turn(false), 6.0, "lone færing keeps sail speed")
	check_eq(row.tiles_per_turn(true), 3.0, "rowboat slows once a sailship exists")
	row.task = ShipUnit.TASK_SEEK
	check_eq(row.tiles_per_turn(true), 6.0, "seeking always uses sail speed")
	var big := ShipUnit.new(3, "Knarr", 4)
	big.mount_full_rig()
	check_eq(big.tiles_per_turn(false), 6.0, "sailship covers 6 tiles/month")
	check_eq(ShipUnit.ROWBOAT_LOCAL_RADIUS, 8, "rowboat local radius matches fishing band")
	var bare := ShipUnit.new(1, "Bare", 4)
	check_eq(bare.tiles_per_turn(true), 3.0, "unrigged hull rows at row speed when fleet has a sailship")


func _test_build_mounts_sails() -> void:
	var grid := WorldGrid.new()
	add_child(grid)
	GameSession.create_ai_only_session(grid, 21)
	GameState.spawn_starter_boats()
	_establish(grid)
	var player_id := GameState.get_player_id_at_index(0)
	var player := GameState.get_player(player_id)
	player.langhus_population = 12
	player.built_workplaces[PlayerConstants.LanghusSlot.SHIPBUILDER] = true
	for family in player.get_families():
		family.ensure_people(player_id, GameState.tick_count)
	var cost := BuildingConstants.get_ship_cost(3, true)
	# Extra stock so auto-loaded trade cargo cannot dip below the build cost.
	for rid in cost:
		player.resources[str(rid)] = int(cost[rid]) + 40
	player.resources[ResourceConstants.Id.HONOR] = BuildingConstants.ship_honor_threshold(3)
	# Dock the starter so a berth and crew are free for the new hull.
	for ship in GameState.get_player_ships(0):
		ship.docked = true
		ship.tile_pos = Vector2i(-1, -1)
		FamilyCrew.release(ship)
	var before_ships := GameState.ships.size()
	var attempt := PlayerCommand.apply(player_id, "build_ship", {"rom": 3, "with_sail": true})
	check(attempt.ok, "sailship builds (%s)" % str(attempt.get("reason", "")))
	if not attempt.ok:
		GameState.clear_ships()
		GameSession.clear_tile_world()
		return
	for _month in BuildingConstants.ship_build_turns(3):
		GameState.advance_ship_projects()
	check_eq(GameState.ships.size(), before_ships + 1, "one ship added")
	check(player.get_resource(ResourceConstants.Id.SAIL) <= 40, "sail stock was spent on the rig")
	var built: ShipUnit = null
	for ship in GameState.get_player_ships(0):
		if ship.rom == 3:
			built = ship
			break
	check(built != null, "found the 3-rom ship")
	if built:
		check(built.has_rig, "new sailship has a rig")
		check_eq(built.mounted_sails, 18, "sails are mounted on the ship")
		check(not built.is_rowboat(), "3-rom with rig is not a rowboat")
	var row_cost := BuildingConstants.get_ship_cost(2, true)
	for rid in row_cost:
		player.resources[rid] = int(row_cost[rid]) + player.get_resource(rid)
	check(GameState.perform_action(player_id, "build_ship", {"rom": 2, "with_sail": true}), "rowboat builds")
	for _month in BuildingConstants.ship_build_turns(2):
		GameState.advance_ship_projects()
	var rowboat: ShipUnit = null
	for ship in GameState.get_player_ships(0):
		if ship.rom == 2 and not ship.has_rig:
			rowboat = ship
			break
	check(rowboat != null and not rowboat.has_rig and rowboat.mounted_sails == 0, "paid rowboat has no mast")
	GameState.clear_ships()
	GameSession.clear_tile_world()


func _test_save_load_and_legacy() -> void:
	var modern := ShipUnit.new(9, "Modern", 4)
	modern.mount_full_rig()
	modern.tile_pos = Vector2i(3, 4)
	var roundtrip := ShipUnit.from_dict(modern.to_dict())
	check(roundtrip.has_rig, "rig survives save")
	check_eq(roundtrip.mounted_sails, 24, "mounted sails survive save")
	var legacy := {
		"id": 10, "name": "Old", "rom": 4, "tile_pos": [1, 2], "look": {},
	}
	var upgraded := ShipUnit.from_dict(legacy)
	check(upgraded.has_rig, "legacy 4-rom is treated as already rigged")
	check_eq(upgraded.mounted_sails, 24, "legacy sailship gets a full sail set")
	var legacy_faering := ShipUnit.from_dict({"id": 11, "name": "OldFaering", "rom": 1, "tile_pos": [0, 0], "look": {}})
	check(not legacy_faering.has_rig, "legacy færing stays unrigged")
	check_eq(legacy_faering.mounted_sails, 0, "legacy færing has no sails")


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
