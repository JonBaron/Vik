class_name SettlementSite
extends RefCounted
## Where a first farm may stand. Absolute checks reject a site; the score only ranks the ones that pass.
## The map is not changed here. Flattening a site that already passed is the existing farm model, and it
## happens when the farm is founded, not while the world is generated.

## Chebyshev distance between farm centers. The land terrace is the 3x3 itself, so 3 keeps the
## yards from overlapping and one founding from rewriting the next yard.
const MIN_SEPARATION := 3

const OK := "ok"
const OFF_MAP := "off_map"
const NOT_LAND := "not_land"
const TOO_STEEP := "too_steep"
const NO_SEA := "no_sea"
const TOO_CLOSE := "too_close"
const OCCUPIED := "occupied"
const UNKNOWN := "unknown"
const SHIP_ABSENT := "ship_absent"

## Reasons that will not change if the same ship comes back. A ship that has not arrived yet is not one of them.
const PERMANENT: Array[String] = [OFF_MAP, NOT_LAND, TOO_STEEP, NO_SEA, TOO_CLOSE, OCCUPIED]


## Authoritative report for one center. `others` are farms already founded, (-1, -1) slots ignored.
## The reason is a code, not a dump of tiles the player has not seen.
static func assess(grid: WorldGrid, center: Vector2i, others: Array[Vector2i]) -> Dictionary:
	if grid == null or center.x < 0 or center.y < 0 or center.x >= grid.grid_size or center.y >= grid.grid_size:
		return _report(OFF_MAP, -1.0)
	var rise: float = grid.land_rise(center)
	if rise < 0.0:
		return _report(NOT_LAND, -1.0)
	if rise > WorldGrid.SETTLEMENT_MAX_RISE:
		return _report(TOO_STEEP, -1.0)
	if grid.sea_ring_index(center) < 0:
		return _report(NO_SEA, -1.0)
	for other in others:
		if other.x < 0 or other.y < 0:
			continue
		if other == center:
			return _report(OCCUPIED, -1.0)
		if maxi(absi(center.x - other.x), absi(center.y - other.y)) < MIN_SEPARATION:
			return _report(TOO_CLOSE, -1.0)
	var landings := open_landings(grid, center)
	var score := (WorldGrid.SETTLEMENT_MAX_RISE - rise) + float(landings.size()) * 0.5 + float(_shelter(grid, landings)) * 2.0
	return _report(OK, score)


## True when every tile of the 3x3 has been seen. Slope is only read after this, and only for those tiles.
static func fully_known(knowledge: ExplorationKnowledge, center: Vector2i) -> bool:
	if knowledge == null:
		return false
	for dx in range(-1, 2):
		for dy in range(-1, 2):
			var pos := center + Vector2i(dx, dy)
			var terrain := knowledge.terrain_at(pos)
			if terrain == "" or _is_water_id(terrain):
				return false
	return true


## Rank a site from tiles this player has already seen. An unseen 3x3 is `unknown` and is not scored.
static func known_report(grid: WorldGrid, knowledge: ExplorationKnowledge, center: Vector2i) -> Dictionary:
	if not fully_known(knowledge, center):
		return _report(UNKNOWN, -1.0)
	var rise: float = grid.land_rise(center)
	if rise < 0.0:
		return _report(NOT_LAND, -1.0)
	if rise > WorldGrid.SETTLEMENT_MAX_RISE:
		return _report(TOO_STEEP, -1.0)
	var landings := known_landings(knowledge, center)
	if landings.is_empty():
		return _report(NO_SEA, -1.0)
	var score := (WorldGrid.SETTLEMENT_MAX_RISE - rise) + float(landings.size()) * 0.5 + float(_known_shelter(knowledge, landings)) * 2.0
	return _report(OK, score)


## Best center the player has seen and not already rejected. Tie: smaller x, then smaller y.
static func best_known(grid: WorldGrid, knowledge: ExplorationKnowledge, rejected: Array[Vector2i]) -> Vector2i:
	var best := Vector2i(-1, -1)
	var best_score := -1.0
	if grid == null or knowledge == null:
		return best
	for pos in knowledge.known_tiles():
		var center: Vector2i = pos
		if center in rejected:
			continue
		var report := known_report(grid, knowledge, center)
		if str(report.reason) != OK:
			continue
		var score: float = report.score
		if best.x < 0 or score > best_score + 0.001 or (absf(score - best_score) <= 0.001 and _before(center, best)):
			best = center
			best_score = score
	return best


