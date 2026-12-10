class_name BuildingFoundation
extends RefCounted
## Foundations shared by the building generators. Local building space (X along the ridge, wall
## lines at x = ±L/2 and z = ±W/2); `ground` is a Callable(x: float, z: float) -> float giving the
## terrain height in that space (BuildingSite.flat() for flat ground).
##   "drystone" - low continuous ring wall of unmortared stones down to the ground, with an
##                earth-filled platform inside
##   "pads"     - single stones under the sills (punktfundament)
##   "none"     - nothing (earthfast posts stand in the ground)

const KINDS: Array = ["drystone", "pads", "none"]
## The wall foot is buried this deep so it meets sloping ground without a visible gap.
const FOOT_DEPTH: float = 0.15


## Ring wall along the outer wall lines from the ground up to `top_y`, `width` wide and centred
## on the wall lines. Built in short pieces whose bottom edge follows the ground. Door threshold
## steps are made with threshold_step().
static func drystone_ring(st: SurfaceTool, length: float, width: float, top_y: float, wall_width: float,
		ground: Callable, color: Color) -> void:
	var hl := length * 0.5
	var hw := width * 0.5
	var t := wall_width * 0.5
	# Long walls run past the corners so the corner is closed; gable walls fit between them.
	for side: float in [-1.0, 1.0]:
		_wall_run(st, Vector3(-hl - t, 0.0, side * hw), Vector3(hl + t, 0.0, side * hw), t, top_y, ground, color)
		_wall_run(st, Vector3(side * hl, 0.0, -hw + t), Vector3(side * hl, 0.0, hw - t), t, top_y, ground, color)


## Earth floor inside a ring wall, a little below the wall top.
static func earth_platform(st: SurfaceTool, length: float, width: float, top_y: float, wall_width: float, color: Color) -> void:
	var hl := length * 0.5 - wall_width * 0.5
	var hw := width * 0.5 - wall_width * 0.5
	var y := top_y - 0.04
	BuildingMeshUtils.add_slab(st, Vector3(-hl, y, -hw), Vector3(hl, y, -hw), Vector3(hl, y, hw), Vector3(-hl, y, hw), 0.1, color)


## Flat stone step outside a door, from the ground up to `top_y` (the foundation top).
## `at` is the middle of the door at the wall line, `out` the outward horizontal direction.
static func threshold_step(st: SurfaceTool, at: Vector3, out: Vector3, door_width: float, top_y: float,
		ground: Callable, color: Color) -> void:
	var c := at + out * 0.45
	var side := Vector3.UP.cross(out)
	var g := INF
	for corner in [side, -side]:
		for depth in [-0.3, 0.3]:
			var q: Vector3 = c + corner * (door_width * 0.5 + 0.2) + out * depth
			g = minf(g, float(ground.call(q.x, q.z)))
	var bottom := minf(g, top_y) - FOOT_DEPTH
	var basis := Basis(side, Vector3.UP, out)
	BuildingMeshUtils.add_box(st, Vector3(c.x, (top_y + bottom) * 0.5, c.z), Vector3(door_width + 0.4, top_y - bottom, 0.6), color, basis)


## Single stones under wall lines, `spacing` apart, tops at `top_y`; their feet reach the ground.
static func stone_pads(st: SurfaceTool, rng: RandomNumberGenerator, lines: Array, spacing: float, top_y: float,
		ground: Callable, color: Color) -> void:
	for line: Array in lines:
		var a: Vector3 = line[0]
		var b: Vector3 = line[1]
		var n := maxi(1, ceili(a.distance_to(b) / spacing))
		for i in range(n + 1):
			_pad(st, rng, a.lerp(b, float(i) / n), top_y, ground, color)


static func _pad(st: SurfaceTool, rng: RandomNumberGenerator, at: Vector3, top_y: float, ground: Callable, color: Color) -> void:
	var top := top_y + rng.randf_range(-0.03, 0.02)
	var g: float = ground.call(at.x, at.z)
	var bottom := minf(g, top) - 0.4
	var s := Vector3(rng.randf_range(0.55, 0.85), top - bottom, rng.randf_range(0.5, 0.8))
	var c := color * rng.randf_range(0.85, 1.1)
	c.a = 1.0
	var basis := Basis(Vector3.UP, rng.randf_range(-0.3, 0.3))
	BuildingMeshUtils.add_box(st, Vector3(at.x, (top + bottom) * 0.5, at.z), s, c, basis)


## One straight stretch of ring wall from a to b (y ignored), half thickness t, in ~0.5 m pieces.
static func _wall_run(st: SurfaceTool, a: Vector3, b: Vector3, t: float, top_y: float, ground: Callable, color: Color) -> void:
	var d := b - a
	var n := maxi(1, ceili(d.length() / 0.5))
	var across := Vector3(-d.z, 0.0, d.x).normalized() * t
	for i in n:
		var p0 := a.lerp(b, float(i) / n)
		var p1 := a.lerp(b, float(i + 1) / n)
		# Corners by bit: 0 = along (p0/p1), 1 = top, 2 = across (-/+)
		var c: Array = []
		for k in 8:
			var p := (p1 if k & 1 else p0) + (across if k & 4 else -across)
			var y := top_y if k & 2 else minf(float(ground.call(p.x, p.z)), top_y) - FOOT_DEPTH
			c.append(Vector3(p.x, y, p.z))
		BuildingMeshUtils.add_hexahedron(st, c, color)
