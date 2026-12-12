extends "res://tests/test_suite.gd"
## First farm: everyone starts at sea, one shared command founds a seen coastal site, and a
## rejection changes nothing. Old saves that already have a farm stay founded.


func _run_tests() -> void:
	_test_edge_starts_are_deterministic()
	_test_start_hold()
	_test_unknown_site_leaks_nothing()
	_test_rejection_and_competition()
	_test_save_roundtrip()
	_test_established_farm_keeps_working()
	await _test_same_seed_same_course()
	await _test_someone_founds()


func _test_edge_starts_are_deterministic() -> void:
	var grid := _fresh_grid(7)
	var first := SettlementSite.edge_starts(grid, 4, 7)
	var second := SettlementSite.edge_starts(grid, 4, 7)
	check_eq(first, second, "edge starts depend only on the seed")
	check_eq(first.size(), 4, "one start per player")
	grid.free()


func _test_start_hold() -> void:
	var grid := _session(4)
	GameState.spawn_starter_boats()
	for i in GameSession.players.size():
		var owner := GameState.get_player(_id(i))
		var ship: ShipUnit = GameState.get_player_ships(i)[0]
		check_eq(owner.get_resource(ResourceConstants.Id.CROPS), 0, "player %d has no crops on land" % i)
		check_eq(owner.get_resource(ResourceConstants.Id.LUMBER), 0, "player %d has no lumber on land" % i)
		check_eq(owner.get_resource(ResourceConstants.Id.HONOR), 0, "player %d starts without honor" % i)
		check_eq(int(ship.cargo.get(ResourceConstants.Id.CROPS, 0)), FoundingService.START_CROPS, "player %d carries the start crops" % i)
		check_eq(int(ship.cargo.get(ResourceConstants.Id.LUMBER, 0)), FoundingService.HOUSE_LUMBER, "player %d carries the house lumber" % i)
		check_eq(ship.cargo_total(), ship.cargo_capacity, "the start hold fills the færing")
		check_eq(owner.longhouse_level, 0, "player %d has no house yet" % i)
	var seeker_ship: ShipUnit = GameState.get_player_ships(0)[0]
	seeker_ship.cargo[ResourceConstants.Id.LUMBER] = FoundingService.HOUSE_LUMBER - 1
	var sites := SettlementSite.packed_centers(grid)
	var landings := SettlementSite.open_landings(grid, sites[0])
	_see(0, sites[0], landings[0])
	seeker_ship.tile_pos = landings[0]
	var crops_aboard := int(seeker_ship.cargo.get(ResourceConstants.Id.CROPS, 0))
	var result := PlayerCommand.apply(_id(0), "found_settlement", {"ship_id": seeker_ship.id, "center": sites[0]})
	check(not result.ok, "founding without the house lumber is refused")
	check_eq(str(result.reason), PlayerCommand.INSUFFICIENT_RESOURCES, "the reason is missing lumber")
	check(not GameState.get_player(_id(0)).settlement_founded, "missing lumber does not found")
	check_eq(int(seeker_ship.cargo.get(ResourceConstants.Id.CROPS, 0)), crops_aboard, "a refusal keeps the crops aboard")
	check_eq(int(seeker_ship.cargo.get(ResourceConstants.Id.LUMBER, 0)), FoundingService.HOUSE_LUMBER - 1, "a refusal keeps the short lumber")
	check_eq(GameState.get_player(_id(0)).longhouse_level, 0, "a refusal does not raise the house")
	check_eq(grid.get_settlement_tile(0), Vector2i(-1, -1), "a refusal does not place the farm")
	seeker_ship.cargo.erase(ResourceConstants.Id.LUMBER)
	GameState.get_player(_id(0)).resources[ResourceConstants.Id.CROPS] = 8
	GameState.founding.migrate_old_seeking_holds()
	check_eq(int(seeker_ship.cargo.get(ResourceConstants.Id.CROPS, 0)), FoundingService.START_CROPS, "an old seeking hold becomes the start crops")
	check_eq(int(seeker_ship.cargo.get(ResourceConstants.Id.LUMBER, 0)), FoundingService.HOUSE_LUMBER, "an old seeking hold gains the house lumber")
	check_eq(GameState.get_player(_id(0)).get_resource(ResourceConstants.Id.CROPS), 0, "the old land store is cleared")
	_cleanup(grid)