## Open-sea water just outside the 3x3. The ship founds from one of these, on any side that is navigable.
static func open_landings(grid: WorldGrid, center: Vector2i) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	for dx in range(-2, 3):
		for dy in range(-2, 3):
			if maxi(absi(dx), absi(dy)) != 2:
				continue
			var pos := center + Vector2i(dx, dy)
			if grid.is_open_sea(pos):
				out.append(pos)
	return out


## Water the player has seen just outside the 3x3. A pond they have not sailed past still looks like water;
## the command rejects it without describing the rest of the coast.
static func known_landings(knowledge: ExplorationKnowledge, center: Vector2i) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	for dx in range(-2, 3):
		for dy in range(-2, 3):
			if maxi(absi(dx), absi(dy)) != 2:
				continue
			var pos := center + Vector2i(dx, dy)
			if _is_water_id(knowledge.terrain_at(pos)):
				out.append(pos)
	return out


static func ship_is_present(grid: WorldGrid, unit: ShipUnit, center: Vector2i) -> bool:
	if unit == null or unit.docked or unit.crew_ids.is_empty():
		return false
	return unit.tile_pos in open_landings(grid, center)


## Sites that pass the absolute checks and sit at least MIN_SEPARATION apart. Not assigned to anyone.
static func packed_centers(grid: WorldGrid) -> Array[Vector2i]:
	var raw: Array[Dictionary] = []
	if grid == null:
		return []
	for x in grid.grid_size:
		for y in grid.grid_size:
			var center := Vector2i(x, y)
			var rise: float = grid.land_rise(center)
			if rise < 0.0 or rise > WorldGrid.SETTLEMENT_MAX_RISE:
				continue
			if grid.sea_ring_index(center) < 0:
				continue
			raw.append({"pos": center, "score": WorldGrid.SETTLEMENT_MAX_RISE - rise})
	raw.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		var sa: float = a.score
		var sb: float = b.score
		if absf(sa - sb) > 0.001:
			return sa > sb
		var pa: Vector2i = a.pos
		var pb: Vector2i = b.pos
		return _before(pa, pb))
	var picked: Array[Vector2i] = []
	for row in raw:
		var pos: Vector2i = row.pos
		var clear := true
		for other in picked:
			if maxi(absi(pos.x - other.x), absi(pos.y - other.y)) < MIN_SEPARATION:
				clear = false
				break
		if clear:
			picked.append(pos)
	return picked


## One edge-water tile per player. Seeded, sorted, and spaced so two ships do not start on the same tile.
## Positions are not written into anyone else's map.
static func edge_starts(grid: WorldGrid, count: int, world_seed: int) -> Array[Vector2i]:
	var edges: Array[Vector2i] = []
	if grid == null or count <= 0:
		return edges
	var size := grid.grid_size
	for x in size:
		for y in size:
			if x != 0 and x != size - 1 and y != 0 and y != size - 1:
				continue
			var pos := Vector2i(x, y)
			if _is_water_id(grid.get_terrain_at(pos)):
				edges.append(pos)
	if edges.is_empty():
		return edges
	var start := absi(world_seed) % edges.size()
	var step := maxi(1, edges.size() / count)
	var used := {}
	var index := start
	var out: Array[Vector2i] = []
	for _i in count:
		var guard := 0
		while used.has(index) and guard < edges.size():
			index = (index + 1) % edges.size()
			guard += 1
		if used.has(index):
			break
		used[index] = true
		out.append(edges[index])
		index = (index + step) % edges.size()
	return out


static func _shelter(grid: WorldGrid, landings: Array[Vector2i]) -> int:
	var shelter := 0
	for landing in landings:
		for dx in range(-1, 2):
			for dy in range(-1, 2):
				if dx == 0 and dy == 0:
					continue
				var pos := landing + Vector2i(dx, dy)
				if pos.x < 0 or pos.y < 0 or pos.x >= grid.grid_size or pos.y >= grid.grid_size:
					continue
				if not _is_water_id(grid.get_terrain_at(pos)):
					shelter += 1
	return shelter


static func _known_shelter(knowledge: ExplorationKnowledge, landings: Array[Vector2i]) -> int:
	var shelter := 0
	for landing in landings:
		for dx in range(-1, 2):
			for dy in range(-1, 2):
				if dx == 0 and dy == 0:
					continue
				var terrain := knowledge.terrain_at(landing + Vector2i(dx, dy))
				if terrain != "" and not _is_water_id(terrain):
					shelter += 1
	return shelter


static func _is_water_id(terrain_id: String) -> bool:
	return terrain_id == Tiles.Coast.Id or terrain_id == Tiles.DeepSea.Id


static func _before(a: Vector2i, b: Vector2i) -> bool:
	return a.x < b.x or (a.x == b.x and a.y < b.y)


static func _report(reason: String, score: float) -> Dictionary:
	return {"reason": reason, "score": score}
