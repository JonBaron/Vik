extends RefCounted
class_name AiShipController
## AI ship movement: process one turn for all AI units. Uses world_grid for water/path checks.
## Call from GameState.advance_turn() with world_grid, ai_players, occupied array, and unit_moved callback.

## Process one AI turn: for each unit, find destination (forward only, path clear), update position, call on_unit_moved.
## world_grid: Node with get_water_tiles_in_radius, get_adjacent_water_tiles, is_path_clear, grid_size.
## occupied: Array of Vector2i (modified in place as units move).
## on_unit_moved: Callable(unit, old_pos, new_pos) — e.g. GameState.unit_moved.emit.
## on_ship_exit: Optional Callable(unit) — called when a unit with exit_tile has reached the map edge (caller despawns).
## Returns number of ships that moved.
static func process_ai_turn(world_grid: Node, ai_players: Array, occupied: Array, on_unit_moved: Callable, on_ship_exit: Callable = Callable()) -> int:
	if not world_grid:
		print("  Advarsel: world_grid mangler, skip kan ikke velge destinasjon.")
		return 0
	var goal_water_tiles: Array = _get_goal_water_tiles(world_grid)
	var moved_count := 0

	# Units that have exit_tile and are at map edge: notify and let caller remove/despawn (do not move).
	var to_exit: Array[Dictionary] = []
	for ai in ai_players:
		for unit in ai.units:
			if not unit.get("exit_tile"):
				continue
			if not unit.get("node") or not is_instance_valid(unit.node):
				continue
			if _is_at_map_edge(unit.tile_pos, world_grid):
				to_exit.append(unit)
	for unit in to_exit:
		if on_ship_exit.is_valid():
			on_ship_exit.call(unit)

	for ai in ai_players:
		for unit in ai.units:
			if not unit.get("node") or not is_instance_valid(unit.node):
				continue
			var old_pos: Vector2i = unit.tile_pos
			var use_exit_goal: bool = unit.get("exit_tile") != null
			if use_exit_goal:
				if _is_at_map_edge(old_pos, world_grid):
					continue  # Already handled in to_exit; caller will remove unit
			else:
				if old_pos in goal_water_tiles:
					continue
			var ship_node = unit.node as Node3D
			var heading_y: float = ship_node.rotation.y if ship_node else 0.0
			var goals: Array = [unit.exit_tile] if use_exit_goal else goal_water_tiles

			var new_pos = _find_ship_destination(world_grid, old_pos, occupied, heading_y, goals)
			var ship_name: String = unit.node.name if unit.get("node") else "?"
			if new_pos.x < 0 or new_pos.y < 0:
				print("  %s: ingen gyldig destinasjon fra (%d, %d) (ingen vann foran eller sti blokkert)" % [ship_name, old_pos.x, old_pos.y])
				continue

			print("  %s: destinasjon (%d, %d) -> (%d, %d)" % [ship_name, old_pos.x, old_pos.y, new_pos.x, new_pos.y])
			occupied.erase(old_pos)
			unit.tile_pos = new_pos
			occupied.append(new_pos)
			on_unit_moved.call(unit, old_pos, new_pos)
			moved_count += 1
	return moved_count


static func _is_at_map_edge(tile_pos: Vector2i, world_grid: Node) -> bool:
	var gs = world_grid.get("grid_size") if world_grid else 0
	if gs <= 0:
		return false
	return tile_pos.x == 0 or tile_pos.x == gs - 1 or tile_pos.y == 0 or tile_pos.y == gs - 1


## Water tiles near langhus (start center). Ships aim for these and stop when on one.
static func _get_goal_water_tiles(world_grid: Node) -> Array:
	if not world_grid.has_method("get_start_center_tile") or not world_grid.has_method("get_water_tiles_in_radius"):
		return []
	var langhus_tile: Vector2i = world_grid.get_start_center_tile()
	return world_grid.get_water_tiles_in_radius(langhus_tile, 1.0, 5.0, [])


## Squared distance from pos to nearest tile in goals (avoids sqrt when comparing).
static func _min_dist_sq_to_goals(pos: Vector2i, goals: Array) -> float:
	if goals.is_empty():
		return INF
	var best := INF
	for g in goals:
		var d := Vector2(pos.x - g.x, pos.y - g.y)
		best = minf(best, d.length_squared())
	return best


