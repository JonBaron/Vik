extends "res://tests/test_suite.gd"
## Scrap a docked own ship: 40% hull refund, full sail return, gifts yield nothing (#118).


func _run_tests() -> void:
	_test_refund_math()
	_test_gift_returns_nothing()
	_test_scrap_paid_ship()
	_test_rejects_away_and_foreign()
	_test_no_positive_loop()
	_test_save_load_investment()


func _test_refund_math() -> void:
	var unit := ShipUnit.new(1, "Paid", 4)
	unit.record_hull_investment({"planks": 32, "iron": 24, "ship_parts": 16})
	unit.mount_full_rig()
	var refund := unit.scrap_refund()
	check_eq(int(refund.get("planks", 0)), 12, "40% of 32 planks")
	check_eq(int(refund.get("iron", 0)), 9, "40% of 24 iron")
	check_eq(int(refund.get("ship_parts", 0)), 6, "40% of 16 ship_parts")
	check_eq(int(refund.get(ResourceConstants.Id.SAIL, 0)), 24, "all mounted sails return")


func _test_gift_returns_nothing() -> void:
	var gift := ShipUnit.new(2, "Gift", 1)
	gift.is_gift = true
	gift.hull_invested = {"planks": 8, "iron": 6, "ship_parts": 4}
	var refund := gift.scrap_refund()
	check(refund.is_empty(), "gift scrap returns no hull materials")
	gift.mounted_sails = 3
	refund = gift.scrap_refund()
	check_eq(int(refund.get(ResourceConstants.Id.SAIL, 0)), 3, "gift still returns mounted sails")
	check(not refund.has("planks"), "gift hull stays unrecovered")


func _test_scrap_paid_ship() -> void:
	var grid := WorldGrid.new()
	add_child(grid)
	GameSession.create_ai_only_session(grid, 33)
	GameState.spawn_starter_boats()
	_establish(grid)
	var player_id := GameState.get_player_id_at_index(0)
	var player := GameState.get_player(player_id)
	player.langhus_population = 12
	player.built_workplaces[PlayerConstants.LanghusSlot.SHIPBUILDER] = true
	for family in player.get_families():
		family.ensure_people(player_id, GameState.tick_count)
	var cost := BuildingConstants.get_ship_cost(3, true)
	for rid in cost:
		player.resources[str(rid)] = int(cost[rid]) + 40
	player.resources[ResourceConstants.Id.HONOR] = BuildingConstants.ship_honor_threshold(3)
	for ship in GameState.get_player_ships(0):
		ship.docked = true
		ship.tile_pos = Vector2i(-1, -1)
		FamilyCrew.release(ship)
	check(GameState.perform_action(player_id, "build_ship", {"rom": 3, "with_sail": true}), "build sailship to scrap")
	for _month in BuildingConstants.ship_build_turns(3):
		GameState.advance_ship_projects()
	var built: ShipUnit = null
	for ship in GameState.get_player_ships(0):
		if ship.rom == 3 and ship.has_rig:
			built = ship
			break
	check(built != null, "found paid sailship")
	if built == null:
		_cleanup()
		return
	built.docked = true
	built.tile_pos = Vector2i(-1, -1)
	FamilyCrew.release(built)
	built.cargo = {"fish": 5, "planks": 2}
	var before_fish := player.get_resource("fish")
	var before_planks := player.get_resource("planks")
	var before_sails := player.get_resource(ResourceConstants.Id.SAIL)
	var before_ships := GameState.ships.size()
	var result := PlayerCommand.apply(player_id, "scrap_ship", {"ship_id": built.id})
	check(result.ok, "scrap succeeds (%s)" % str(result.get("reason", "")))
	check_eq(GameState.ships.size(), before_ships - 1, "ship removed from fleet")
	check(GameState.get_ship(built.id) == null, "scrapped id is gone")
	check_eq(player.get_resource("fish"), before_fish + 5, "cargo fish unloaded")
	check_eq(player.get_resource("planks"), before_planks + 2 + 9, "cargo planks + 40% of 24 hull planks")
	check_eq(player.get_resource(ResourceConstants.Id.SAIL), before_sails + 18, "mounted sails returned")
	_cleanup()


