class_name ExplorationNavigation
extends RefCounted
## Pure knowledge-based route planning. No world or registry reference.
const DIRECTIONS := [Vector2i.RIGHT, Vector2i.DOWN, Vector2i.LEFT, Vector2i.UP]
const INVALID := Vector2i(-1, -1)
## A ship sees this many tiles around it (ExplorationKnowledge.SHIP_RADIUS).
const SIGHT := 3
## How much a tile of distance from home is worth against a tile of sailing: >0 favours going outward.
const OUTWARD_WEIGHT := 0.6
## Extra cost for a frontier within SPREAD_RADIUS of another ship's target, so ships fan out.
const SPREAD_PENALTY := 12.0
const SPREAD_RADIUS := 6

static func is_water(knowledge: ExplorationKnowledge, pos: Vector2i) -> bool:
	return knowledge.terrain_at(pos) in ["coast", "deep_sea"]


## Occupied tiles the sailor can see. A ship outside current sight is not a planning obstacle.
static func known_blockers(knowledge: ExplorationKnowledge, occupied: Array) -> Array:
	var out: Array = []
	for pos in occupied:
		if pos is Vector2i and knowledge.is_visible(pos):
			out.append(pos)
	return out


## True when the planned stop is already taken. The route is not rewritten around the obstacle.
static func collides(route: Array[Vector2i], occupied: Array) -> bool:
	return route.size() >= 2 and route[route.size() - 1] in occupied


## Corners of a route toward `goal` (or the first tile within arrival_radius of it) on known water,
## at most max_tiles long. Starts with `start`; empty when no route exists or the ship cannot move.
static func plan_route(knowledge: ExplorationKnowledge, start: Vector2i, occupied: Array, goal: Vector2i,
		arrival_radius: int, max_tiles: float) -> Array[Vector2i]:
	var none: Array[Vector2i] = []
	if not is_water(knowledge, start) or goal == INVALID:
		return none
	var previous := {start: start}
	var queue: Array[Vector2i] = [start]
	var cursor := 0
	var reached := INVALID
	while cursor < queue.size():
		var pos := queue[cursor]
		cursor += 1
		if pos.distance_squared_to(goal) <= arrival_radius * arrival_radius:
			reached = pos
			break
		for direction in DIRECTIONS:
			var next: Vector2i = pos + direction
			if previous.has(next) or not is_water(knowledge, next):
				continue
			previous[next] = pos
			queue.append(next)
	if reached == INVALID or reached == start:
		return none
	var path: Array[Vector2i] = [reached]
	while path[0] != start:
		path.push_front(previous[path[0]])
	return _limit(knowledge, _straighten(knowledge, path), occupied, max_tiles)


## Frontier tile to explore: known water where sailing reveals unknown tiles. Keeps `previous`
## while it is still a reachable frontier; otherwise prefers tiles far from home and away from `avoid`
## (other ships' targets). INVALID when nothing is left to explore.
static func choose_frontier(knowledge: ExplorationKnowledge, start: Vector2i, size: int, home: Vector2i,
		previous: Vector2i = INVALID, avoid: Array = []) -> Vector2i:
	if not is_water(knowledge, start):
		return INVALID
	var distance := {start: 0}
	var queue: Array[Vector2i] = [start]
	var cursor := 0
	var best := INVALID
	var best_score := INF
	while cursor < queue.size():
		var pos := queue[cursor]
		cursor += 1
		var steps: int = distance[pos]
		if pos != start and _is_frontier(knowledge, pos, size):
			if pos == previous:
				return previous
			var score := float(steps) - OUTWARD_WEIGHT * Vector2(pos - home).length()
			for other in avoid:
				if other is Vector2i and other != INVALID and pos.distance_squared_to(other) <= SPREAD_RADIUS * SPREAD_RADIUS:
					score += SPREAD_PENALTY
			if score < best_score:
				best_score = score
				best = pos
		for direction in DIRECTIONS:
			var next: Vector2i = pos + direction
			if distance.has(next) or not is_water(knowledge, next):
				continue
			distance[next] = steps + 1
			queue.append(next)
	return best


## True if every tile on the straight line from a to b is known water.
static func is_line_clear(knowledge: ExplorationKnowledge, a: Vector2i, b: Vector2i) -> bool:
	for pos in ExplorationKnowledge.route_tiles(a, b):
		if not is_water(knowledge, pos):
			return false
	return true


static func _is_frontier(knowledge: ExplorationKnowledge, pos: Vector2i, size: int) -> bool:
	for x in range(maxi(0, pos.x - SIGHT), mini(size, pos.x + SIGHT + 1)):
		for y in range(maxi(0, pos.y - SIGHT), mini(size, pos.y + SIGHT + 1)):
			var at := Vector2i(x, y)
			if at.distance_squared_to(pos) <= SIGHT * SIGHT and not knowledge.is_discovered(at):
				return true
	return false


## Replace the grid path by the fewest straight legs over known water (string pulling).
static func _straighten(knowledge: ExplorationKnowledge, path: Array[Vector2i]) -> Array[Vector2i]:
	var corners: Array[Vector2i] = [path[0]]
	var anchor := 0
	while anchor < path.size() - 1:
		var far := anchor + 1
		for i in range(path.size() - 1, anchor + 1, -1):
			if is_line_clear(knowledge, path[anchor], path[i]):
				far = i
				break
		corners.append(path[far])
		anchor = far
	return corners


## Cut the route after max_tiles of sailing; the ship must not stop on an occupied tile. A straight line
## to a tile inside a leg is not always part of that leg, so the last leg must be clear on its own.
static func _limit(knowledge: ExplorationKnowledge, corners: Array[Vector2i], occupied: Array, max_tiles: float) -> Array[Vector2i]:
	var tiles: Array[Vector2i] = [corners[0]]
	var leg_end: Array[int] = []
	var travelled := 0.0
	for c in range(1, corners.size()):
		var line := ExplorationKnowledge.route_tiles(corners[c - 1], corners[c])
		for i in range(1, line.size()):
			travelled += Vector2(line[i] - line[i - 1]).length()
			if travelled > max_tiles + 0.01:
				break
			tiles.append(line[i])
			leg_end.append(c)
		if travelled > max_tiles + 0.01:
			break
	var stop := tiles.size() - 1
	while stop > 0 and (tiles[stop] in occupied or not is_line_clear(knowledge, corners[leg_end[stop - 1] - 1], tiles[stop])):
		stop -= 1
	var out: Array[Vector2i] = []
	if stop == 0:
		return out
	out.append(corners[0])
	for c in range(1, leg_end[stop - 1]):
		out.append(corners[c])
	out.append(tiles[stop])
	return out
