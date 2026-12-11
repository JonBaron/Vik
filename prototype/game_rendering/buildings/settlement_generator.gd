class_name SettlementGenerator
extends RefCounted
## Farmyard (gårdstun) layout, separate from rendering: 2-10 buildings around an open yard with
## their doors facing the yard, and a naust by the shore with its gable door towards the water.
## Pure data in, data out; build the nodes with build_nodes() (or BuildingGenerator.build()).
##
## Each building's function, variant and placement attempts come from (seed, id) alone, and
## buildings are placed in id order, so layout(seed, n + k, existing = layout(seed, n)) keeps the
## first n buildings exactly where they were. A building that cannot be placed after MAX_TRIES
## attempts is returned with "ok" = false (deterministically) and takes no space.
##
## Checks per building: rotated footprints incl. roof overhang and PADDING must not overlap, nor may
## any footprint cover another building's entrance zone; the slope under the walls must be within
## BuildingSite.DEFAULT_MAX_DROP (NAUST_MAX_DROP for the naust); the ground under the walls must be
## above the water; with max_radius, the whole footprint must lie within that distance of `center`.

const MAX_TRIES: int = 40
const PADDING: float = 1.5
const ENTRANCE_DEPTH: float = 3.0
const DRY_MARGIN: float = 0.3
## A naust stands on the shore slope with its sea gable raised on taller stones.
const NAUST_MAX_DROP: float = 2.0
## Functions for ids 1, 2, ... (id 0 is always the langhus)
const ORDER: Array = ["stue", "bur", "fjos", "smie", "bur", "stue", "fjos", "bur", "smie"]


## ground: Callable(x, z) -> height in settlement (world) space; the yard is centred on `center`.
## Returns an Array of entries: {"id", "function", "method", "params", "position" (Vector3, y =
## floor origin), "yaw", "size" (footprint incl. roof), "ok", "reason"}.
static func layout(seed: int, count: int, ground: Callable, water_level: float = -INF,
		center := Vector2.ZERO, existing: Array = [], max_radius: float = INF) -> Array:
	count = clampi(count, 2, 10)
	var out: Array = existing.duplicate(true)
	var placed: Array = out.filter(func(e: Dictionary) -> bool: return e.ok)
	var has_naust := out.any(func(e: Dictionary) -> bool: return e.function == "naust")
	var yard := 7.0 + count * 0.9
	var bounds := {"center": center, "radius": max_radius}
	for id in range(out.size(), count):
		var rng := RandomNumberGenerator.new()
		rng.seed = hash([seed, id, "settlement"])
		var function: String = ORDER[(id - 1) % ORDER.size()] if id > 0 else "langhus"
		var want_naust := not has_naust and id == count - 1 and water_level > -INF
		if want_naust:
			function = "naust"
		var spec := BuildingGenerator.params(function, hash([seed, id]))
		var entry := {"id": id, "function": function, "method": spec.method, "params": spec.params,
			"position": Vector3.ZERO, "yaw": 0.0, "size": BuildingGenerator.footprint(spec.method, spec.params),
			"ok": false, "reason": ""}
		if want_naust:
			_place_naust(entry, rng, ground, water_level, bounds, yard, placed)
			has_naust = entry.ok
		else:
			_place_around_yard(entry, rng, ground, water_level, bounds, yard, placed)
		if entry.ok:
			placed.append(entry)
		out.append(entry)
	return out


## Builds the placed buildings as children of a new Node3D (entries with ok = false are skipped).
static func build_nodes(entries: Array, ground: Callable) -> Node3D:
	var root := Node3D.new()
	root.name = "Settlement"
	for e: Dictionary in entries:
		if not e.ok:
			continue
		var basis := Basis(Vector3.UP, e.yaw)
		var pos: Vector3 = e.position
		var local := func(x: float, z: float) -> float:
			var w: Vector3 = pos + basis * Vector3(x, 0.0, z)
			return float(ground.call(w.x, w.z)) - pos.y
		var node := BuildingGenerator.generator_build(e.method, e.params, local)
		node.name = "%s_%d" % [e.function, e.id]
		node.transform = Transform3D(basis, pos)
		node.set_meta("function", e.function)
		node.set_meta("method", e.method)
		root.add_child(node)
	return root


static func _place_around_yard(e: Dictionary, rng: RandomNumberGenerator, ground: Callable, water: float,
		bounds: Dictionary, yard: float, placed: Array) -> void:
	var center: Vector2 = bounds.center
	var q := BuildingGenerator.validated(e.method, e.params)
	var gable_door: bool = q.door_wall == "gable"
	var start := rng.randf() * TAU
	for t in MAX_TRIES:
		# Spiral outwards a little as attempts fail.
		var ang := start + t * 2.39996
		var dist := yard + float(q.width) * 0.5 + t * 0.35
		var dir := Vector2(cos(ang), sin(ang))
		var pos := center + dir * dist
		var to_yard := -dir
		var yaw := _yaw_facing(to_yard, gable_door)
		if _try(e, q, pos, yaw, ground, water, placed, bounds):
			return
	e.reason = "no free spot around the yard"


