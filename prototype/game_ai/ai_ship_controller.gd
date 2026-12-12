extends RefCounted
class_name AiShipController
## AI ship movement: process one turn for all AI units. Uses world_grid for water/path checks.
## Moved from game_engine/ai. Call from game_ai or GameState.advance_turn().

## Step length bands, longest first. Open sea used to always take the first band that had any
## water, so a ship five tiles from a farm jumped past the quay and stopped on the outer ring.
const _STEP_BANDS: Array[Dictionary] = [
	{"min": 4.5, "max": 5.5},
	{"min": 3.5, "max": 4.5},
	{"min": 2.5, "max": 3.5},
	{"min": 1.5, "max": 2.5},
	{"min": 0.5, "max": 1.5},
]

## Process one AI turn: for each unit, find destination (forward only, path clear), update position, call on_unit_moved.
## world_grid: Node with get_water_tiles_in_radius, get_adjacent_water_tiles, is_path_clear, grid_size.
## occupied: Array of Vector2i (modified in place as units move).
## on_unit_moved: Callable(unit, old_pos, new_pos) — e.g. GameState.unit_moved.emit.
## on_ship_exit: Optional Callable(unit) — called when a ship reaches home (it docks on land) or an outside ship the map edge.
## Docked ships rest ShipUnit.HOME_REST_TURNS turns, then put to sea again on a new voyage.
## Returns number of ships that moved.
static func process_ai_turn(world_grid: Node, ships: Array[ShipUnit], occupied: Array, on_unit_moved: Callable, on_ship_exit: Callable = Callable()) -> int:
	if not world_grid:
		print("  Advarsel: world_grid mangler, skip kan ikke velge destinasjon.")
		return 0
	var moved_count := 0

	# Ships resting on land at home: count down, then launch from a free water tile by the longhouse.
	for unit in ships:
		if not unit.docked:
			continue
		if unit.port_turns > 0:
			unit.port_turns -= 1
			continue
		if not VoyageRules.can_set_out(GameState.season):
			continue
		if not world_grid.has_method("get_water_tiles_near_settlement"):
			continue
		var owner := GameState.get_player(GameState.get_player_id_at_index(unit.home_player_index))
		if owner == null:
			continue
		var launch_tiles: Array = world_grid.get_water_tiles_near_settlement(unit.home_player_index, 1.0, 4.0,
			_known_blockers(unit, ships, occupied, owner.exploration))
		if launch_tiles.is_empty():
			continue
		var launch_tile: Vector2i = launch_tiles[randi() % launch_tiles.size()]
		# A ship the settlement cannot see may still be there. Refuse this departure; do not try the next tile.
		if launch_tile in occupied:
			continue
		var task := _choose_task(unit, ships)
		var owner_id := GameState.get_player_id_at_index(unit.home_player_index)
		if not GameState.perform_action(owner_id, "launch_ship", {"ship_id": unit.id, "tile": launch_tile, "task": task}):
			continue
		occupied.append(launch_tile)
		if task == ShipUnit.TASK_FISH:
			ObserverLog.log_player(owner_id, "  [Fiske] '%s' settes på sjøen for å fiske" % unit.name)
			continue
		var target_pl = GameSession.players[unit.target_player_index] if unit.target_player_index >= 0 and unit.target_player_index < GameSession.players.size() else null
		var target_id: String = target_pl.id if target_pl else ""
		ObserverLog.log_players([owner_id, target_id], "  [Skip] '%s' settes på sjøen igjen → mål '%s'" % [unit.name, target_pl.display_name if target_pl else "?"])

	# A voyage may last through one winter; by the next autumn the ship heads home.
	# A ship with no farm yet keeps exploring. There is nowhere to turn home to.
	for unit in ships:
		if unit.is_outside or unit.docked:
			continue
		var seeker := GameState.get_player(GameState.get_player_id_at_index(unit.home_player_index))
		if seeker and not seeker.settlement_founded:
			continue
		if VoyageRules.should_turn_home(unit, GameState.tick_count) and not unit.has_pending_event():
			unit.returning = true
			ObserverLog.log_player(GameState.get_player_id_at_index(unit.home_player_index), "  [Skip] '%s' har vært ute i %d turer – snur hjem" % [unit.name, GameState.tick_count - unit.voyage_start_tick()])

	# Ships that have reached home (dock on land) or, for outside ships, the map edge (leave).
	var to_exit: Array[ShipUnit] = []
	for unit in ships:
		if not unit.returning or unit.docked:
			continue
		var home_idx: int = unit.home_player_index
		if unit.is_outside:
			# Outside ships have no home settlement: exit when they reach the map edge
			if _is_at_map_edge(unit.tile_pos, world_grid):
				to_exit.append(unit)
		elif home_idx >= 0 and world_grid.has_method("get_water_tiles_near_settlement"):
			var home_tiles: Array = world_grid.get_water_tiles_near_settlement(home_idx, 0.0, 4.0, [])
			if unit.tile_pos in home_tiles:
				to_exit.append(unit)
	for unit in to_exit:
		if on_ship_exit.is_valid():
			on_ship_exit.call(unit)

	# Second pass: move remaining ships.
	for unit in ships:
		if unit in to_exit or unit.docked or unit.tile_pos.x < 0:
			continue
		if unit.task == ShipUnit.TASK_MARKET and unit.market_phase == MarketVoyage.PHASE_TO_EDGE and unit.tile_pos == unit.market_edge:
			occupied.erase(unit.tile_pos)
			MarketVoyage.leave_map(unit)
			continue
		# In port at the destination after the arrival event: stay drawn up on the beach a while
		if unit.port_turns > 0:
			unit.port_turns -= 1
			continue
		# Skip ships that are waiting for an event to be resolved
		if unit.has_pending_event():
			continue
		var old_pos: Vector2i = unit.tile_pos
		var returning: bool = unit.returning
		var home_idx: int = unit.home_player_index

		# Owned voyages plan against their own observed map, never the global pathfinder.
		if not unit.is_outside and home_idx >= 0:
			var owner := GameState.get_player(GameState.get_player_id_at_index(home_idx))
			if owner == null:
				continue
			if not owner.settlement_founded:
				if world_grid is WorldGrid:
					SettlementSeeker.direct(world_grid, unit, owner)
				if owner.settlement_founded or unit.docked:
					occupied.erase(old_pos)
					continue
			if unit.task == ShipUnit.TASK_FISH and not unit.returning:
				var home_tile: Vector2i = world_grid.get_settlement_tile(home_idx)
				unit.explore_target = AiFishing.choose_ground(owner.exploration, old_pos, home_tile,
					_known_blockers(unit, ships, occupied, owner.exploration), unit.explore_target)
				if unit.explore_target == ExplorationNavigation.INVALID:
					unit.returning = true
				elif unit.explore_target == old_pos:
					var caught := FishingRules.fish(unit)
					ObserverLog.log_player(owner.id, "  [Fiske] '%s' fanget %d fisk (i lasten: %d)" % [unit.name, caught, unit.cargo_total()])
					continue
			var route := _plan_owned_route(world_grid, unit, owner, ships, occupied)
			if route.is_empty():
				if unit.task == ShipUnit.TASK_MARKET or (unit.task == ShipUnit.TASK_SEEK and not owner.settlement_founded):
					unit.stuck_turns += 1
					continue
				if not unit.returning and unit.target_player_index < 0 and unit.explore_target == ExplorationNavigation.INVALID:
					unit.returning = true
				else:
					unit.stuck_turns += 1
				continue
			unit.stuck_turns = 0
			var next: Vector2i = route[-1]
			var last_leg: Vector2i = next - route[-2]
			occupied.erase(old_pos)
			unit.heading_y = atan2(-last_leg.y, last_leg.x)
			unit.tile_pos = next
			unit.last_route = route
			occupied.append(next)
			on_unit_moved.call(unit, old_pos, next)
			moved_count += 1
			if unit.task == ShipUnit.TASK_MARKET and unit.market_phase == MarketVoyage.PHASE_TO_EDGE and unit.tile_pos == unit.market_edge:
				occupied.erase(unit.tile_pos)
				MarketVoyage.leave_map(unit)
			continue

		# Determine goal tiles based on ship state
		var goals: Array
		if returning and unit.is_outside:
			# Outside ships return to the nearest map edge to disappear
			goals = _get_edge_goals_for_outside_ship(world_grid, old_pos)
			if _is_at_map_edge(old_pos, world_grid):
				continue  # Already at edge (handled in to_exit above)
		elif returning and home_idx >= 0 and world_grid.has_method("get_water_tiles_near_settlement"):
			goals = world_grid.get_water_tiles_near_settlement(home_idx, 0.0, 4.0, [])
			if old_pos in goals:
				continue  # Already docked (handled in to_exit above)
		if goals.is_empty():
			# Navigate toward the assigned target settlement
			goals = _get_goal_water_tiles_for_unit(world_grid, unit)
			if old_pos in goals:
				continue  # Already at target, waiting for event to be generated

		var new_pos := _find_ship_destination(world_grid, old_pos, occupied, unit.heading_y, goals)
		if new_pos.x < 0 or new_pos.y < 0:
			# Stuck: reassign target after 2 turns without moving
			unit.stuck_turns += 1
			if unit.stuck_turns >= 2:
				unit.stuck_turns = 0
				var new_target := _pick_new_target(unit)
				if new_target >= 0:
					unit.target_player_index = new_target
					var pl = GameSession.players[new_target] if new_target < GameSession.players.size() else null
					var new_target_name: String = pl.display_name if pl else ("ai_%d" % new_target)
					ObserverLog.log_players([GameState.get_player_id_at_index(unit.home_player_index), GameState.get_player_id_at_index(new_target)], "  [Skip] '%s' sitter fast — ny destinasjon: '%s'" % [unit.name, new_target_name])
			continue
		unit.stuck_turns = 0

		occupied.erase(old_pos)
		unit.set_heading_toward(new_pos)
		unit.tile_pos = new_pos
		occupied.append(new_pos)
		on_unit_moved.call(unit, old_pos, new_pos)
		moved_count += 1
	return moved_count