func _test_unknown_site_leaks_nothing() -> void:
	var grid := _session(11)
	GameState.spawn_starter_boats()
	var owner := GameState.get_player(GameState.get_player_id_at_index(0))
	var before := owner.exploration.discovered_count()
	var ship: ShipUnit = GameState.ships[0]
	var hidden := Vector2i(grid.grid_size / 2, grid.grid_size / 2)
	var result := PlayerCommand.apply(owner.id, "found_settlement", {"ship_id": ship.id, "center": hidden})
	check(not result.ok, "an unseen site is refused")
	check_eq(str(result.reason), SettlementSite.UNKNOWN, "the refusal does not describe the unseen coast")
	check_eq(owner.exploration.discovered_count(), before, "the refusal adds no tiles")
	check(not owner.settlement_founded, "still seeking")
	check_eq(int(ship.cargo.get(ResourceConstants.Id.LUMBER, 0)), FoundingService.HOUSE_LUMBER, "an unseen site spends no lumber")
	check_eq(ship.tile_pos, GameState.ships[0].tile_pos, "the ship stays")
	_cleanup(grid)


func _test_rejection_and_competition() -> void:
	var grid := _session(3)
	GameState.spawn_starter_boats()
	var sites := SettlementSite.packed_centers(grid)
	check(sites.size() >= 2, "the map has two sites")
	if sites.size() < 2:
		_cleanup(grid)
		return
	var center: Vector2i = sites[0]
	var landings := SettlementSite.open_landings(grid, center)
	check(not landings.is_empty(), "the site has a landing")
	var first: ShipUnit = GameState.get_player_ships(0)[0]
	var second: ShipUnit = GameState.get_player_ships(1)[0]
	var away := first.tile_pos
	var cargo_before: int = int(second.cargo.get(ResourceConstants.Id.CROPS, 0))
	var people_before := _people(1)
	_see(0, center, landings[0])
	var result := PlayerCommand.apply(_id(0), "found_settlement", {"ship_id": first.id, "center": center})
	check(not result.ok, "a ship that is not at the shore cannot found")
	check_eq(str(result.reason), SettlementSite.SHIP_ABSENT, "the reason is that the ship is absent")
	check_eq(grid.get_settlement_tile(0), Vector2i(-1, -1), "a refusal does not place the farm")
	check_eq(first.tile_pos, away, "a refusal does not move the ship")

	first.tile_pos = landings[0]
	var families_before := GameState.get_player(_id(0)).families.size()
	var member := _member_ids(0)
	var ships_before := GameState.ships.size()
	var ship_id := first.id
	check_eq(GameState.get_player(_id(0)).longhouse_level, 0, "the house is level 0 before founding")
	result = PlayerCommand.apply(_id(0), "found_settlement", {"ship_id": first.id, "center": center})
	check(bool(result.ok), "the ship at the shore founds (%s)" % str(result.reason))
	var founder := GameState.get_player(_id(0))
	check(founder.settlement_founded, "the player is established")
	check_eq(founder.founded_tick, GameState.tick_count, "the founding turn is recorded")
	check_eq(founder.langhus_population, SettlementEconomy.START_FAMILIES, "the same family, no new people")
	check_eq(founder.families.size(), families_before, "no extra household")
	check_eq(_member_ids(0), member, "the same people")
	check_eq(founder.longhouse_level, 1, "the first house is level 1")
	check_eq(first.id, ship_id, "the same ship stays")
	check(founder.is_slot_active(PlayerConstants.LanghusSlot.LUMBER), "logging is the first workplace")
	check(not founder.is_slot_active(PlayerConstants.LanghusSlot.FARMER), "the field is not free")
	check_eq(grid.get_terrain_at(center), Tiles.Farmland.Id, "the center becomes farmland")
	check(first.docked, "the start ship is the farm's first boat")
	check_eq(GameState.ships.size(), ships_before, "no free extra ship")
	check_eq(int(first.cargo.get(ResourceConstants.Id.CROPS, 0)), 0, "provisions were unloaded")
	check_eq(int(first.cargo.get(ResourceConstants.Id.LUMBER, 0)), 0, "the house lumber was spent from the hold")
	check_eq(founder.get_resource(ResourceConstants.Id.CROPS), FoundingService.START_CROPS, "the start crops are in the farm store")
	check_eq(founder.get_resource(ResourceConstants.Id.LUMBER), 0, "the house lumber is not stored on land")
	check_eq(founder.get_resource(ResourceConstants.Id.HONOR), 0, "founding grants no honor")
	var crops_after: int = founder.get_resource(ResourceConstants.Id.CROPS)
	result = PlayerCommand.apply(_id(0), "found_settlement", {"ship_id": first.id, "center": center})
	check(not result.ok, "a second founding is refused")
	check_eq(str(result.reason), PlayerCommand.DUPLICATE, "the reason is duplicate")
	check_eq(founder.get_resource(ResourceConstants.Id.CROPS), crops_after, "a repeated command adds no crops")
	check_eq(founder.longhouse_level, 1, "a repeated command does not change the house")
	check_eq(GameState.ships.size(), ships_before, "a repeated command adds no ship")

	_see(1, center, landings[0])
	second.tile_pos = landings[0]
	result = PlayerCommand.apply(_id(1), "found_settlement", {"ship_id": second.id, "center": center})
	check(not result.ok, "the taken site is refused")
	check(str(result.reason) in [SettlementSite.OCCUPIED, SettlementSite.TOO_CLOSE], "the reason is that the site is taken")
	check(not GameState.get_player(_id(1)).settlement_founded, "the loser is still seeking")
	check_eq(int(second.cargo.get(ResourceConstants.Id.CROPS, 0)), cargo_before, "the loser's cargo is untouched")
	check_eq(int(second.cargo.get(ResourceConstants.Id.LUMBER, 0)), FoundingService.HOUSE_LUMBER, "the loser's lumber is untouched")
	var foreign := PlayerCommand.apply(_id(1), "found_settlement", {"ship_id": first.id, "center": sites[1]})
	check(not foreign.ok, "another player's ship cannot found")
	check_eq(str(foreign.reason), PlayerCommand.INVALID_OWNER, "the reason is that the ship is not theirs")
	check_eq(int(second.cargo.get(ResourceConstants.Id.LUMBER, 0)), FoundingService.HOUSE_LUMBER, "a foreign ship spends nothing")
	check_eq(_people(1), people_before, "the loser's family is untouched")
	check_eq(grid.get_settlement_tile(1), Vector2i(-1, -1), "the loser gets no farm")

	var other: Vector2i = sites[1]
	var other_landings := SettlementSite.open_landings(grid, other)
	_see(1, other, other_landings[0])
	second.tile_pos = other_landings[0]
	result = PlayerCommand.apply(_id(1), "found_settlement", {"ship_id": second.id, "center": other})
	check(bool(result.ok), "the loser founds a different site (%s)" % str(result.reason))
	_cleanup(grid)


