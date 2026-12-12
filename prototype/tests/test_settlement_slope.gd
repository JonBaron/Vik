extends "res://tests/test_suite.gd"
## A farm stands on the ground it found. The 3x3 is sampled in metres, and 30° from
## horizontal is the steepest step that still passes. Founding does not rewrite the map.


func _run_tests() -> void:
	_test_slope_angles()
	_test_uneven_step_is_not_averaged_away()
	_test_long_gentle_span_is_allowed()
	_test_flatter_ranks_higher_and_still_accepts_a_slope()
	_test_unknown_steep_site_stays_unknown()
	_test_founding_leaves_heights_and_coast()
	_test_viable_sites_stay_under_the_limit()


func _test_slope_angles() -> void:
	var grid := _blank()
	var center := Vector2i(3, 3)
	check_eq(grid.yard_slope_deg(center), 0.0, "a level yard is 0°")
	check(str(SettlementSite.assess(grid, center, []).reason) != SettlementSite.TOO_STEEP, "a level yard is not too steep")
	check(str(SettlementSite.assess(grid, center, []).reason) != SettlementSite.NOT_LAND, "a level yard is land")
	for degrees in [15.0, 29.0]:
		_set_step(grid, center, Vector2i(4, 3), degrees)
		var angle: float = grid.yard_slope_deg(center)
		check(angle < WorldGrid.SETTLEMENT_MAX_SLOPE_DEG, "%.0f° step measured %.2f° and must pass" % [degrees, angle])
		check_eq(str(SettlementSite.assess(grid, center, []).reason), SettlementSite.NO_SEA, "%.0f° is land, refused only for lack of sea" % degrees)
	for degrees in [30.0, 31.0]:
		_set_step(grid, center, Vector2i(4, 3), degrees)
		var angle: float = grid.yard_slope_deg(center)
		check(angle >= WorldGrid.SETTLEMENT_MAX_SLOPE_DEG, "%.0f° step measured %.2f° and must fail" % [degrees, angle])
		check_eq(str(SettlementSite.assess(grid, center, []).reason), SettlementSite.TOO_STEEP, "%.0f° is too steep" % degrees)
	grid.heightmap[4][3] = 5.0
	grid.terrain[3][4] = Tiles.Coast.Id
	check_eq(grid.yard_slope_deg(center), -1.0, "water inside the 3x3 is not a slope")
	check_eq(str(SettlementSite.assess(grid, center, []).reason), SettlementSite.NOT_LAND, "water inside the 3x3 is not land")
	grid.free()


func _test_uneven_step_is_not_averaged_away() -> void:
	var grid := _blank()
	var center := Vector2i(3, 3)
	# One steep edge. The other eight samples stay level, so an average of the pairs would look gentle.
	_set_step(grid, center, Vector2i(4, 4), 31.0)
	check(grid.yard_slope_deg(center) >= WorldGrid.SETTLEMENT_MAX_SLOPE_DEG, "one 31° corner is too steep")
	_set_step(grid, center, Vector2i(4, 4), 10.0)
	check(grid.yard_slope_deg(center) < WorldGrid.SETTLEMENT_MAX_SLOPE_DEG, "a 10° bump on a level yard passes")
	grid.free()


func _test_long_gentle_span_is_allowed() -> void:
	var grid := _blank()
	var center := Vector2i(3, 3)
	# 17 m per tile is about 28°, and 34 m across the yard. The old 16 m span rule would refuse this.
	for dx in range(-1, 2):
		for dy in range(-1, 2):
			grid.heightmap[center.x + dx][center.y + dy] = 5.0 + 17.0 * float(dx + 1)
	var angle: float = grid.yard_slope_deg(center)
	check(angle < WorldGrid.SETTLEMENT_MAX_SLOPE_DEG, "28° plane across 34 m passes (measured %.2f°)" % angle)
	check(angle > 20.0, "the plane is actually sloped, measured %.2f°" % angle)
	grid.free()


func _test_flatter_ranks_higher_and_still_accepts_a_slope() -> void:
	var grid := _coast()
	var flat := Vector2i(2, 2)
	var tilted := Vector2i(5, 2)
	_set_step(grid, tilted, Vector2i(6, 2), 15.0)
	var flat_report := SettlementSite.assess(grid, flat, [])
	var tilt_report := SettlementSite.assess(grid, tilted, [])
	check_eq(str(flat_report.reason), SettlementSite.OK, "the level shore is a site")
	check_eq(str(tilt_report.reason), SettlementSite.OK, "15° is still a site")
	check(float(flat_report.score) > float(tilt_report.score), "the level shore ranks above 15°")
	grid.free()