## Route for a player's ship this turn: home when returning, else to a known target settlement,
## else toward an unexplored frontier. Clears target / explore_target when nothing is left to sail to.
static func _plan_owned_route(world_grid: Node, unit: ShipUnit, owner: Player, ships: Array[ShipUnit], occupied: Array) -> Array[Vector2i]:
	var knowledge := owner.exploration
	var blockers := _known_blockers(unit, ships, occupied, knowledge)
	var home_tile: Vector2i = world_grid.get_settlement_tile(unit.home_player_index)
	var budget: float = unit.tiles_per_turn(_fleet_has_sailship(ships, unit.home_player_index))
	if unit.returning:
		unit.explore_target = ExplorationNavigation.INVALID
		# Home return is always allowed, even for rowboats past local radius.
		return _authorize(world_grid, ExplorationNavigation.plan_route(knowledge, unit.tile_pos, blockers, home_tile, 4, budget), occupied)
	if unit.task == ShipUnit.TASK_MARKET:
		if unit.market_phase != MarketVoyage.PHASE_TO_EDGE or unit.market_edge.x < 0:
			return []
		return _authorize(world_grid, ExplorationNavigation.plan_route(knowledge, unit.tile_pos, blockers, unit.market_edge, 0, budget), occupied)
	if unit.task == ShipUnit.TASK_SEEK and not owner.settlement_founded:
		if unit.explore_target.x < 0 or unit.explore_target == unit.tile_pos:
			return []
		return _authorize(world_grid, ExplorationNavigation.plan_route(knowledge, unit.tile_pos, blockers, unit.explore_target, 0, budget), occupied)
	if unit.task == ShipUnit.TASK_FISH:
		# Fishing grounds already sit inside FishingRules (3–8); that is the rowboat local band (#116).
		return _authorize(world_grid, ExplorationNavigation.plan_route(knowledge, unit.tile_pos, blockers, unit.explore_target, 0, budget), occupied)
	var target_id := GameState.get_player_id_at_index(unit.target_player_index)
	var known := knowledge.known_settlements()
	if unit.target_player_index >= 0 and known.has(target_id):
		var record: Dictionary = known[target_id]
		var dest := Vector2i(int(record.x), int(record.y))
		var route := ExplorationNavigation.plan_route(knowledge, unit.tile_pos, blockers, dest, 4, budget)
		if not route.is_empty():
			unit.explore_target = ExplorationNavigation.INVALID
			return _authorize(world_grid, route, occupied)
	# No reachable known trade route: explore.
	unit.target_player_index = -1
	var avoid: Array = []
	for other in ships:
		if other != unit and other.home_player_index == unit.home_player_index and not other.docked:
			avoid.append(other.explore_target)
	unit.explore_target = ExplorationNavigation.choose_frontier(knowledge, unit.tile_pos, world_grid.grid_size, home_tile, unit.explore_target, avoid)
	if unit.explore_target == ExplorationNavigation.INVALID:
		return []
	return _authorize(world_grid, ExplorationNavigation.plan_route(knowledge, unit.tile_pos, blockers, unit.explore_target, 0, budget), occupied)


