class_name ExplorationNavigation
extends RefCounted
## Pure knowledge-based BFS. No world or registry reference.
const DIRECTIONS := [Vector2i.RIGHT, Vector2i.DOWN, Vector2i.LEFT, Vector2i.UP]
const MAX_STEP := 3
const INVALID := Vector2i(-1, -1)

static func is_water(knowledge: ExplorationKnowledge, pos: Vector2i) -> bool:
	return knowledge.terrain_at(pos) in ["coast", "deep_sea"]

static func next_step(knowledge: ExplorationKnowledge, start: Vector2i, size: int,
		occupied: Array, destination: Vector2i = INVALID, arrival_radius: int = 4) -> Vector2i:
	if not is_water(knowledge, start):
		return INVALID
	var queue: Array[Vector2i] = [start]
	var previous := {start: start}
	var cursor := 0
	var goal := INVALID
	while cursor < queue.size():
		var pos := queue[cursor]
		cursor += 1
		if destination != INVALID:
			if pos.distance_squared_to(destination) <= arrival_radius * arrival_radius:
				goal = pos
				break
		elif pos != start and _is_frontier(knowledge, pos, size):
			goal = pos
			break
		for direction in DIRECTIONS:
			var next: Vector2i = pos + direction
			if previous.has(next) or next in occupied or not is_water(knowledge, next):
				continue
			previous[next] = pos
			queue.append(next)
	if goal == INVALID or goal == start:
		return INVALID
	var path: Array[Vector2i] = []
	while goal != start:
		path.push_front(goal)
		goal = previous[goal]
	# Movement is straight; do not skip corners or unobserved tiles.
	var result := path[0]
	var direction := result - start
	for i in range(1, mini(MAX_STEP, path.size())):
		if path[i] - path[i - 1] != direction:
			break
		result = path[i]
	return result

static func _is_frontier(knowledge: ExplorationKnowledge, pos: Vector2i, size: int) -> bool:
	# A ship sees three tiles; a known water tile is useful if sailing there reveals more.
	for x in range(maxi(0, pos.x - 3), mini(size, pos.x + 4)):
		for y in range(maxi(0, pos.y - 3), mini(size, pos.y + 4)):
			var at := Vector2i(x, y)
			if at.distance_squared_to(pos) <= 9 and not knowledge.is_discovered(at):
				return true
	return false
