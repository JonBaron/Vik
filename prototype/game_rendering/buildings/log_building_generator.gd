class_name LogBuildingGenerator
extends RefCounted
## Procedural log (laft) building from a few parameters, built from simple low-poly shapes:
## hewn logs stacked in alternating courses with crossing corner heads (laftehoder), cross walls,
## log gables, purlins, a turf (or board) roof with turf-retaining eave logs, crossed barge boards,
## a door with posts, a smoke louvre and a stone foundation.
## Local space: origin at ground level in the middle, long axis along X, door wall facing +Z.

const DEFAULTS: Dictionary = {
	"seed": 0,
	"length": 12.0,              # outer wall line, X (m)
	"width": 7.0,                # outer wall line, Z (m)
	"wall_height": 2.4,          # from top of foundation to the wall plate (m)
	"log_diameter": 0.26,
	"corner_overhang": 0.32,     # laft heads sticking out past the wall line
	"max_log_length": 9.0,       # longer walls get cross walls (log length limit)
	"roof_pitch_deg": 27.0,
	"eave_overhang": 0.45,
	"gable_overhang": 0.55,
	"purlins_per_side": 2,
	"roof_type": "turf",         # "turf" | "board"
	"door_wall": "long",         # "long" (front +Z) | "gable" (+X)
	"door_width": 1.0,
	"door_height": 1.75,
	"door_offset": 0.0,          # -0.5..0.5 along the door wall
	"foundation_height": 0.35,
	"smoke_louvre": true,
	"log_color": Color(0.44, 0.35, 0.26),
	"turf_color": Color(0.50, 0.58, 0.28),   # multiplied by the mottled turf texture
	"board_color": Color(0.24, 0.19, 0.15),
	"stone_color": Color(0.40, 0.39, 0.36),
}

## Ready-made parameter sets. Values in `overrides` win over the preset.
const PRESETS: Dictionary = {
	"langhus": {"length": 17.0, "width": 7.6, "wall_height": 2.5, "roof_pitch_deg": 28.0, "door_offset": -0.22},
	"stue": {"length": 8.5, "width": 6.5, "wall_height": 2.3},
	"bu": {"length": 4.5, "width": 3.8, "wall_height": 2.0, "log_diameter": 0.22, "smoke_louvre": false},
	"naust": {"length": 9.0, "width": 5.5, "wall_height": 1.7, "roof_pitch_deg": 32.0, "door_wall": "gable",
		"door_width": 3.2, "door_height": 2.3, "smoke_louvre": false, "roof_type": "board",
		"foundation_height": 0.25},
}


static func params_for(preset: String, overrides: Dictionary = {}) -> Dictionary:
	var p := DEFAULTS.duplicate()
	p.merge(PRESETS.get(preset, {}), true)
	p.merge(overrides, true)
	return p


## Random but plausible parameters; size 0..1 goes from a small storehouse to a large longhouse.
static func random_params(rng: RandomNumberGenerator, size: float) -> Dictionary:
	var length := lerpf(3.6, 19.0, size) * rng.randf_range(0.92, 1.08)
	var weathered := rng.randf()
	return params_for("", {
		"seed": rng.randi(),
		"length": length,
		"width": clampf(length * rng.randf_range(0.42, 0.8), 3.2, 9.0),
		"wall_height": lerpf(1.8, 2.6, size) + rng.randf_range(-0.1, 0.15),
		"log_diameter": lerpf(0.21, 0.28, size) * rng.randf_range(0.95, 1.05),
		"roof_pitch_deg": rng.randf_range(22.0, 34.0),
		"roof_type": "turf" if rng.randf() < 0.75 else "board",
		"door_wall": "gable" if rng.randf() < 0.2 else "long",
		"door_width": rng.randf_range(0.85, 1.1),
		"door_offset": rng.randf_range(-0.3, 0.3),
		"smoke_louvre": size > 0.3 and rng.randf() < 0.8,
		"log_color": Color(0.46, 0.38, 0.29).lerp(Color(0.47, 0.45, 0.42), weathered) * rng.randf_range(0.85, 1.05),
	})


