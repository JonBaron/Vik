class_name SettlementSeeker
extends RefCounted
## One seeking ship, one turn. Sails toward the best coast this player has already seen, and founds
## only through the shared command. An unseen map is not scanned. Until a human picker exists, a
## human start ship uses the same seeker.


## Point the ship at a landing, or found when it is already there. A rejection leaves the ship where it is.
static func direct(grid: WorldGrid, unit: ShipUnit, owner: Player) -> void:
	unit.task = ShipUnit.TASK_SEEK
	unit.returning = false
	unit.target_player_index = -1
	_survey_plot(grid, unit, owner)
	if unit.stuck_turns >= 2 and unit.explore_target.x >= 0 and unit.explore_target not in unit.seek_blocked:
		unit.seek_blocked.append(unit.explore_target)
	var center := SettlementSite.best_known(grid, owner.exploration, owner.rejected_sites)
	if center.x < 0:
		_aim_outward(unit, owner, grid.grid_size)
		return
	var open: Array[Vector2i] = []
	for tile in SettlementSite.known_landings(owner.exploration, center):
		if tile not in unit.seek_tried:
			open.append(tile)
	if unit.tile_pos in open:
		var founded: bool = GameState.perform_action(owner.id, "found_settlement",
			{"ship_id": unit.id, "center": center})
		if founded or owner.settlement_founded:
			return
		unit.seek_tried.append(unit.tile_pos)
		open.erase(unit.tile_pos)
		if open.is_empty() and center not in owner.rejected_sites:
			owner.note_site_rejection(center, SettlementSite.NO_SEA)
			unit.seek_tried.clear()
			return
	if open.is_empty():
		_aim_outward(unit, owner, grid.grid_size)
		return
	unit.explore_target = _nearest(unit.tile_pos, open)


static func _aim_outward(unit: ShipUnit, owner: Player, grid_size: int) -> void:
	var held := unit.explore_target
	if held.x >= 0 and held != unit.tile_pos and held not in unit.seek_blocked and _is_frontier(owner.exploration, held):
		return
	var target := _explore_tile(owner.exploration, unit.tile_pos, grid_size, unit.seek_blocked)
	if target.x < 0 and not unit.seek_blocked.is_empty():
		unit.seek_blocked.clear()
		target = _explore_tile(owner.exploration, unit.tile_pos, grid_size, unit.seek_blocked)
	unit.explore_target = target


static func _is_frontier(knowledge: ExplorationKnowledge, tile: Vector2i) -> bool:
	var terrain := knowledge.terrain_at(tile)
	if terrain != Tiles.Coast.Id and terrain != Tiles.DeepSea.Id:
		return false
	for dx in range(-1, 2):
		for dy in range(-1, 2):
			if dx == 0 and dy == 0:
				continue
			if knowledge.terrain_at(tile + Vector2i(dx, dy)) == "":
				return true
	return false


## Water that still hides something. At sea, the leading edge toward the middle of the map.
## Once land has been seen, the unexplored shore, so the ship sweeps the coast instead of sitting on it.
## Unseen tiles are not inspected. Tie: smaller x, then smaller y.
static func _explore_tile(knowledge: ExplorationKnowledge, ship: Vector2i, grid_size: int, blocked: Array[Vector2i]) -> Vector2i:
	var middle := Vector2i(grid_size / 2, grid_size / 2)
	var best := Vector2i(-1, -1)
	var best_key := 1 << 30
	var saw_land := false
	for pos in knowledge.known_tiles():
		var tile: Vector2i = pos
		var terrain := knowledge.terrain_at(tile)
		if terrain != "" and terrain != Tiles.Coast.Id and terrain != Tiles.DeepSea.Id:
			saw_land = true
			break
	for pos in knowledge.known_tiles():
		var tile: Vector2i = pos
		if tile == ship or tile in blocked:
			continue
		if knowledge.terrain_at(tile) != Tiles.Coast.Id and knowledge.terrain_at(tile) != Tiles.DeepSea.Id:
			continue
		var land := 0
		var unknown := 0
		for dx in range(-1, 2):
			for dy in range(-1, 2):
				if dx == 0 and dy == 0:
					continue
				var seen := knowledge.terrain_at(tile + Vector2i(dx, dy))
				if seen == "":
					unknown += 1
				elif seen != Tiles.Coast.Id and seen != Tiles.DeepSea.Id:
					land += 1
		if unknown == 0:
			continue
		var along := absi(tile.x - ship.x) + absi(tile.y - ship.y)
		var inland := absi(tile.x - middle.x) + absi(tile.y - middle.y)
		var key := inland
		if saw_land:
			key = -land * 100 - unknown * 10 - along
		if key < best_key or (key == best_key and (best.x < 0 or tile.x < best.x or (tile.x == best.x and tile.y < best.y))):
			best_key = key
			best = tile
	return best


## The round ship sight misses the far corners of a plot the ship is already beside.
## Seeing those tiles is the landing survey, not a look at the rest of the map.
static func _survey_plot(grid: WorldGrid, unit: ShipUnit, owner: Player) -> void:
	for dx in range(-3, 4):
		for dy in range(-3, 4):
			if maxi(absi(dx), absi(dy)) > 3:
				continue
			var pos := unit.tile_pos + Vector2i(dx, dy)
			if not owner.exploration.is_discovered(pos):
				owner.exploration.reveal(grid, pos, 0)


static func _nearest(origin: Vector2i, tiles: Array[Vector2i]) -> Vector2i:
	var best: Vector2i = tiles[0]
	var best_d := _dist(origin, best)
	for tile in tiles:
		var dist := _dist(origin, tile)
		if dist < best_d or (dist == best_d and (tile.x < best.x or (tile.x == best.x and tile.y < best.y))):
			best = tile
			best_d = dist
	return best


static func _dist(a: Vector2i, b: Vector2i) -> int:
	var dx := a.x - b.x
	var dy := a.y - b.y
	return dx * dx + dy * dy