## Naust: down-slope from the yard to where the ground is just above the water, gable door (+X)
## pointing at the sea.
static func _place_naust(e: Dictionary, rng: RandomNumberGenerator, ground: Callable, water: float,
		bounds: Dictionary, yard: float, placed: Array) -> void:
	var center: Vector2 = bounds.center
	var q := BuildingGenerator.validated(e.method, e.params)
	var dirs: Array = []
	for k in 16:
		var a := TAU * k / 16.0 + rng.randf_range(-0.05, 0.05)
		var d := Vector2(cos(a), sin(a))
		var g: float = ground.call(center.x + d.x * yard * 2.5, center.y + d.y * yard * 2.5)
		dirs.append([g, d])
	dirs.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
	for pick in dirs.slice(0, 5):
		var d: Vector2 = pick[1]
		var dist := yard
		while dist < yard * 6.0:
			var at := center + d * dist
			var tip := at + d * float(q.length) * 0.5
			if float(ground.call(tip.x, tip.y)) < water + 0.6:
				var yaw := _yaw_facing(d, true)
				for back in 12:
					if _try(e, q, at - d * back, yaw, ground, water, placed, bounds):
						return
				break
			dist += 1.0
	e.reason = "no shore spot for the naust"


## Local +Z (long-wall door) or +X (gable door) turned to point along `dir`.
static func _yaw_facing(dir: Vector2, gable_door: bool) -> float:
	if gable_door:
		return atan2(-dir.y, dir.x)
	return atan2(dir.x, dir.y)


static func _try(e: Dictionary, q: Dictionary, pos: Vector2, yaw: float, ground: Callable, water: float, placed: Array,
		bounds: Dictionary) -> bool:
	var size: Vector2 = e.size
	for corner in _rect(pos, yaw, size):
		if corner.distance_to(bounds.center) > bounds.radius:
			return false
	var basis := Basis(Vector3.UP, yaw)
	var local := func(x: float, z: float) -> float:
		var w: Vector3 = Vector3(pos.x, 0.0, pos.y) + basis * Vector3(x, 0.0, z)
		return float(ground.call(w.x, w.z))
	var max_drop := NAUST_MAX_DROP if e.function == "naust" else BuildingSite.DEFAULT_MAX_DROP
	var site := BuildingSite.evaluate(local, q.length, q.width, max_drop)
	if not site.ok or site.low_y < water + DRY_MARGIN:
		return false
	var rect := _rect(pos, yaw, size + Vector2(PADDING, PADDING))
	var entrance := _entrance(pos, yaw, q)
	for other: Dictionary in placed:
		var o_pos := Vector2(other.position.x, other.position.z)
		var o_rect := _rect(o_pos, other.yaw, (other.size as Vector2) + Vector2(PADDING, PADDING))
		if _overlap(rect, o_rect) or _overlap(rect, _entrance(o_pos, other.yaw, BuildingGenerator.validated(other.method, other.params))):
			return false
		if _overlap(entrance, o_rect):
			return false
	e.position = Vector3(pos.x, site.origin_y, pos.y)
	e.yaw = yaw
	e.ok = true
	e.reason = ""
	return true


## Oriented rectangle as its four corners (x, z).
static func _rect(c: Vector2, yaw: float, size: Vector2) -> PackedVector2Array:
	var ax := Vector2(cos(yaw), -sin(yaw)) * size.x * 0.5   # local +X in world (x, z)
	var az := Vector2(sin(yaw), cos(yaw)) * size.y * 0.5    # local +Z in world (x, z)
	return PackedVector2Array([c - ax - az, c + ax - az, c + ax + az, c - ax + az])


## Area in front of the door that must stay free.
static func _entrance(c: Vector2, yaw: float, q: Dictionary) -> PackedVector2Array:
	var ax := Vector2(cos(yaw), -sin(yaw))
	var az := Vector2(sin(yaw), cos(yaw))
	if q.door_wall == "gable":
		var front := c + ax * (float(q.length) * 0.5 + ENTRANCE_DEPTH * 0.5)
		return _rect(front, yaw, Vector2(ENTRANCE_DEPTH, float(q.door_width) + 1.5))
	var off: float = clampf(float(q.door_offset), -0.5, 0.5) * float(q.length)
	var front := c + ax * off + az * (float(q.width) * 0.5 + ENTRANCE_DEPTH * 0.5)
	return _rect(front, yaw, Vector2(float(q.door_width) + 1.5, ENTRANCE_DEPTH))


## Separating axis test for two convex quads.
static func _overlap(a: PackedVector2Array, b: PackedVector2Array) -> bool:
	for poly in [a, b]:
		for i in 4:
			var edge: Vector2 = poly[(i + 1) % 4] - poly[i]
			var axis := Vector2(-edge.y, edge.x)
			var a_lo := INF
			var a_hi := -INF
			var b_lo := INF
			var b_hi := -INF
			for pt in a:
				var d := axis.dot(pt)
				a_lo = minf(a_lo, d)
				a_hi = maxf(a_hi, d)
			for pt in b:
				var d := axis.dot(pt)
				b_lo = minf(b_lo, d)
				b_hi = maxf(b_hi, d)
			if a_hi <= b_lo or b_hi <= a_lo:
				return false
	return true