## Builds the building; metadata on the returned node: "ridge_height", "smoke_position" (local),
## "footprint" (Vector2 full extents incl. roof), "door_position" (local, ground level outside the door).
static func build(params: Dictionary) -> Node3D:
	var p := DEFAULTS.duplicate()
	p.merge(params, true)
	var b := _Builder.new(p)
	return b.build()


class _Builder:
	var p: Dictionary
	var rng := RandomNumberGenerator.new()
	var wood := SurfaceTool.new()
	var roof := SurfaceTool.new()
	var stone := SurfaceTool.new()
	var turf := SurfaceTool.new()

	var L: float
	var W: float
	var r: float
	var h: float             # vertical spacing between courses on one wall
	var ov: float
	var base_y: float
	var courses: int
	var wall_top: float
	var tan_p: float
	var ridge_y: float
	var cross_xs: Array[float] = []

	func _init(params: Dictionary) -> void:
		p = params
		rng.seed = int(p.seed) * 7919 + 17
		L = p.length
		W = p.width
		r = float(p.log_diameter) * 0.5
		h = float(p.log_diameter) * 0.85
		ov = p.corner_overhang
		base_y = p.foundation_height
		courses = maxi(3, roundi(float(p.wall_height) / h))
		wall_top = base_y + courses * h + h * 0.5
		tan_p = tan(deg_to_rad(p.roof_pitch_deg))
		ridge_y = wall_top + W * 0.5 * tan_p
		var bays := maxi(1, ceili(L / float(p.max_log_length)))
		for i in range(1, bays):
			cross_xs.append(-L * 0.5 + L * float(i) / bays)
		for s in [wood, roof, stone, turf]:
			s.begin(Mesh.PRIMITIVE_TRIANGLES)

	func build() -> Node3D:
		_walls()
		_gables()
		_purlins()
		_roof()
		_door()
		_foundation()
		if p.smoke_louvre:
			_louvre()
		var mesh := ArrayMesh.new()
		_commit(wood, mesh, _wood_material())
		_commit(roof, mesh, _wood_material())
		_commit(stone, mesh, _plain_material(0.95))
		if p.roof_type == "turf":
			_commit(turf, mesh, _turf_material())
		var mi := MeshInstance3D.new()
		mi.name = "LogBuildingMesh"
		mi.mesh = mesh
		var root := Node3D.new()
		root.name = "LogBuilding"
		root.add_child(mi)
		root.set_meta("ridge_height", ridge_y)
		root.set_meta("smoke_position", Vector3(L * 0.15, ridge_y + 0.4, 0.0))
		root.set_meta("footprint", Vector2(L + 2.0 * float(p.gable_overhang), W + 2.0 * float(p.eave_overhang)))
		root.set_meta("door_position", _door_outside())
		return root

	# --- Walls -----------------------------------------------------------------------------

	func _log_color() -> Color:
		var c: Color = p.log_color
		var k := rng.randf_range(0.9, 1.08)
		return Color(c.r * k * rng.randf_range(0.97, 1.03), c.g * k, c.b * k * rng.randf_range(0.95, 1.03))

	func _log(a: Vector3, b: Vector3, radius_scale: float = 1.0) -> void:
		BuildingMeshUtils.add_log(wood, a, b, r * radius_scale * rng.randf_range(0.94, 1.06), _log_color())

	## Long walls (along X) sit half a course lower than the gable/cross walls (along Z): the laft overlap.
	func _long_y(k: int) -> float:
		return base_y + h * (k + 0.5)

	func _short_y(k: int) -> float:
		return base_y + h * (k + 1.0)

	func _walls() -> void:
		var x0 := -L * 0.5 - ov
		var x1 := L * 0.5 + ov
		var z0 := -W * 0.5 - ov
		var z1 := W * 0.5 + ov
		var door_span := _door_span_long()
		for k in range(courses):
			var y := _long_y(k)
			for side in [-1.0, 1.0]:
				var z: float = side * W * 0.5
				if side > 0.0 and p.door_wall == "long" and y < base_y + float(p.door_height):
					_log(Vector3(x0, y, z), Vector3(door_span.x, y, z))
					_log(Vector3(door_span.y, y, z), Vector3(x1, y, z))
				else:
					_log(Vector3(x0, y, z), Vector3(x1, y, z))
			if k == courses - 1:
				continue
			var ys := _short_y(k)
			var gable_span := _door_span_gable()
			for side in [-1.0, 1.0]:
				var x: float = side * L * 0.5
				if side > 0.0 and p.door_wall == "gable" and ys < base_y + float(p.door_height):
					_log(Vector3(x, ys, z0), Vector3(x, ys, gable_span.x))
					_log(Vector3(x, ys, gable_span.y), Vector3(x, ys, z1))
				else:
					_log(Vector3(x, ys, z0), Vector3(x, ys, z1))
			for cx in cross_xs:
				_log(Vector3(cx, ys, z0), Vector3(cx, ys, z1))

	## Gable triangles: short-wall courses continue up, each log cut to the roof line.
	func _gables() -> void:
		var walls: Array[float] = [-L * 0.5, L * 0.5]
		walls.append_array(cross_xs)
		var k := courses - 1
		while true:
			var y := _short_y(k)
			var half := (ridge_y - (y + h * 0.5)) / tan_p
			if half < 0.35:
				break
			for x in walls:
				_log(Vector3(x, y, -half), Vector3(x, y, half))
			k += 1

	## Purlins and ridge log resting on the gables, sticking out under the roof at both ends.
	func _purlins() -> void:
		var x0 := -L * 0.5 - float(p.gable_overhang) + 0.05
		var x1 := L * 0.5 + float(p.gable_overhang) - 0.05
		var n: int = p.purlins_per_side
		for j in range(-n, n + 1):
			var z := W * 0.5 * float(j) / float(n + 1)
			var y := ridge_y - absf(z) * tan_p - r * 1.1
			_log(Vector3(x0, y, z), Vector3(x1, y, z), 0.9)
		# Wall plates under the eaves carry the rafters/boards to the overhang
		for side in [-1.0, 1.0]:
			var y := wall_top + r * 0.3
			_log(Vector3(x0, y, side * W * 0.5), Vector3(x1, y, side * W * 0.5), 0.9)

	# --- Roof -----------------------------------------------------------------------------

	func _roof() -> void:
		var gx := L * 0.5 + float(p.gable_overhang)
		var eave_z := W * 0.5 + float(p.eave_overhang)
		var lift := r * 1.1   # boards rest on top of the purlins
		var top_y := ridge_y + lift
		var board_t := 0.07
		var turf_t := 0.22 if p.roof_type == "turf" else 0.0
		# Vertical thickness of a layer that is `t` thick measured along the slope normal
		var vert := sqrt(1.0 + tan_p * tan_p)
		var board_c := (p.board_color as Color).lerp(p.log_color, 0.2)
		for side in [-1.0, 1.0]:
			BuildingMeshUtils.add_slab(roof,
				Vector3(-gx, _slope_y(eave_z, top_y), side * eave_z), Vector3(gx, _slope_y(eave_z, top_y), side * eave_z),
				Vector3(gx, top_y, 0.0), Vector3(-gx, top_y, 0.0), board_t, board_c)
			# Barge boards (vindskier) along both gable edges, crossing above the ridge
			var up_slope := (Vector3(0.0, top_y, 0.0) - Vector3(0.0, _slope_y(eave_z, top_y), side * eave_z)).normalized()
			for gxs in [-gx - 0.03, gx + 0.03]:
				var ea := Vector3(gxs, _slope_y(eave_z, top_y), side * eave_z)
				var ra := Vector3(gxs, top_y, 0.0) + up_slope * 0.45
				_board(ea, ra, 0.05, 0.3)
			if turf_t > 0.0:
				var ze := eave_z - 0.12
				var dy := turf_t * vert
				BuildingMeshUtils.add_slab(turf,
					Vector3(-gx + 0.04, _slope_y(ze, top_y) + dy, side * ze), Vector3(gx - 0.04, _slope_y(ze, top_y) + dy, side * ze),
					Vector3(gx - 0.04, top_y + dy, 0.0), Vector3(-gx + 0.04, top_y + dy, 0.0), turf_t, _turf_color())
				# Turf-retaining eave log (torvvol)
				var zt := eave_z - 0.1
				var ty := _slope_y(zt, top_y) + r * 0.5
				BuildingMeshUtils.add_log(wood, Vector3(-gx, ty, side * zt), Vector3(gx, ty, side * zt), r * 0.6, _log_color().darkened(0.1))
			else:
				# Board roof: cover battens over the board joints
				var n := int(gx * 2.0 / 0.6)
				for i in range(n + 1):
					var x := -gx + 0.15 + (gx * 2.0 - 0.3) * float(i) / n
					var a := Vector3(x, _slope_y(eave_z, top_y) + 0.02, side * eave_z)
					var b := Vector3(x, top_y + 0.02, 0.0)
					_board_on_roof(a, b, board_c.darkened(0.15))

	func _slope_y(z: float, top_y: float) -> float:
		return top_y - absf(z) * tan_p

	func _turf_color() -> Color:
		var c: Color = p.turf_color
		return c.lerp(Color(0.62, 0.56, 0.36), rng.randf_range(0.0, 0.3))

	## A flat board from a to b, `t` thick and `w` wide, lying in the gable plane (normal X).
	func _board(a: Vector3, b: Vector3, t: float, w: float) -> void:
		var len := (b - a).length()
		var d := (b - a) / len
		var wdir := Vector3(1, 0, 0).cross(d).normalized()
		if wdir.y < 0.0:
			wdir = -wdir
		var basis := Basis(Vector3(1, 0, 0), wdir, d)
		var center := (a + b) * 0.5 + wdir * (w * 0.5 - 0.08)
		BuildingMeshUtils.add_box(wood, center, Vector3(t, w, len), (p.board_color as Color).lerp(p.log_color, 0.35), basis)

	## A batten lying on the roof slope from a (eave) to b (ridge).
	func _board_on_roof(a: Vector3, b: Vector3, color: Color) -> void:
		var d := (b - a).normalized()
		var y := d.cross(Vector3(1, 0, 0)).normalized()
		if y.y < 0.0:
			y = -y
		var basis := Basis(Vector3(1, 0, 0), y, d)
		BuildingMeshUtils.add_box(roof, (a + b) * 0.5, Vector3(0.1, 0.04, (b - a).length()), color, basis)

	func _louvre() -> void:
		var c: Vector3 = Vector3(L * 0.15, ridge_y + r * 1.1 + 0.25, 0.0)
		BuildingMeshUtils.add_box(wood, c, Vector3(0.8, 0.5, 0.8), (p.board_color as Color).lerp(p.log_color, 0.3))
		BuildingMeshUtils.add_box(wood, c + Vector3(0, 0.32, 0), Vector3(1.0, 0.08, 1.0), p.board_color)

	# --- Door -----------------------------------------------------------------------------

	func _door_span_long() -> Vector2:
		var cx := clampf(float(p.door_offset), -0.4, 0.4) * L
		var clear := float(p.door_width) * 0.5 + 0.6
		for x in cross_xs:
			if absf(cx - x) < clear:
				cx = x - clear if cx <= x else x + clear
		return Vector2(cx - float(p.door_width) * 0.5, cx + float(p.door_width) * 0.5)

	func _door_span_gable() -> Vector2:
		var cz := clampf(float(p.door_offset), -0.3, 0.3) * W
		return Vector2(cz - float(p.door_width) * 0.5, cz + float(p.door_width) * 0.5)

	func _door() -> void:
		var dh: float = p.door_height
		var post := Vector3(0.12, dh + h * 0.5, r * 2.2)
		var door_c := (p.board_color as Color).lerp(p.log_color, 0.25)
		if p.door_wall == "long":
			var s := _door_span_long()
			var z := W * 0.5
			for x in [s.x, s.y]:
				BuildingMeshUtils.add_box(wood, Vector3(x, base_y + post.y * 0.5, z), post, _log_color())
			BuildingMeshUtils.add_box(wood, Vector3((s.x + s.y) * 0.5, base_y + dh * 0.5, z - r * 0.4), Vector3(s.y - s.x, dh, 0.06), door_c)
			BuildingMeshUtils.add_box(stone, Vector3((s.x + s.y) * 0.5, base_y * 0.5, z + 0.45), Vector3(s.y - s.x + 0.4, base_y, 0.6), p.stone_color)
		else:
			var s := _door_span_gable()
			var x := L * 0.5
			var post_g := Vector3(post.z, post.y, post.x)
			for z in [s.x, s.y]:
				BuildingMeshUtils.add_box(wood, Vector3(x, base_y + post.y * 0.5, z), post_g, _log_color())
			# Wide naust doors: two leaves, slightly open
			var half := (s.y - s.x) * 0.5
			for i in range(2):
				var z0: float = s.x if i == 0 else s.y
				var dirz := 1.0 if i == 0 else -1.0
				var ang := deg_to_rad(18.0) * dirz
				var basis := Basis(Vector3.UP, -ang)
				var center := Vector3(x, base_y + dh * 0.5, z0) + basis * Vector3(0.03, 0.0, dirz * half * 0.5)
				BuildingMeshUtils.add_box(wood, center, Vector3(0.06, dh, half), door_c, basis)

	func _door_outside() -> Vector3:
		if p.door_wall == "long":
			var s := _door_span_long()
			return Vector3((s.x + s.y) * 0.5, 0.0, W * 0.5 + 1.2)
		var g := _door_span_gable()
		return Vector3(L * 0.5 + 1.2, 0.0, (g.x + g.y) * 0.5)

	# --- Foundation -----------------------------------------------------------------------

	func _foundation() -> void:
		var walls_x: Array[float] = [-L * 0.5, L * 0.5]
		walls_x.append_array(cross_xs)
		var spacing := 1.6
		# Under the long walls
		for side in [-1.0, 1.0]:
			var n := maxi(2, ceili(L / spacing))
			for i in range(n + 1):
				var x := -L * 0.5 + L * float(i) / n
				_stone(Vector3(x, 0.0, side * W * 0.5))
		for x in walls_x:
			var n := maxi(2, ceili(W / spacing))
			for i in range(1, n):
				_stone(Vector3(x, 0.0, -W * 0.5 + W * float(i) / n))

	func _stone(at: Vector3) -> void:
		var s := Vector3(rng.randf_range(0.55, 0.85), 0.0, rng.randf_range(0.5, 0.8))
		var top := base_y + rng.randf_range(-0.03, 0.02)
		s.y = top + 1.2
		var c: Color = (p.stone_color as Color) * rng.randf_range(0.85, 1.1)
		c.a = 1.0
		var basis := Basis(Vector3.UP, rng.randf_range(-0.3, 0.3))
		BuildingMeshUtils.add_box(stone, Vector3(at.x, top - s.y * 0.5, at.z), s, c, basis)

	# --- Materials ------------------------------------------------------------------------

	func _commit(st: SurfaceTool, mesh: ArrayMesh, mat: Material) -> void:
		st.set_material(mat)
		st.commit(mesh)

	func _wood_material() -> StandardMaterial3D:
		var m := StandardMaterial3D.new()
		m.vertex_color_use_as_albedo = true
		m.albedo_texture = BuildingMeshUtils.wood_grain_texture()
		m.roughness = 0.9
		return m

	func _turf_material() -> StandardMaterial3D:
		var m := _plain_material(1.0)
		m.albedo_texture = BuildingMeshUtils.turf_texture()
		m.uv1_triplanar = true
		m.uv1_world_triplanar = true
		m.uv1_scale = Vector3(0.18, 0.18, 0.18)
		return m

	func _plain_material(roughness: float) -> StandardMaterial3D:
		var m := StandardMaterial3D.new()
		m.vertex_color_use_as_albedo = true
		m.roughness = roughness
		return m
