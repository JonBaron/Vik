extends "res://tests/test_suite.gd"
## #167: Seeking ships keep one landing/frontier and do not treat the map rim as unexplored water.


func _run_tests() -> void:
	_test_map_edge_is_not_frontier()
	_test_explore_prefers_forward_coast()
	_test_holds_landing_instead_of_switching_sites()
	_test_blocked_landing_does_not_ping_pong()
	await _test_founding_within_first_winter()


func _test_map_edge_is_not_frontier() -> void:
	var knowledge := ExplorationKnowledge.new()
	# Fill every on-map neighbour of the rim tile so only off-map cells are "unseen".
	for dx in range(-1, 2):
		for dy in range(-1, 2):
			var n := Vector2i(0, 5) + Vector2i(dx, dy)
			if n.x < 0 or n.y < 0 or n.x >= 60 or n.y >= 60:
				continue
			knowledge._terrain[n] = Tiles.DeepSea.Id
	check(not SettlementSeeker._is_frontier(knowledge, Vector2i(0, 5), 60),
		"water on the map rim is not a frontier just because off-map neighbours are unseen")
	knowledge._terrain.erase(Vector2i(1, 5))
	check(SettlementSeeker._is_frontier(knowledge, Vector2i(0, 5), 60),
		"an on-map unknown neighbour still marks a frontier")


func _test_explore_prefers_forward_coast() -> void:
	var knowledge := ExplorationKnowledge.new()
	# Ship at (5,5) heading east. Both sides have one unknown on-map neighbour and one land tile.
	knowledge._terrain[Vector2i(5, 5)] = Tiles.Coast.Id
	knowledge._terrain[Vector2i(8, 5)] = Tiles.Coast.Id
	knowledge._terrain[Vector2i(2, 5)] = Tiles.Coast.Id
	knowledge._terrain[Vector2i(8, 4)] = Tiles.Meadow.Id
	knowledge._terrain[Vector2i(2, 4)] = Tiles.Meadow.Id
	# Unknown on-map neighbours: (8,6) and (2,6) deliberately left undiscovered.
	var blocked: Array[Vector2i] = []
	var target: Vector2i = SettlementSeeker._explore_tile(knowledge, Vector2i(5, 5), 60, blocked, Vector2i(1, 0))
	check_eq(target, Vector2i(8, 5), "with land in sight, keep sailing along the heading instead of turning back")


func _test_holds_landing_instead_of_switching_sites() -> void:
	var grid := _session(7)
	GameState.spawn_starter_boats()
	var owner := GameState.get_player(GameState.get_player_id_at_index(0))
	var ship: ShipUnit = GameState.get_player_ships(0)[0]
	var sites := SettlementSite.packed_centers(grid)
	check(sites.size() >= 2, "need two candidate farms")
	var first: Vector2i = sites[0]
	var second: Vector2i = sites[1]
	var landings_a := SettlementSite.open_landings(grid, first)
	var landings_b := SettlementSite.open_landings(grid, second)
	check(not landings_a.is_empty() and not landings_b.is_empty(), "both sites have landings")
	_reveal_site(owner, grid, first, landings_a[0])
	_reveal_site(owner, grid, second, landings_b[0])
	# Sit on open water that is not the committed landing, so the seeker only updates the goal.
	ship.tile_pos = _open_water_away_from(grid, landings_a[0])
	ship.explore_target = landings_a[0]
	ship.stuck_turns = 0
	SettlementSeeker.direct(grid, ship, owner)
	check_eq(ship.explore_target, landings_a[0], "a committed landing is kept even when another site is known")
	_cleanup(grid)