## Ship forward in tile space: same as world XZ (tile.x = world X, tile.y = world Z).
## Godot rotation.y gives +X = (cos θ, 0, -sin θ), so forward = (cos θ, -sin θ).
static func _tile_forward_from_heading_y(heading_y: float) -> Vector2:
	return Vector2(cos(heading_y), -sin(heading_y))


## True if target is within 180° in front of ship (dot product >= 0).
static func _is_in_front(current_pos: Vector2i, target_pos: Vector2i, heading_y: float) -> bool:
	var delta = Vector2(target_pos.x - current_pos.x, target_pos.y - current_pos.y)
	if delta.length_squared() < 0.01:
		return false
	var forward = _tile_forward_from_heading_y(heading_y)
	return delta.normalized().dot(forward) >= 0.0


## Keep only candidates that are not adjacent to land (0 land neighbours). If none, allow at most 1 land neighbour.
static func _filter_by_land_distance(world_grid: Node, candidates: Array) -> Array:
	if not world_grid.has_method("count_adjacent_land_tiles"):
		return candidates
	var safe: Array[Vector2i] = []
	var fallback: Array[Vector2i] = []
	for c in candidates:
		var land_count: int = world_grid.count_adjacent_land_tiles(c)
		if land_count == 0:
			safe.append(c)
		elif land_count <= 1:
			fallback.append(c)
	if not safe.is_empty():
		return safe
	return fallback


## From water candidates, keep those in front, path clear, not occupied, and prefer tiles further from land.
static func _filter_safe_water_candidates(world_grid: Node, current_pos: Vector2i, heading_y: float, occupied: Array, candidates: Array) -> Array[Vector2i]:
	var valid: Array[Vector2i] = []
	for candidate in candidates:
		if candidate in occupied:
			continue
		if not _is_in_front(current_pos, candidate, heading_y):
			continue
		if not world_grid.is_path_clear(current_pos, candidate):
			continue
		valid.append(candidate)
	return _filter_by_land_distance(world_grid, valid)


## Find a destination for a ship, trying ~5 tiles away first, then shorter distances as fallback.
## Only considers tiles within 180° in front of the ship. Prefers candidate that minimizes distance to goal_water_tiles.
static func _find_ship_destination(world_grid: Node, current_pos: Vector2i, occupied: Array, heading_y: float = 0.0, goal_water_tiles: Array = []) -> Vector2i:
	var distances = [
		{"min": 4.5, "max": 5.5},
		{"min": 3.5, "max": 4.5},
		{"min": 2.5, "max": 3.5},
		{"min": 1.5, "max": 2.5},
		{"min": 0.5, "max": 1.5}
	]

	for dist in distances:
		var candidates = world_grid.get_water_tiles_in_radius(
			current_pos, dist.min, dist.max, occupied
		)

		var valid_candidates: Array[Vector2i] = _filter_safe_water_candidates(
			world_grid, current_pos, heading_y, occupied, candidates
		)

		if not valid_candidates.is_empty():
			return _pick_best_toward_goals(valid_candidates, goal_water_tiles)

	var adjacent = world_grid.get_adjacent_water_tiles(current_pos)
	var free_adjacent: Array[Vector2i] = []
	for p in adjacent:
		if p not in occupied and _is_in_front(current_pos, p, heading_y):
			free_adjacent.append(p)
	free_adjacent = _filter_by_land_distance(world_grid, free_adjacent)

	if not free_adjacent.is_empty():
		return _pick_best_toward_goals(free_adjacent, goal_water_tiles)

	return Vector2i(-1, -1)


## From valid candidates, pick the one with smallest distance to nearest goal; if no goals, random.
static func _pick_best_toward_goals(candidates: Array, goal_water_tiles: Array) -> Vector2i:
	if goal_water_tiles.is_empty():
		return candidates[randi() % candidates.size()]
	var best: Vector2i = candidates[0]
	var best_dist_sq: float = _min_dist_sq_to_goals(best, goal_water_tiles)
	for i in range(1, candidates.size()):
		var c: Vector2i = candidates[i]
		var d: float = _min_dist_sq_to_goals(c, goal_water_tiles)
		if d < best_dist_sq:
			best_dist_sq = d
			best = c
	return best