## True when this home already has at least one rigged sailship (rowboats may then go slower).
static func _fleet_has_sailship(ships: Array[ShipUnit], home_idx: int) -> bool:
	for other in ships:
		if other.home_player_index == home_idx and other.has_rig and not other.is_rowboat():
			return true
	return false


## Ships from the same settlement, plus any ship standing on water the owner can see right now.
static func _known_blockers(unit: ShipUnit, ships: Array[ShipUnit], occupied: Array, knowledge: ExplorationKnowledge) -> Array:
	var out: Array = ExplorationNavigation.known_blockers(knowledge, occupied)
	for other in ships:
		if other == unit or other.is_outside or other.docked or other.home_player_index != unit.home_player_index:
			continue
		if other.tile_pos.x < 0 or other.tile_pos in out:
			continue
		out.append(other.tile_pos)
	return out


## Keep the route when the real sea is open and the stop is free. A hidden ship or a hidden shoal
## refuses the move; the route is not searched again on the authoritative map.
static func _authorize(world_grid: Node, route: Array[Vector2i], occupied: Array) -> Array[Vector2i]:
	var clear := _clear_route(world_grid, route)
	if ExplorationNavigation.collides(clear, occupied):
		var none: Array[Vector2i] = []
		return none
	return clear


## Fish or trade, for a docked ship about to set out (AiFishing.choose_task).
static func _choose_task(unit: ShipUnit, ships: Array[ShipUnit]) -> String:
	var owner := GameState.get_player(GameState.get_player_id_at_index(unit.home_player_index))
	if owner == null:
		return ShipUnit.TASK_TRADE
	var fishing := 0
	for other in ships:
		if other != unit and other.home_player_index == unit.home_player_index and not other.docked and other.task == ShipUnit.TASK_FISH:
			fishing += FishingRules.yearly_catch(other.rom)
	return AiFishing.choose_task(SettlementEconomy.food_in(owner.resources), owner.langhus_population, fishing,
		unit.is_rowboat())