func _test_save_roundtrip() -> void:
	var grid := _session(5)
	GameState.spawn_starter_boats()
	var owner := GameState.get_player(_id(0))
	owner.note_site_rejection(Vector2i(4, 4), SettlementSite.TOO_STEEP)
	var saved: Dictionary = SaveSystem._serialize_game_state()
	check(saved.family_states[_id(0)].founded == false, "a new save records seeking")
	owner.settlement_founded = true
	owner.founded_tick = 9
	owner.rejected_sites.clear()
	GameState.apply_loaded_state(saved)
	owner = GameState.get_player(_id(0))
	check(not owner.settlement_founded, "loading a seeking save stays at sea")
	check_eq(owner.founded_tick, -1, "a seeker has no founding turn")
	check(Vector2i(4, 4) in owner.rejected_sites, "rejected sites are kept")

	var sites := SettlementSite.packed_centers(grid)
	var landings := SettlementSite.open_landings(grid, sites[0])
	var ship: ShipUnit = GameState.get_player_ships(0)[0]
	_see(0, sites[0], landings[0])
	ship.tile_pos = landings[0]
	ship.docked = false
	check(GameState.perform_action(_id(0), "found_settlement", {"ship_id": ship.id, "center": sites[0]}), "found before saving")
	saved = SaveSystem._serialize_game_state()
	owner.settlement_founded = false
	owner.founded_tick = -1
	GameState.apply_loaded_state(saved)
	owner = GameState.get_player(_id(0))
	check(owner.settlement_founded, "loading a founded save stays founded")
	check(owner.founded_tick >= 0, "the founding turn is kept")
	check_eq(owner.longhouse_level, 1, "the house level is kept")

	saved.family_states[_id(0)].erase("founded")
	saved.family_states[_id(0)].erase("founded_tick")
	owner.settlement_founded = true
	owner.founded_tick = 0
	GameState.apply_loaded_state(saved)
	check(GameState.get_player(_id(0)).settlement_founded, "an old save without the flag stays founded")
	_cleanup(grid)


