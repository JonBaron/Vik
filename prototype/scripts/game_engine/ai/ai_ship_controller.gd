extends RefCounted
class_name AiShipController
## AI ship movement: process one turn for all AI units. Uses world_grid for water/path checks.
## Call from GameState.advance_turn() with world_grid, ai_players, occupied array, and unit_moved callback.

## Process one AI turn: for each unit, find destination (forward only, path clear), update position, call on_unit_moved.
## world_grid: Node with get_water_tiles_in_radius, get_adjacent_water_tiles, is_path_clear.
## occupied: Array of Vector2i (modified in place as units move).
## on_unit_moved: Callable(unit, old_pos, new_pos) — e.g. GameState.unit_moved.emit.
## Returns number of ships that moved.
static func process_ai_turn(world_grid: Node, ai_players: Array, occupied: Array, on_unit_moved: Callable) -> int:
	if not world_grid:
		print("  Advarsel: world_grid mangler, skip kan ikke velge destinasjon.")
		return 0
	var moved_count := 0
	for ai in ai_players:
		for unit in ai.units:
			if not unit.get("node") or not is_instance_valid(unit.node):
				continue
			var old_pos: Vector2i = unit.tile_pos
			var ship_node = unit.node as Node3D
			var heading_y: float = ship_node.rotation.y if ship_node else 0.0

			var new_pos = _find_ship_destination(world_grid, old_pos, occupied, heading_y)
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


## Find a destination for a ship, trying ~5 tiles away first, then shorter distances as fallback.
## Only considers tiles within 180° in front of the ship (forward hemisphere).
static func _find_ship_destination(world_grid: Node, current_pos: Vector2i, occupied: Array, heading_y: float = 0.0) -> Vector2i:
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

		var valid_candidates: Array[Vector2i] = []
		for candidate in candidates:
			if candidate in occupied:
				continue
			if not _is_in_front(current_pos, candidate, heading_y):
				continue
			if world_grid.is_path_clear(current_pos, candidate):
				valid_candidates.append(candidate)

		if not valid_candidates.is_empty():
			return valid_candidates[randi() % valid_candidates.size()]

	var adjacent = world_grid.get_adjacent_water_tiles(current_pos)
	var free_adjacent: Array[Vector2i] = []
	for p in adjacent:
		if p not in occupied and _is_in_front(current_pos, p, heading_y):
			free_adjacent.append(p)

	if not free_adjacent.is_empty():
		return free_adjacent[randi() % free_adjacent.size()]

	return Vector2i(-1, -1)