## The route if every leg is open water on the real map, else empty.
static func _clear_route(world_grid: Node, route: Array[Vector2i]) -> Array[Vector2i]:
	for i in range(1, route.size()):
		if not world_grid.is_path_clear(route[i - 1], route[i]):
			return []
	return route


static func _is_at_map_edge(tile_pos: Vector2i, world_grid: Node) -> bool:
	var gs = world_grid.get("grid_size") if world_grid else 0
	if gs <= 0:
		return false
	return tile_pos.x == 0 or tile_pos.x == gs - 1 or tile_pos.y == 0 or tile_pos.y == gs - 1


## Water the farm can see. Visitors used to aim at a 5-tile ring; the outer tiles are outside
## ExplorationKnowledge.HOME_RADIUS, so the ship arrived in the fog and the watcher saw nothing.
static func _visit_reach() -> float:
	return float(ExplorationKnowledge.HOME_RADIUS)


## Water tiles near this unit's target settlement. Falls back to human settlement if no target assigned.
static func _get_goal_water_tiles_for_unit(world_grid: Node, unit: ShipUnit) -> Array:
	var reach := _visit_reach()
	var target_idx: int = unit.target_player_index
	if target_idx >= 0 and world_grid.has_method("get_water_tiles_near_settlement"):
		var tiles: Array = world_grid.get_water_tiles_near_settlement(target_idx, 1.0, reach, [])
		if not tiles.is_empty():
			return tiles
	# Fallback: human settlement (for normal play where target_idx may not be set)
	if world_grid.has_method("get_human_settlement_tile") and world_grid.has_method("get_water_tiles_in_radius"):
		var langhus_tile: Vector2i = world_grid.get_human_settlement_tile()
		if langhus_tile.x >= 0:
			return world_grid.get_water_tiles_in_radius(langhus_tile, 1.0, reach, [])
	return []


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


