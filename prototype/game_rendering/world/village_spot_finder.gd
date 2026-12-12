class_name VillageSpotFinder
extends RefCounted
## Where people may stand around a farm. Data in, data out: heights come from a callable
## `height_at(x, z) -> float`, so this can be tested without a world scene.


const HOUSE_HALF := Vector2(13.0, 10.0)
const RINGS: Array[float] = [5.0, 9.0, 13.0, 17.0, 21.0, 25.0]
const FAMILY_RINGS: int = 2
const SPOT_SPACING: float = 5.0
const MIN_DRY_HEIGHT: float = 0.6
const MAX_SLOPE: float = 0.4
const BUILDING_CLEARANCE: float = 1.5
const BEACHED_SHIP_CLEARANCE: float = 12.0
const IDLE_RINGS: Array[float] = [6.0, 11.0, 16.0]


## Ground footprint of the longhouse model (world XZ rect). `marker` null uses HOUSE_HALF.
func _house_footprint(marker: Node3D, center: Vector3) -> Rect2:
	var fallback := Rect2(center.x - HOUSE_HALF.x, center.z - HOUSE_HALF.y, HOUSE_HALF.x * 2.0, HOUSE_HALF.y * 2.0)
	if marker == null:
		return fallback
	var box := AABB()
	var first := true
	for mi in marker.find_children("*", "MeshInstance3D", true, false):
		var b: AABB = (mi as MeshInstance3D).global_transform * (mi as MeshInstance3D).get_aabb()
		box = b if first else box.merge(b)
		first = false
	if first:
		return fallback
	return Rect2(box.position.x, box.position.z, box.size.x, box.size.z)


## Ground rects (world XZ, with a little clearance) of the farmstead's other buildings and naust.
## `candidates` is the world root's children plus each Farmstead_* child's children, in that order.
func _farmstead_rects(candidates: Array, settlement_index: int) -> Array[Rect2]:
	var out: Array[Rect2] = []
	for node in candidates:
		if not node.is_in_group(WorldSettlementMarkers.SCENERY_GROUP) or node.has_meta("player_index") \
				or node.get_meta("settlement_index", -1) != settlement_index:
			continue
		var r := _mesh_rect(node as Node3D)
		if r.has_area():
			out.append(r.grow(BUILDING_CLEARANCE))
	return out


func _mesh_rect(node: Node3D) -> Rect2:
	var box := AABB()
	var first := true
	for mi in node.find_children("*", "MeshInstance3D", true, false):
		var b: AABB = (mi as MeshInstance3D).global_transform * (mi as MeshInstance3D).get_aabb()
		box = b if first else box.merge(b)
		first = false
	return Rect2() if first else Rect2(box.position.x, box.position.z, box.size.x, box.size.z)


## Standing spots on dry, gentle ground in rings around the house, nearest ring first; each ring
## starts at a seeded angle so villages do not all line up the same way.
func _find_spots(house: Rect2, buildings: Array[Rect2], village_index: int, water: float, height_at: Callable) -> Dictionary:
	var spots: Array[Vector3] = []
	var ring_of: Array[int] = []
	var rng := RandomNumberGenerator.new()
	rng.seed = village_index * 7919 + 17
	var c := house.get_center()
	for ri in RINGS.size():
		var a := house.size.x * 0.5 * sqrt(2.0) * 0.85 + RINGS[ri]
		var b := house.size.y * 0.5 * sqrt(2.0) * 0.85 + RINGS[ri]
		var perimeter := PI * (3.0 * (a + b) - sqrt((3.0 * a + b) * (a + 3.0 * b)))
		var count := maxi(6, int(perimeter / SPOT_SPACING))
		var phase := rng.randf() * TAU
		for k in count:
			var t := phase + TAU * k / count
			var x := c.x + cos(t) * a + rng.randf_range(-1.2, 1.2)
			var z := c.y + sin(t) * b + rng.randf_range(-1.2, 1.2)
			if house.grow(3.0).has_point(Vector2(x, z)) or buildings.any(func(r: Rect2) -> bool: return r.has_point(Vector2(x, z))):
				continue
			var h: float = height_at.call(x, z)
			if h < water + MIN_DRY_HEIGHT or not _gentle(x, z, h, height_at):
				continue
			spots.append(Vector3(x, h, z))
			ring_of.append(ri)
	return {"spots": spots, "ring_of": ring_of}