func _test_rejects_away_and_foreign() -> void:
	var grid := WorldGrid.new()
	add_child(grid)
	GameSession.create_ai_only_session(grid, 34)
	GameState.spawn_starter_boats()
	_establish(grid)
	var player_id := GameState.get_player_id_at_index(0)
	var ships := GameState.get_player_ships(0)
	check(not ships.is_empty(), "has a starter ship")
	if ships.is_empty():
		_cleanup()
		return
	var unit: ShipUnit = ships[0]
	unit.docked = false
	check_eq(PlayerCommand.apply(player_id, "scrap_ship", {"ship_id": unit.id}).reason,
		PlayerCommand.UNAVAILABLE, "cannot scrap a ship at sea")
	unit.docked = true
	var other_id := GameState.get_player_id_at_index(1)
	check_eq(PlayerCommand.apply(other_id, "scrap_ship", {"ship_id": unit.id}).reason,
		PlayerCommand.INVALID_OWNER, "cannot scrap another player's ship")
	check(GameState.get_ship(unit.id) == unit, "rejected scrap keeps the ship")
	# Gift scrap: allowed, but no hull refund.
	var before := GameState.get_player(player_id).resources.duplicate()
	check(GameState.perform_action(player_id, "scrap_ship", {"ship_id": unit.id}), "gift can be scrapped")
	check(GameState.get_ship(unit.id) == null, "gift removed")
	for rid in ["planks", "iron", "ship_parts"]:
		check_eq(GameState.get_player(player_id).get_resource(rid), int(before.get(rid, 0)),
			"gift scrap adds no %s" % rid)
	_cleanup()


func _test_no_positive_loop() -> void:
	var cost := BuildingConstants.get_ship_cost(4, false)
	var unit := ShipUnit.new(9, "Loop", 4)
	unit.record_hull_investment(cost)
	var refund := unit.scrap_refund()
	for rid in cost:
		var paid := int(cost[rid])
		var got := int(refund.get(rid, 0))
		check_eq(got, int(floor(float(paid) * BuildingConstants.SCRAP_HULL_FRACTION)),
			"%s scrap is 40%% floor" % rid)
		check(got < paid, "%s scrap is a loss" % rid)


func _test_save_load_investment() -> void:
	var unit := ShipUnit.new(11, "Saved", 3)
	unit.record_hull_investment({"planks": 24, "iron": 18, "ship_parts": 12})
	unit.mount_full_rig()
	var roundtrip := ShipUnit.from_dict(unit.to_dict())
	check(not roundtrip.is_gift, "paid ship is not a gift after load")
	check_eq(int(roundtrip.hull_invested.get("planks", 0)), 24, "hull investment survives save")
	check_eq(int(roundtrip.scrap_refund().get(ResourceConstants.Id.SAIL, 0)), 18, "sails survive for scrap")
	var legacy := ShipUnit.from_dict({"id": 12, "name": "Old", "rom": 4, "tile_pos": [0, 0], "look": {}, "has_rig": true, "mounted_sails": 24})
	check(not legacy.is_gift, "legacy sailship is not treated as a gift")
	check_eq(int(legacy.hull_invested.get("planks", 0)), 32, "legacy hull assumed from rom cost")
	var legacy_gift := ShipUnit.from_dict({"id": 13, "name": "OldGift", "rom": 1, "tile_pos": [0, 0], "look": {}, "has_rig": false})
	check(legacy_gift.is_gift, "legacy færing without investment is a gift")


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


func _cleanup() -> void:
	GameState.clear_ships()
	GameSession.clear_tile_world()
