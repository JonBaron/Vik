class_name GableRoof
extends RefCounted
## Gable (saddle) roof shared by the building generators. Ridge along X at z = 0, slopes down to
## the eaves at z = ±eave_z, ends at the barge boards at x = ±half_length.
##   "board"  - roof boards with cover battens over the joints
##   "turf"   - boards (with birch bark) under a turf layer held by turf-retaining eave logs (torvvol)
##   "thatch" - a thick straw layer over the eaves and gables, with a straw ridge bundle
## Geometry goes into three SurfaceTools: `roof` (boards, battens; wood material), `cover` (turf or
## thatch; use cover_material()) and `wood` (barge boards).

const TYPES: Array = ["turf", "board", "thatch"]
const BOARD_T: float = 0.07
const TURF_T: float = 0.22
const THATCH_T: float = 0.36


## Spec keys: half_length, eave_z, top_y (top of the roof boards at the ridge), tan_pitch,
## roof_type, board_color, trim_color (barge boards), turf_color, thatch_color and eave_log, a
## Callable(y: float, z: float, x0: float, x1: float) that lays the turf-retaining log (the
## caller knows its log length rules).
static func build(spec: Dictionary, roof: SurfaceTool, cover: SurfaceTool, wood: SurfaceTool, rng: RandomNumberGenerator) -> void:
	var gx: float = spec.half_length
	var eave_z: float = spec.eave_z
	var top_y: float = spec.top_y
	var tan_p: float = spec.tan_pitch
	var kind: String = spec.roof_type
	var vert := sqrt(1.0 + tan_p * tan_p)
	var board_c: Color = spec.board_color
	for side: float in [-1.0, 1.0]:
		var low := top_y - eave_z * tan_p
		BuildingMeshUtils.add_slab(roof,
			Vector3(-gx, low, side * eave_z), Vector3(gx, low, side * eave_z),
			Vector3(gx, top_y, 0.0), Vector3(-gx, top_y, 0.0), BOARD_T, board_c)
		if kind == "thatch":
			_thatch_side(cover, spec, side, rng)
			continue
		var up_slope := Vector3(0.0, eave_z * tan_p, -side * eave_z).normalized()
		for gxs in [-gx - 0.03, gx + 0.03]:
			_barge_board(wood, Vector3(gxs, low, side * eave_z), Vector3(gxs, top_y, 0.0) + up_slope * 0.45, spec.trim_color)
		if kind == "turf":
			var ze := eave_z - 0.12
			var dy := TURF_T * vert
			var c: Color = (spec.turf_color as Color).lerp(Color(0.62, 0.56, 0.36), rng.randf_range(0.0, 0.3))
			BuildingMeshUtils.add_slab(cover,
				Vector3(-gx + 0.04, top_y - ze * tan_p + dy, side * ze), Vector3(gx - 0.04, top_y - ze * tan_p + dy, side * ze),
				Vector3(gx - 0.04, top_y + dy, 0.0), Vector3(-gx + 0.04, top_y + dy, 0.0), TURF_T, c)
			var zt := eave_z - 0.1
			(spec.eave_log as Callable).call(top_y - zt * tan_p, side * zt, -gx, gx)
		else:
			var n := maxi(1, int(gx * 2.0 / 0.6))
			for i in range(n + 1):
				var x := -gx + 0.15 + (gx * 2.0 - 0.3) * float(i) / n
				_batten(roof, Vector3(x, low + 0.02, side * eave_z), Vector3(x, top_y + 0.02, 0.0), board_c.darkened(0.15))
	if kind == "thatch":
		var ridge_c: Color = (spec.thatch_color as Color).darkened(0.18)
		BuildingMeshUtils.add_log(cover, Vector3(-gx - 0.15, top_y + THATCH_T * vert, 0.0),
			Vector3(gx + 0.15, top_y + THATCH_T * vert, 0.0), 0.2, ridge_c, 0.8, 0.5)