func _test_blocked_landing_does_not_ping_pong() -> void:
	var grid := _session(11)
	GameState.spawn_starter_boats()
	var owner := GameState.get_player(GameState.get_player_id_at_index(0))
	var ship: ShipUnit = GameState.get_player_ships(0)[0]
	var sites := SettlementSite.packed_centers(grid)
	check(not sites.is_empty(), "need a farm site")
	var center: Vector2i = sites[0]
	var landings := SettlementSite.open_landings(grid, center)
	check(landings.size() >= 1, "site has a landing")
	_reveal_site(owner, grid, center, landings[0])
	ship.tile_pos = _open_water_away_from(grid, landings[0])
	ship.explore_target = landings[0]
	ship.stuck_turns = 2
	SettlementSeeker.direct(grid, ship, owner)
	check(landings[0] in ship.seek_blocked, "a stuck landing is blocked")
	check(ship.explore_target != landings[0], "after a block the ship does not keep the failed landing as its goal")
	ship.stuck_turns = 0
	var redirected: Vector2i = ship.explore_target
	SettlementSeeker.direct(grid, ship, owner)
	check(ship.explore_target != landings[0], "the failed landing is not resumed on the next turn")
	check_eq(ship.explore_target, redirected, "the alternative goal is held instead of oscillating")
	_cleanup(grid)


func _test_founding_within_first_winter() -> void:
	## Game starts in March; first winter ends at tick 12 (next March). Soft target from #167.
	## Seeds with fewer viable sites than players cannot house everyone; those seats are excluded.
	var seeds: Array[int] = [1, 2, 3, 42, 777]
	var late: Array[String] = []
	var founded_total := 0
	var expected_total := 0
	for world_seed in seeds:
		var sim := GameSimulation.new()
		sim.start(self, world_seed)
		var grid: WorldGrid = GameState.world_grid as WorldGrid
		var seats := mini(GameSession.players.size(), SettlementSite.packed_centers(grid).size())
		sim.run(12)
		var founded_here := 0
		for row in sim.summary():
			var founded_tick: int = int(row.founded_tick)
			var name: String = str(row.get("name", row.get("player", "?")))
			if founded_tick >= 0 and founded_tick < 12:
				founded_here += 1
			else:
				late.append("seed %d %s founded_tick=%d rejections=%s" % [
					world_seed, name, founded_tick, str(row.get("founding_rejections", {}))])
		founded_total += mini(founded_here, seats)
		expected_total += seats
		check(sim.violations.is_empty(), "engine rules hold while founding (seed %d)" % world_seed)
		sim.finish()
		await get_tree().process_frame
	check(founded_total * 2 >= expected_total,
		"majority of housable seats founded within first winter (%d/%d). late: %s" % [
			founded_total, expected_total, "; ".join(late)])
	check(true, "first-winter report founded=%d/%d late=[%s]" % [
		founded_total, expected_total, "; ".join(late)])


func _reveal_site(owner: Player, grid: WorldGrid, center: Vector2i, landing: Vector2i) -> void:
	for dx in range(-1, 2):
		for dy in range(-1, 2):
			owner.exploration.reveal(grid, center + Vector2i(dx, dy), 0)
	owner.exploration.reveal(grid, landing, 1)


func _open_water_away_from(grid: WorldGrid, avoid: Vector2i) -> Vector2i:
	for x in grid.grid_size:
		for y in grid.grid_size:
			var pos := Vector2i(x, y)
			if pos == avoid:
				continue
			var terrain := grid.get_terrain_at(pos)
			if terrain == Tiles.Coast.Id or terrain == Tiles.DeepSea.Id:
				return pos
	return avoid


func _session(world_seed: int) -> WorldGrid:
	var grid := WorldGrid.new()
	grid.set_grid_size(WorldGrid.DEFAULT_GRID_SIZE)
	grid.generate_world(world_seed, {}, maxi(1, (WorldGrid.DEFAULT_GRID_SIZE / 10) - 1))
	add_child(grid)
	GameSession.create_ai_only_session(grid, world_seed)
	return grid


func _cleanup(_grid: WorldGrid) -> void:
	GameState.clear_ships()
	GameSession.clear_tile_world()