func _test_unknown_steep_site_stays_unknown() -> void:
	var grid := _blank()
	var center := Vector2i(3, 3)
	_set_step(grid, center, Vector2i(4, 3), 31.0)
	var knowledge := ExplorationKnowledge.new()
	var hidden := SettlementSite.known_report(grid, knowledge, center)
	check_eq(str(hidden.reason), SettlementSite.UNKNOWN, "an unseen steep yard is unknown, not too steep")
	for dx in range(-1, 2):
		for dy in range(-1, 2):
			knowledge.reveal(grid, center + Vector2i(dx, dy), 0)
	check_eq(str(SettlementSite.known_report(grid, knowledge, center).reason), SettlementSite.TOO_STEEP, "the same yard is too steep once it has been seen")
	grid.free()


func _test_founding_leaves_heights_and_coast() -> void:
	var grid := _coast()
	var center := Vector2i(3, 3)
	var heights_before := _heights(grid)
	var terrain_before := _terrains(grid)
	var sea_before := _sea(grid)
	grid.place_founded_settlement(0, center)
	check_eq(_heights(grid), heights_before, "founding does not change the heightmap")
	check_eq(_sea(grid), sea_before, "founding does not change navigable water")
	for x in grid.grid_size:
		for y in grid.grid_size:
			var pos := Vector2i(x, y)
			var was: String = str(terrain_before[x][y])
			var was_water := was == Tiles.DeepSea.Id or was == Tiles.Coast.Id
			var now: String = grid.get_terrain_at(pos)
			var is_water := now == Tiles.DeepSea.Id or now == Tiles.Coast.Id
			check_eq(is_water, was_water, "the coastline at %s stays" % pos)
	check_eq(grid.get_terrain_at(center), Tiles.Farmland.Id, "the center is farmland")
	check_eq(grid.get_terrain_at(center + Vector2i(1, 0)), Tiles.Meadow.Id, "the ring is meadow")
	var steep := Vector2i(3, 3)
	_set_step(grid, steep, Vector2i(4, 3), 31.0)
	var after_heights := _heights(grid)
	check_eq(str(SettlementSite.assess(grid, steep, [center]).reason), SettlementSite.TOO_STEEP, "a steep yard is refused")
	check_eq(_heights(grid), after_heights, "a refusal does not change heights")
	grid.free()


func _test_viable_sites_stay_under_the_limit() -> void:
	for world_seed in [1, 2, 3, 42, 777]:
		var grid := WorldGrid.new()
		grid.set_grid_size(WorldGrid.DEFAULT_GRID_SIZE)
		grid.generate_world(world_seed, {}, 5)
		var sites := SettlementSite.packed_centers(grid)
		print("viable sites seed %d: %d" % [world_seed, sites.size()])
		check_eq(sites, SettlementSite.packed_centers(grid), "seed %d lists %d sites twice the same way" % [world_seed, sites.size()])
		for center in sites:
			var angle: float = grid.yard_slope_deg(center)
			check(angle >= 0.0 and angle < WorldGrid.SETTLEMENT_MAX_SLOPE_DEG, "seed %d site %s is %.2f°" % [world_seed, center, angle])
		grid.free()


func _blank() -> WorldGrid:
	var grid := WorldGrid.new()
	grid.set_grid_size(8)
	return grid


## North edge is open sea. Yards centered on y=2 have that sea on the next tile outside the 3x3.
func _coast() -> WorldGrid:
	var grid := _blank()
	for x in grid.grid_size:
		grid.terrain[x][0] = Tiles.DeepSea.Id
		grid.heightmap[x][0] = -20.0
	return grid


func _set_step(grid: WorldGrid, origin: Vector2i, raised: Vector2i, degrees: float) -> void:
	for dx in range(-1, 2):
		for dy in range(-1, 2):
			var p := origin + Vector2i(dx, dy)
			grid.heightmap[p.x][p.y] = 5.0
			grid.terrain[p.x][p.y] = Tiles.Meadow.Id
	var dist := float(origin.distance_to(raised)) * grid.TILE_SIZE
	grid.heightmap[raised.x][raised.y] = 5.0 + dist * tan(deg_to_rad(degrees))


func _heights(grid: WorldGrid) -> Array:
	var out: Array = []
	for x in grid.grid_size:
		var row: Array = []
		for y in grid.grid_size:
			row.append(float(grid.heightmap[x][y]))
		out.append(row)
	return out


func _terrains(grid: WorldGrid) -> Array:
	var out: Array = []
	for x in grid.grid_size:
		var row: Array = []
		for y in grid.grid_size:
			row.append(grid.get_terrain_at(Vector2i(x, y)))
		out.append(row)
	return out


func _sea(grid: WorldGrid) -> Array:
	var out: Array = []
	for x in grid.grid_size:
		for y in grid.grid_size:
			var pos := Vector2i(x, y)
			if grid.is_open_sea(pos):
				out.append(pos)
	return out