## Spots for idle families on square rings just outside the farm's 3x3 tiles (rings RINGS.size() and up).
func _add_outside_spots(found: Dictionary, mid: Vector2, tile_size: float, house: Rect2, buildings: Array[Rect2],
		village_index: int, water: float, height_at: Callable) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = village_index * 6007 + 29
	for ri in IDLE_RINGS.size():
		var half := tile_size * 1.5 + IDLE_RINGS[ri]
		var perimeter := 8.0 * half
		var count := int(perimeter / SPOT_SPACING)
		var phase := rng.randf() * perimeter
		for k in count:
			var u := fposmod(phase + perimeter * k / count, perimeter)
			var side := int(u / (2.0 * half))
			var along := fmod(u, 2.0 * half) - half
			var corner: Array[Vector2] = [Vector2(along, -half), Vector2(half, along), Vector2(-along, half), Vector2(-half, -along)]
			var p := mid + corner[side] + Vector2(rng.randf_range(-1.0, 1.0), rng.randf_range(-1.0, 1.0))
			if house.grow(3.0).has_point(p) or buildings.any(func(r: Rect2) -> bool: return r.has_point(p)):
				continue
			var h: float = height_at.call(p.x, p.y)
			if h < water + MIN_DRY_HEIGHT or not _gentle(p.x, p.y, h, height_at):
				continue
			found.spots.append(Vector3(p.x, h, p.y))
			found.ring_of.append(RINGS.size() + ri)


func _blocked(x: float, z: float, avoid: Array, radius: float = 9.0) -> bool:
	for p in avoid:
		if Vector2(x - p.x, z - p.z).length() < radius:
			return true
	return false


func _gentle(x: float, z: float, h: float, height_at: Callable) -> bool:
	for d in [Vector2(1.5, 0), Vector2(-1.5, 0), Vector2(0, 1.5), Vector2(0, -1.5)]:
		if absf(height_at.call(x + d.x, z + d.y) - h) > MAX_SLOPE * 1.5:
			return false
	return true


## A free spot picked by the family's seed, or -1: working families on the inner rings around the
## house, idle ones on the first ring outside the 3x3 tiles. Else the nearest free one on their side.
## `ships` are beached-ship positions (Vector3). Marks the chosen spot used.
func _take_family_spot(v: Dictionary, family_seed: int, idle: bool, ships: Array) -> int:
	var lo := RINGS.size() if idle else 0
	var hi := RINGS.size() + 1 if idle else FAMILY_RINGS
	var free: Array[int] = []
	var spots: Array[Vector3] = v.spots
	for i in spots.size():
		if v.ring_of[i] >= lo and v.ring_of[i] < hi and not v.used.has(i) \
				and not _blocked(spots[i].x, spots[i].z, ships, BEACHED_SHIP_CLEARANCE):
			free.append(i)
	if free.is_empty():
		var near := _take_spot(v, v.center, ships, lo)
		return near if near >= 0 else _take_spot(v, v.center, ships)
	var spot: int = free[absi(family_seed) % free.size()]
	v.used[spot] = true
	return spot


## Nearest free spot to `near` on ring `min_ring` or further out, or -1. Marks it used.
func _take_spot(v: Dictionary, near: Vector3, ships: Array, min_ring: int = 0) -> int:
	var best := -1
	var best_d := INF
	var spots: Array[Vector3] = v.spots
	for i in spots.size():
		if v.used.has(i) or v.ring_of[i] < min_ring or _blocked(spots[i].x, spots[i].z, ships, BEACHED_SHIP_CLEARANCE):
			continue
		var d := Vector2(spots[i].x - near.x, spots[i].z - near.z).length()
		if d < best_d:
			best_d = d
			best = i
	if best >= 0:
		v.used[best] = true
	return best
