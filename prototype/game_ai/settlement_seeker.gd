class_name SettlementSeeker
extends RefCounted
## One seeking ship, one turn. Sails toward a good coast this player has already seen, and founds
## only through the shared command. An unseen map is not scanned. Until a human picker exists, a
## human start ship uses the same seeker.
##
## Commitments stick: a landing or frontier is held until reached, rejected, or documented
## unreachable. That stops A–B–A oscillation when a better-looking candidate appears mid-voyage.


## Point the ship at a landing, or found when it is already there. A rejection leaves the ship where it is.
static func direct(grid: WorldGrid, unit: ShipUnit, owner: Player) -> void:
	unit.task = ShipUnit.TASK_SEEK
	unit.returning = false
	unit.target_player_index = -1
	_survey_plot(grid, unit, owner)
	if unit.stuck_turns >= 2 and unit.explore_target.x >= 0 and unit.explore_target not in unit.seek_blocked:
		# Temporarily unreachable. Do not treat this as a permanent site rejection.
		unit.seek_blocked.append(unit.explore_target)
	# Keep sailing to the held landing while it still belongs to a known, unrejected site.
	var held_center := _site_for_landing(grid, owner, unit.explore_target)
	if held_center.x >= 0 and unit.explore_target not in unit.seek_blocked \
			and unit.explore_target not in unit.seek_tried:
		if unit.tile_pos == unit.explore_target:
			_try_found(unit, owner, held_center)
		return
	var center := SettlementSite.best_known(grid, owner.exploration, owner.rejected_sites)
	if center.x < 0:
		_aim_outward(unit, owner, grid.grid_size)
		return
	var untried: Array[Vector2i] = []
	var open: Array[Vector2i] = []
	for tile in SettlementSite.known_landings(owner.exploration, center):
		if tile in unit.seek_tried:
			continue
		untried.append(tile)
		if tile not in unit.seek_blocked:
			open.append(tile)
	if unit.tile_pos in untried:
		_try_found(unit, owner, center)
		if owner.settlement_founded or unit.docked:
			return
		untried.erase(unit.tile_pos)
		open.erase(unit.tile_pos)
	if open.is_empty():
		if untried.is_empty() and center not in owner.rejected_sites:
			# Every known landing was attempted at the tile and failed to found.
			owner.note_site_rejection(center, SettlementSite.NO_SEA)
			unit.seek_tried.clear()
		_aim_outward(unit, owner, grid.grid_size)
		return
	# Prefer holding the current target when it is still a valid landing for this site.
	if unit.explore_target in open:
		return
	unit.explore_target = _nearest(unit.tile_pos, open)


static func _try_found(unit: ShipUnit, owner: Player, center: Vector2i) -> void:
	var founded: bool = GameState.perform_action(owner.id, "found_settlement",
		{"ship_id": unit.id, "center": center})
	if founded or owner.settlement_founded:
		return
	if unit.tile_pos not in unit.seek_tried:
		unit.seek_tried.append(unit.tile_pos)


## Which known OK site this water tile is a landing for, if any. Prefer the committed landing's site
## over re-ranking every known plot each turn.
static func _site_for_landing(grid: WorldGrid, owner: Player, landing: Vector2i) -> Vector2i:
	if landing.x < 0 or grid == null or owner == null or owner.exploration == null:
		return Vector2i(-1, -1)
	var best := Vector2i(-1, -1)
	var best_score := -1.0
	for pos in owner.exploration.known_tiles():
		var center: Vector2i = pos
		if center in owner.rejected_sites:
			continue
		var report := SettlementSite.known_report(grid, owner.exploration, center)
		if str(report.reason) != SettlementSite.OK:
			continue
		if landing not in SettlementSite.known_landings(owner.exploration, center):
			continue
		var score: float = report.score
		if best.x < 0 or score > best_score + 0.001 \
				or (absf(score - best_score) <= 0.001 and _tile_before(center, best)):
			best = center
			best_score = score
	return best


static func _aim_outward(unit: ShipUnit, owner: Player, grid_size: int) -> void:
	var held := unit.explore_target
	if held.x >= 0 and held != unit.tile_pos and held not in unit.seek_blocked \
			and _is_frontier(owner.exploration, held, grid_size):
		return
	var heading := _heading_from(unit)
	var target := _explore_tile(owner.exploration, unit.tile_pos, grid_size, unit.seek_blocked, heading)
	if target.x < 0 and not unit.seek_blocked.is_empty():
		unit.seek_blocked.clear()
		target = _explore_tile(owner.exploration, unit.tile_pos, grid_size, unit.seek_blocked, heading)
	unit.explore_target = target


## Forward step from the ship's heading (tile-space: cos, -sin), or east when still.
static func _heading_from(unit: ShipUnit) -> Vector2i:
	var dx := int(round(cos(unit.heading_y)))
	var dy := int(round(-sin(unit.heading_y)))
	if dx == 0 and dy == 0:
		return Vector2i(1, 0)
	return Vector2i(clampi(dx, -1, 1), clampi(dy, -1, 1))


static func _is_frontier(knowledge: ExplorationKnowledge, tile: Vector2i, grid_size: int) -> bool:
	var terrain := knowledge.terrain_at(tile)
	if terrain != Tiles.Coast.Id and terrain != Tiles.DeepSea.Id:
		return false
	for dx in range(-1, 2):
		for dy in range(-1, 2):
			if dx == 0 and dy == 0:
				continue
			var n := tile + Vector2i(dx, dy)
			if not _on_map(n, grid_size):
				continue
			if knowledge.terrain_at(n) == "":
				return true
	return false


## Water that still hides something on the map. At sea, the leading edge toward the middle.
## Once land has been seen, the unexplored shore: keep one coastal direction instead of hopping
## to a distant alternative. Unseen tiles are not inspected. Tie: smaller x, then smaller y.
static func _explore_tile(knowledge: ExplorationKnowledge, ship: Vector2i, grid_size: int,
		blocked: Array[Vector2i], heading: Vector2i = Vector2i(1, 0)) -> Vector2i:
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
				var n := tile + Vector2i(dx, dy)
				if not _on_map(n, grid_size):
					continue
				var seen := knowledge.terrain_at(n)
				if seen == "":
					unknown += 1
				elif seen != Tiles.Coast.Id and seen != Tiles.DeepSea.Id:
					land += 1
		if unknown == 0:
			continue
		var along := absi(tile.x - ship.x) + absi(tile.y - ship.y)
		var inland := absi(tile.x - middle.x) + absi(tile.y - middle.y)
		var step := tile - ship
		var aligned := step.x * heading.x + step.y * heading.y
		var key := inland
		if saw_land:
			# Prefer coast with land and unknown neighbours, forward along the heading, and not far.
			# Mild +along so a slightly farther richer shore still beats a dead local edge.
			key = -land * 1000 - unknown * 100 - aligned * 20 + along * 3
		if key < best_key or (key == best_key and (best.x < 0 or _tile_before(tile, best))):
			best_key = key
			best = tile
	return best


static func _on_map(tile: Vector2i, grid_size: int) -> bool:
	return tile.x >= 0 and tile.y >= 0 and tile.x < grid_size and tile.y < grid_size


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


static func _tile_before(a: Vector2i, b: Vector2i) -> bool:
	return a.x < b.x or (a.x == b.x and a.y < b.y)