func _test_established_farm_keeps_working() -> void:
	var grid := _session(9)
	GameState.spawn_starter_boats()
	var sites := SettlementSite.packed_centers(grid)
	var landings := SettlementSite.open_landings(grid, sites[0])
	var ship: ShipUnit = GameState.get_player_ships(0)[0]
	_see(0, sites[0], landings[0])
	ship.tile_pos = landings[0]
	check(GameState.perform_action(_id(0), "found_settlement", {"ship_id": ship.id, "center": sites[0]}), "one player founds")
	var founded := GameState.get_player(_id(0))
	var seeker := GameState.get_player(_id(1))
	var seeker_ship: ShipUnit = GameState.get_player_ships(1)[0]
	var founded_crops := founded.get_resource(ResourceConstants.Id.CROPS)
	var founded_lumber := founded.get_resource(ResourceConstants.Id.LUMBER)
	var seeker_crops := seeker.get_resource(ResourceConstants.Id.CROPS) + int(seeker_ship.cargo.get(ResourceConstants.Id.CROPS, 0))
	var seeker_people := _people(1)
	GameState.economy.process_turn(GameState.tick_count)
	check(founded.get_resource(ResourceConstants.Id.LUMBER) > founded_lumber, "the founded farm logs")
	check(founded.get_resource(ResourceConstants.Id.CROPS) <= founded_crops, "the unbuilt field grows nothing")
	var seeker_after := seeker.get_resource(ResourceConstants.Id.CROPS) + int(seeker_ship.cargo.get(ResourceConstants.Id.CROPS, 0))
	check_eq(seeker_after, seeker_crops, "a ship at sea does not eat or harvest")
	check_eq(_people(1), seeker_people, "the family at sea is unchanged")
	check(not seeker.exploration.known_settlements().has(_id(0)), "the other player does not learn the new farm by magic")
	check(not seeker.exploration.is_discovered(grid.get_settlement_tile(0)), "the other player has not seen the new farm")
	_cleanup(grid)


func _test_same_seed_same_course() -> void:
	var first := _positions_after(13, 5)
	var second := _positions_after(13, 5)
	check_eq(first, second, "the same seed sails the same course")
	await get_tree().process_frame


func _test_someone_founds() -> void:
	var sim := GameSimulation.new()
	sim.start(self, 1)
	sim.run(80)
	var founded := 0
	for row in sim.summary():
		if int(row.founded_tick) >= 0:
			founded += 1
	check(founded > 0, "someone founds within 80 turns (seed 1)")
	check(sim.violations.is_empty(), "engine rules hold while founding (%s)" % "; ".join(sim.violations.slice(0, 3)))
	sim.finish()
	await get_tree().process_frame


func _positions_after(world_seed: int, turns: int) -> Array:
	var sim := GameSimulation.new()
	sim.start(self, world_seed)
	sim.run(turns)
	var out: Array = []
	for unit in GameState.ships:
		if unit.is_outside:
			continue
		out.append([unit.home_player_index, unit.tile_pos.x, unit.tile_pos.y, unit.docked])
	out.sort()
	sim.finish()
	return out


func _see(index: int, center: Vector2i, landing: Vector2i) -> void:
	var owner := GameState.get_player(_id(index))
	var grid := GameState.world_grid as WorldGrid
	for dx in range(-1, 2):
		for dy in range(-1, 2):
			owner.exploration.reveal(grid, center + Vector2i(dx, dy), 0)
	owner.exploration.reveal(grid, landing, 1)


func _people(index: int) -> int:
	var total := 0
	for family in GameState.get_player(_id(index)).families:
		total += family.members.size()
	return total


func _member_ids(index: int) -> Array:
	var ids: Array = []
	for family in GameState.get_player(_id(index)).families:
		for person_id in family.members:
			ids.append(str(person_id))
	ids.sort()
	return ids


func _id(index: int) -> String:
	return GameState.get_player_id_at_index(index)


func _session(world_seed: int) -> WorldGrid:
	var grid := _fresh_grid(world_seed)
	add_child(grid)
	GameSession.create_ai_only_session(grid, world_seed)
	return grid


func _fresh_grid(world_seed: int) -> WorldGrid:
	var grid := WorldGrid.new()
	grid.set_grid_size(WorldGrid.DEFAULT_GRID_SIZE)
	grid.generate_world(world_seed, {}, maxi(1, (WorldGrid.DEFAULT_GRID_SIZE / 10) - 1))
	return grid


func _cleanup(_grid: WorldGrid) -> void:
	GameState.clear_ships()
	GameSession.clear_tile_world()