## Find a destination for a ship.
## With a goal, take the step that gets closest to it (a short step onto the quay beats a long
## jump that only grazes the ring). Without a goal, keep the long step.
## Pass 1: heading-constrained (normal sailing forward).
## Pass 2: any direction + path-clear check (turn around / navigate out of bays).
## Pass 3: any adjacent water tile, no constraints (last resort in tight fjords).
static func _find_ship_destination(world_grid: Node, current_pos: Vector2i, occupied: Array, heading_y: float = 0.0, goal_water_tiles: Array = []) -> Vector2i:
	if not goal_water_tiles.is_empty():
		var current_dist := _min_dist_sq_to_goals(current_pos, goal_water_tiles)
		var closer := _improving_step(world_grid, current_pos, occupied, heading_y, goal_water_tiles, current_dist, true)
		if closer.x < 0:
			closer = _improving_step(world_grid, current_pos, occupied, heading_y, goal_water_tiles, current_dist, false)
		if closer.x >= 0:
			return closer
	var distances: Array[Dictionary] = _STEP_BANDS

	# Pass 1: prefer forward movement (heading within 180°)
	for dist in distances:
		var candidates = world_grid.get_water_tiles_in_radius(current_pos, dist.min, dist.max, occupied)
		var valid: Array[Vector2i] = _filter_safe_water_candidates(world_grid, current_pos, heading_y, occupied, candidates)
		if not valid.is_empty():
			return _pick_best_toward_goals(valid, goal_water_tiles)

	# Pass 2: allow any direction (U-turns / exiting bays), still require path clear
	for dist in distances:
		var candidates = world_grid.get_water_tiles_in_radius(current_pos, dist.min, dist.max, occupied)
		var valid: Array[Vector2i] = []
		for c in candidates:
			if c in occupied:
				continue
			if not world_grid.is_path_clear(current_pos, c):
				continue
			valid.append(c)
		valid = _filter_by_land_distance(world_grid, valid)
		if not valid.is_empty():
			return _pick_best_toward_goals(valid, goal_water_tiles)

	# Pass 3: any free adjacent water tile — last resort for very tight fjords
	var adjacent = world_grid.get_adjacent_water_tiles(current_pos)
	var free_adjacent: Array[Vector2i] = []
	for p in adjacent:
		if p not in occupied:
			free_adjacent.append(p)
	free_adjacent = _filter_by_land_distance(world_grid, free_adjacent)
	if not free_adjacent.is_empty():
		return _pick_best_toward_goals(free_adjacent, goal_water_tiles)

	return Vector2i(-1, -1)


## A water step that ends strictly closer to the goals than `current_dist`. Forward only, or any heading.
static func _improving_step(world_grid: Node, current_pos: Vector2i, occupied: Array, heading_y: float, goals: Array, current_dist: float, forward_only: bool) -> Vector2i:
	var best := Vector2i(-1, -1)
	var best_dist := current_dist
	for band in _STEP_BANDS:
		var min_r: float = float(band["min"])
		var max_r: float = float(band["max"])
		var candidates: Array = world_grid.get_water_tiles_in_radius(current_pos, min_r, max_r, occupied)
		var valid: Array[Vector2i] = []
		if forward_only:
			valid = _filter_safe_water_candidates(world_grid, current_pos, heading_y, occupied, candidates)
		else:
			for c in candidates:
				var tile: Vector2i = c
				if tile in occupied:
					continue
				if not world_grid.is_path_clear(current_pos, tile):
					continue
				valid.append(tile)
			valid = _filter_by_land_distance(world_grid, valid)
		for step in valid:
			var d: float = _min_dist_sq_to_goals(step, goals)
			if d < best_dist:
				best_dist = d
				best = step
	return best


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


## Goal tiles for a returning outside ship: the nearest edge water tile from current position.
static func _get_edge_goals_for_outside_ship(world_grid: Node, from_pos: Vector2i) -> Array:
	if not world_grid.has_method("get_nearest_edge_water_tile"):
		return []
	var edge_tile: Vector2i = world_grid.get_nearest_edge_water_tile(from_pos)
	if edge_tile.x < 0:
		return []
	return [edge_tile]


## Pick a new random target settlement index different from the ship's current home and current target.
static func _pick_new_target(unit: ShipUnit) -> int:
	var home_idx: int = unit.home_player_index
	var current_target: int = unit.target_player_index
	var player_count: int = GameSession.players.size()
	if player_count <= 1:
		return -1
	var options: Array[int] = []
	for i in player_count:
		if i != home_idx and i != current_target:
			options.append(i)
	if options.is_empty():
		# Fall back to any index except home
		for i in player_count:
			if i != home_idx:
				options.append(i)
	if options.is_empty():
		return -1
	return options[randi() % options.size()]