## Height of the outer roof surface (cover included) at distance |z| from the ridge.
static func surface_y(spec: Dictionary, z: float) -> float:
	var tan_p: float = spec.tan_pitch
	var t := 0.0
	match spec.roof_type:
		"turf": t = TURF_T
		"thatch": t = THATCH_T
	return float(spec.top_y) - absf(z) * tan_p + t * sqrt(1.0 + tan_p * tan_p)


static func cover_material(roof_type: String) -> StandardMaterial3D:
	if roof_type == "board":
		return null
	var m := StandardMaterial3D.new()
	m.vertex_color_use_as_albedo = true
	m.roughness = 1.0
	if roof_type == "turf":
		m.albedo_texture = BuildingMeshUtils.turf_texture()
		m.uv1_triplanar = true
		m.uv1_world_triplanar = true
		m.uv1_scale = Vector3(0.18, 0.18, 0.18)
	else:
		m.albedo_texture = BuildingMeshUtils.straw_texture()
		m.uv1_scale = Vector3(0.7, 0.7, 1.0)
	return m


## Thatch layer on one slope: a slab for the thickness and the rounded eave, plus a top surface
## with u along the ridge and v down the slope so the straw runs from ridge to eave. It reaches a
## little further than the boards at eaves and gables, as thatch does.
static func _thatch_side(st: SurfaceTool, spec: Dictionary, side: float, rng: RandomNumberGenerator) -> void:
	var tan_p: float = spec.tan_pitch
	var gx: float = float(spec.half_length) + 0.12
	var ez: float = float(spec.eave_z) + 0.15
	var top_y: float = spec.top_y
	var lift := THATCH_T * sqrt(1.0 + tan_p * tan_p)
	var c: Color = (spec.thatch_color as Color).lerp(Color(0.5, 0.45, 0.3), rng.randf_range(0.0, 0.25))
	var low := top_y - ez * tan_p + lift
	var p0 := Vector3(-gx, low, side * ez)
	var p1 := Vector3(gx, low, side * ez)
	var p2 := Vector3(gx, top_y + lift, 0.0)
	var p3 := Vector3(-gx, top_y + lift, 0.0)
	BuildingMeshUtils.add_slab(st, p0, p1, p2, p3, THATCH_T, c.darkened(0.12))
	var n := (p1 - p0).cross(p3 - p0).normalized()
	if n.y < 0.0:
		n = -n
	var o := n * 0.015
	var slope := p0.distance_to(p3)
	var quad := [p0 + o, p1 + o, p2 + o, p3 + o]
	var uv := [Vector2(0, slope), Vector2(2.0 * gx, slope), Vector2(2.0 * gx, 0), Vector2(0, 0)]
	var order := [0, 2, 1, 0, 3, 2] if side > 0.0 else [0, 1, 2, 0, 2, 3]
	for i in order:
		BuildingMeshUtils._vert(st, quad[i], n, uv[i], c)


## A flat board from a to b lying in the gable plane (normal X), crossing above the ridge.
static func _barge_board(st: SurfaceTool, a: Vector3, b: Vector3, color: Color) -> void:
	var len := (b - a).length()
	var d := (b - a) / len
	var wdir := Vector3(1, 0, 0).cross(d).normalized()
	if wdir.y < 0.0:
		wdir = -wdir
	var basis := Basis(Vector3(1, 0, 0), wdir, d)
	var w := 0.3
	BuildingMeshUtils.add_box(st, (a + b) * 0.5 + wdir * (w * 0.5 - 0.08), Vector3(0.05, w, len), color, basis)


## A batten lying on the roof slope from a (eave) to b (ridge).
static func _batten(st: SurfaceTool, a: Vector3, b: Vector3, color: Color) -> void:
	var d := (b - a).normalized()
	var y := d.cross(Vector3(1, 0, 0)).normalized()
	if y.y < 0.0:
		y = -y
	var basis := Basis(Vector3(1, 0, 0), y, d)
	BuildingMeshUtils.add_box(st, (a + b) * 0.5, Vector3(0.1, 0.04, (b - a).length()), color, basis)
