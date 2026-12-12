extends "res://tests/test_suite.gd"
## Outside ships on open water used to jump five tiles and stop in the 5-tile ring. That ring is
## outside the farm's sight (HOME_RADIUS 4), so a watcher at the farm never saw the visit.
## They now step onto water the farm can see, and only that water counts as an arrival.


func _run_tests() -> void:
	_test_open_sea_steps_into_sight()
	_test_no_goal_keeps_long_step()
	await _test_outer_ring_is_not_an_arrival()


func _open_sea() -> WorldGrid:
	var grid := WorldGrid.new()
	grid.set_grid_size(40)
	for x in grid.grid_size:
		for y in grid.grid_size:
			grid.set_terrain_at(Vector2i(x, y), Tiles.DeepSea.Id)
	var center := Vector2i(20, 20)
	grid.set_terrain_at(center, Tiles.Meadow.Id)
	var centers: Array[Vector2i] = [center]
	grid.settlement_tiles = centers
	return grid


func _test_open_sea_steps_into_sight() -> void:
	var grid := _open_sea()
	var unit := ShipUnit.new()
	unit.is_outside = true
	unit.target_player_index = 0
	unit.tile_pos = Vector2i(20, 25)
	var goals: Array = AiShipController._get_goal_water_tiles_for_unit(grid, unit)
	check(Vector2i(20, 25) not in goals, "water five tiles out is not the quay")
	var toward := PI / 2.0
	var next: Vector2i = AiShipController._find_ship_destination(grid, unit.tile_pos, [], toward, goals)
	check(next.distance_to(Vector2i(20, 20)) <= float(ExplorationKnowledge.HOME_RADIUS), "the step enters the farm's sight, not the outer ring")
	var away := -PI / 2.0
	var turned: Vector2i = AiShipController._find_ship_destination(grid, unit.tile_pos, [], away, goals)
	check(_min_dist(turned, goals) < _min_dist(unit.tile_pos, goals), "a ship facing away still closes on the quay")

	var pos := Vector2i(20, 36)
	var reached := false
	for _step in 12:
		if pos in goals:
			reached = true
			break
		var nxt: Vector2i = AiShipController._find_ship_destination(grid, pos, [], toward, goals)
		check(nxt.x >= 0, "open water still has a step")
		check(_min_dist(nxt, goals) < _min_dist(pos, goals), "each step gets closer to the farm")
		pos = nxt
	check(reached, "a visitor crosses open sea onto water the farm can see")
	var sight := ExplorationKnowledge.new()
	sight.reveal(grid, Vector2i(20, 20), ExplorationKnowledge.HOME_RADIUS)
	check(sight.is_visible(pos), "the quay tile is inside home sight")
	grid.free()


func _test_no_goal_keeps_long_step() -> void:
	var grid := _open_sea()
	var start := Vector2i(10, 10)
	var none: Array = []
	var wander: Vector2i = AiShipController._find_ship_destination(grid, start, [], 0.0, none)
	check(wander.distance_to(start) > 4.0, "with nowhere to go the ship still takes a long step")
	grid.free()


func _test_outer_ring_is_not_an_arrival() -> void:
	var grid := WorldGrid.new()
	add_child(grid)
	GameSession.create_ai_only_session(grid, 1)
	GameState.spawn_starter_boats()
	var center := _found_first(grid)
	check(center.x >= 0, "player 0 founds a farm")
	var visitor := GameState.spawn_outside_ship(0, BuildingConstants.MIN_SHIP_ROM)
	check(visitor != null, "a visitor can sail once a farm exists")
	var rim := _water_between(grid, center, 4.01, 5.0, 0, false)
	var inner := _water_between(grid, center, 1.0, float(ExplorationKnowledge.HOME_RADIUS), 0, true)
	check(rim.x >= 0, "the map has water just outside home sight")
	check(inner.x >= 0, "the map has water inside home sight")
	_place(visitor, rim)
	GameState.trade.generate_arrival_events(grid)
	check(not visitor.has_event(), "a visitor on the outer ring has not arrived")
	_place(visitor, inner)
	var got := false
	for s in 40:
		seed(s)
		_place(visitor, inner)
		GameState.trade.generate_arrival_events(grid)
		if visitor.has_event():
			got = true
			check_eq(str(visitor.event.get("target_player_id", "")), GameState.get_player_id_at_index(0), "the event is for the farm in sight")
			break
	check(got, "a visitor inside home sight gets an arrival")
	GameState.clear_ships()
	GameSession.clear_tile_world()
	await get_tree().process_frame


func _found_first(grid: WorldGrid) -> Vector2i:
	var sites := SettlementSite.packed_centers(grid)
	var ships := GameState.get_player_ships(0)
	var owner := GameState.get_player(GameState.get_player_id_at_index(0))
	if owner == null or ships.is_empty():
		return Vector2i(-1, -1)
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
			return center
	return Vector2i(-1, -1)


func _water_between(grid: WorldGrid, center: Vector2i, min_r: float, max_r: float, player_index: int, inside: bool) -> Vector2i:
	var tiles: Array = grid.get_water_tiles_in_radius(center, min_r, max_r, [])
	for tile in tiles:
		var pos: Vector2i = tile
		var at_four: int = grid.get_settlement_player_at_tile(pos, float(ExplorationKnowledge.HOME_RADIUS))
		var at_five: int = grid.get_settlement_player_at_tile(pos, 5.0)
		if inside and at_four == player_index:
			return pos
		if not inside and at_five == player_index and at_four < 0:
			return pos
	return Vector2i(-1, -1)


func _place(unit: ShipUnit, pos: Vector2i) -> void:
	unit.tile_pos = pos
	unit.returning = false
	unit.docked = false
	unit.event = {}
	unit.event_resolved = false


func _min_dist(pos: Vector2i, goals: Array) -> float:
	return AiShipController._min_dist_sq_to_goals(pos, goals)
