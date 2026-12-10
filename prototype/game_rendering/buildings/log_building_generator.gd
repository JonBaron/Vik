class_name LogBuildingGenerator
extends RefCounted
## Procedural log (laft) building from a few parameters, built from simple low-poly shapes:
## hewn logs stacked in alternating courses with crossing corner heads (laftehoder), cross walls,
## log gables, purlins, a gable roof (GableRoof: turf, board or thatch), a door with posts, a smoke
## louvre and a foundation (BuildingFoundation: dry-stone ring wall or stone pads).
## Local space: origin at ground level in the middle, long axis along X, door wall facing +Z.
##
## No log is longer than max_log_length: long walls, purlins, wall plates and eave logs are split
## into sections that join at the cross walls (each section laps into the joint by one log radius),
## and the building gets as many cross walls as that needs. Gable and cross wall logs span the
## width plus both corner heads, so validate() limits the width to max_log_length - 2 * overhang.
## Parameters are validated before any geometry is made (see validate()).

## Half the height of the flattened 8-sided log profile, per unit radius: sin(67.5°) * squash 0.85.
const PROFILE_HALF_HEIGHT: float = 0.785
## Logs vary +-6 % in radius; course spacing uses the thinnest so courses never leave gaps.
const RADIUS_JITTER: float = 0.06

const DEFAULTS: Dictionary = {
	"seed": 0,
	"length": 12.0,              # outer wall line, X (m)
	"width": 7.0,                # outer wall line, Z (m)
	"wall_height": 2.4,          # from top of foundation to the wall plate (m)
	"log_diameter": 0.26,
	"corner_overhang": 0.32,     # laft heads sticking out past the wall line
	"max_log_length": 9.0,       # no log is longer; long walls are split at (added) cross walls
	"roof_pitch_deg": 27.0,
	"eave_overhang": 0.45,
	"gable_overhang": 0.55,
	"purlins_per_side": 2,
	"roof_type": "turf",         # "turf" | "board" | "thatch"
	"door_wall": "long",         # "long" (front +Z) | "gable" (+X)
	"door_width": 1.0,
	"door_height": 1.75,
	"door_offset": 0.0,          # -0.5..0.5 along the door wall
	"foundation": "drystone",    # "drystone" (ring wall) | "pads" (stones under the sills)
	"foundation_height": 0.35,   # foundation top above the building origin (highest ground)
	"foundation_width": 0.45,    # dry-stone ring wall thickness
	"smoke_louvre": true,
	"log_color": Color(0.44, 0.35, 0.26),
	"turf_color": Color(0.50, 0.58, 0.28),   # multiplied by the mottled turf texture
	"board_color": Color(0.24, 0.19, 0.15),
	"stone_color": Color(0.40, 0.39, 0.36),
	"thatch_color": Color(0.62, 0.52, 0.34),
	"earth_color": Color(0.33, 0.27, 0.20),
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
		"roof_type": ["turf", "turf", "turf", "board", "thatch"][rng.randi() % 5],
		"foundation": "drystone" if rng.randf() < 0.7 else "pads",
		"door_wall": "gable" if rng.randf() < 0.2 else "long",
		"door_width": rng.randf_range(0.85, 1.1),
		"door_offset": rng.randf_range(-0.3, 0.3),
		"smoke_louvre": size > 0.3 and rng.randf() < 0.8,
		"log_color": Color(0.46, 0.38, 0.29).lerp(Color(0.47, 0.45, 0.42), weathered) * rng.randf_range(0.85, 1.05),
	})


## Checks and corrects parameters (missing keys get defaults). Returns {"params", "warnings"}; values
## out of range are clamped, non-finite numbers and unknown enum values fall back to the default.
static func validate(params: Dictionary) -> Dictionary:
	var V := BuildingValidation
	var p := DEFAULTS.duplicate()
	p.merge(params, true)
	var w: Array = []
	if not p.seed is int:
		w.append("seed: not an int, using 0")
		p.seed = 0
	var maxlog := V.number(p, DEFAULTS, "max_log_length", 3.0, 15.0, w)
	var d := V.number(p, DEFAULTS, "log_diameter", 0.12, 0.45, w)
	var ov := V.number(p, DEFAULTS, "corner_overhang", d * 0.6, 0.8, w)
	var width := V.number(p, DEFAULTS, "width", 2.5, maxf(2.5, maxlog - 2.0 * ov), w)
	if width + 2.0 * ov > maxlog:
		w.append("max_log_length: %.2f too short for the narrowest gable, using %.2f" % [maxlog, width + 2.0 * ov])
		p.max_log_length = width + 2.0 * ov
	var length := V.number(p, DEFAULTS, "length", 2.5, 40.0, w)
	var wh := V.number(p, DEFAULTS, "wall_height", 1.2, 4.0, w)
	var pitch := V.number(p, DEFAULTS, "roof_pitch_deg", 12.0, 55.0, w)
	V.number(p, DEFAULTS, "eave_overhang", 0.0, 1.5, w)
	V.number(p, DEFAULTS, "gable_overhang", 0.0, 1.5, w)
	V.integer(p, DEFAULTS, "purlins_per_side", 0, 4, w)
	V.choice(p, DEFAULTS, "roof_type", ROOF_TYPES, w)
	var door_wall := V.choice(p, DEFAULTS, "door_wall", ["long", "gable"], w)
	if door_wall == "long":
		V.number(p, DEFAULTS, "door_width", 0.6, minf(3.0, length - 2.0 * ov - 1.0), w)
		V.number(p, DEFAULTS, "door_height", 1.2, wh - d, w)
	else:
		var dw := V.number(p, DEFAULTS, "door_width", 0.6, width - 1.0, w)
		# The opening may reach into the gable as long as logs remain beside and above it.
		var rise := maxf(0.0, (width - dw) * 0.5 - 0.3) * tan(deg_to_rad(pitch))
		V.number(p, DEFAULTS, "door_height", 1.2, wh + rise, w)
	V.number(p, DEFAULTS, "door_offset", -0.5, 0.5, w)
	if V.choice(p, DEFAULTS, "foundation", ["drystone", "pads"], w) == "drystone":
		V.number(p, DEFAULTS, "foundation_height", 0.25, 0.6, w)
	else:
		V.number(p, DEFAULTS, "foundation_height", 0.0, 1.0, w)
	V.number(p, DEFAULTS, "foundation_width", 0.35, 0.6, w)
	V.flag(p, DEFAULTS, "smoke_louvre", w)
	for key in ["log_color", "turf_color", "board_color", "stone_color", "thatch_color", "earth_color"]:
		V.color(p, DEFAULTS, key, w)
	return {"params": p, "warnings": w}


const ROOF_TYPES: Array = GableRoof.TYPES


## Builds the building; metadata on the returned node: "ridge_height", "smoke_position" (local),
## "footprint" (Vector2 full extents incl. roof), "door_position" (local, ground level outside the
## door), "wall_size" (Vector2 outer wall lines), "floor_height", "longest_log", "logs" ([a, b, radius]
## per log, for tests and collision), "generator" and "warnings" (corrections made by validate()).
## `ground` is Callable(x, z) -> height in local space relative to the origin, which should be at
## the highest ground under the walls (see BuildingSite); the foundation reaches down to it.
static func build(params: Dictionary, ground: Callable = BuildingSite.flat()) -> Node3D:
	var v := validate(params)
	var b := _Builder.new(v.params, ground)
	var node := b.build()
	node.set_meta("warnings", v.warnings)
	return node


class _Builder:
	var p: Dictionary
	var rng := RandomNumberGenerator.new()
	var wood := SurfaceTool.new()
	var roof := SurfaceTool.new()
	var stone := SurfaceTool.new()
	var drystone := SurfaceTool.new()
	var cover := SurfaceTool.new()
	var ground: Callable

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
	var longest_log: float = 0.0
	var logs: Array = []

	func _init(params: Dictionary, ground_fn: Callable) -> void:
		p = params
		ground = ground_fn
		rng.seed = int(p.seed) * 7919 + 17
		L = p.length
		W = p.width
		r = float(p.log_diameter) * 0.5
		h = 2.0 * r * (1.0 - RADIUS_JITTER) * PROFILE_HALF_HEIGHT
		ov = p.corner_overhang
		base_y = p.foundation_height
		courses = maxi(3, roundi(float(p.wall_height) / h))
		wall_top = base_y + courses * h + h * 0.5
		tan_p = tan(deg_to_rad(p.roof_pitch_deg))
		ridge_y = wall_top + W * 0.5 * tan_p
		# End sections reach past the end wall by the larger of the corner head and the roof
		# overhang (purlins), and into the next joint by one radius; one section spans both ends.
		var end := maxf(ov, float(p.gable_overhang))
		var bays := 1
		while bays < 64 and (L + 2.0 * end if bays == 1 else L / bays + end + r) > float(p.max_log_length):
			bays += 1
		for i in range(1, bays):
			cross_xs.append(-L * 0.5 + L * float(i) / bays)
		for s in [wood, roof, stone, drystone, cover]:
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
		if p.foundation == "drystone":
			_commit(drystone, mesh, DryStoneTextureGenerator.material(absi(int(p.seed)) % 4))
		if p.roof_type != "board":
			_commit(cover, mesh, GableRoof.cover_material(p.roof_type))
		var mi := MeshInstance3D.new()
		mi.name = "LogBuildingMesh"
		mi.mesh = mesh
		var root := Node3D.new()
		root.name = "LogBuilding"
		root.add_child(mi)
		root.set_meta("ridge_height", GableRoof.surface_y(_roof_spec(), 0.0))
		var smoke := _louvre_center() + Vector3(0.0, 0.45, 0.0) if p.smoke_louvre else Vector3(L * 0.15, ridge_y + 0.4, 0.0)
		root.set_meta("smoke_position", smoke)
		var over := maxf(float(p.gable_overhang), ov)
		root.set_meta("footprint", Vector2(L + 2.0 * over, W + 2.0 * maxf(float(p.eave_overhang), ov)))
		root.set_meta("door_position", _door_outside())
		root.set_meta("wall_size", Vector2(L, W))
		root.set_meta("floor_height", base_y)
		root.set_meta("longest_log", longest_log)
		root.set_meta("generator", "laft")
		root.set_meta("logs", logs)
		return root

	# --- Walls -----------------------------------------------------------------------------

	func _log_color() -> Color:
		var c: Color = p.log_color
		var k := rng.randf_range(0.9, 1.08)
		return Color(c.r * k * rng.randf_range(0.97, 1.03), c.g * k, c.b * k * rng.randf_range(0.95, 1.03))

	func _log(a: Vector3, b: Vector3, radius_scale: float = 1.0, color := Color(-1, 0, 0)) -> void:
		longest_log = maxf(longest_log, a.distance_to(b))
		var c := _log_color() if color.r < 0.0 else color
		var radius := r * radius_scale * rng.randf_range(1.0 - RADIUS_JITTER, 1.0 + RADIUS_JITTER)
		logs.append([a, b, radius])
		BuildingMeshUtils.add_log(wood, a, b, radius, c)

	## Logs along X from a to b at (y, z), split into sections that join at the cross walls;
	## `gaps` (Vector2 x ranges, e.g. a door) are left open.
	func _run_x(y: float, z: float, a: float, b: float, gaps: Array = [], radius_scale := 1.0, color := Color(-1, 0, 0)) -> void:
		var cuts: Array[float] = [a]
		cuts.append_array(cross_xs)
		cuts.append(b)
		for i in cuts.size() - 1:
			var s0 := cuts[i] - (r if i > 0 else 0.0)
			var s1 := cuts[i + 1] + (r if i < cuts.size() - 2 else 0.0)
			for piece in _without(s0, s1, gaps):
				_log(Vector3(piece.x, y, z), Vector3(piece.y, y, z), radius_scale, color)

	## Logs along Z (gable and cross walls; never longer than the width plus corner heads).
	func _run_z(y: float, x: float, a: float, b: float, gaps: Array = []) -> void:
		for piece in _without(a, b, gaps):
			_log(Vector3(x, y, piece.x), Vector3(x, y, piece.y))

	## [a, b] minus the gap ranges, dropping leftovers too short to be a log.
	static func _without(a: float, b: float, gaps: Array) -> Array[Vector2]:
		var pieces: Array[Vector2] = [Vector2(a, b)]
		for g: Vector2 in gaps:
			var next: Array[Vector2] = []
			for pc in pieces:
				if g.y <= pc.x or g.x >= pc.y:
					next.append(pc)
					continue
				if g.x > pc.x:
					next.append(Vector2(pc.x, g.x))
				if g.y < pc.y:
					next.append(Vector2(g.y, pc.y))
			pieces = next
		return pieces.filter(func(pc: Vector2) -> bool: return pc.y - pc.x > 0.15)

	## Whether a log centred at height y (its whole profile, not just the centre line) reaches into
	## the door opening's height.
	func _hits_door(y: float) -> bool:
		var ext := r * PROFILE_HALF_HEIGHT * (1.0 + RADIUS_JITTER)
		return y - ext < base_y + float(p.door_height) and y + ext > base_y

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
		var door_long: Array = [_door_span_long()] if p.door_wall == "long" else []
		var door_gable: Array = [_door_span_gable()] if p.door_wall == "gable" else []
		for k in range(courses):
			var y := _long_y(k)
			for side in [-1.0, 1.0]:
				_run_x(y, side * W * 0.5, x0, x1, door_long if side > 0.0 and _hits_door(y) else [])
			if k == courses - 1:
				continue
			var ys := _short_y(k)
			for side in [-1.0, 1.0]:
				_run_z(ys, side * L * 0.5, z0, z1, door_gable if side > 0.0 and _hits_door(ys) else [])
			for cx in cross_xs:
				_run_z(ys, cx, z0, z1)

	## Gable triangles: short-wall courses continue up, each log cut to the roof line.
	func _gables() -> void:
		var walls: Array[float] = [-L * 0.5, L * 0.5]
		walls.append_array(cross_xs)
		var door_gable: Array = [_door_span_gable()] if p.door_wall == "gable" else []
		var k := courses - 1
		while true:
			var y := _short_y(k)
			var half := (ridge_y - (y + h * 0.5)) / tan_p
			if half < 0.35:
				break
			for x in walls:
				_run_z(y, x, -half, half, door_gable if x == L * 0.5 and _hits_door(y) else [])
			k += 1

	## Purlins and ridge log resting on the gables, sticking out under the roof at both ends.
	func _purlins() -> void:
		var x0 := -L * 0.5 - float(p.gable_overhang) + 0.05
		var x1 := L * 0.5 + float(p.gable_overhang) - 0.05
		var n: int = p.purlins_per_side
		for j in range(-n, n + 1):
			var z := W * 0.5 * float(j) / float(n + 1)
			var y := ridge_y - absf(z) * tan_p - r * 1.1
			_run_x(y, z, x0, x1, [], 0.9)
		# Wall plates under the eaves carry the rafters/boards to the overhang
		for side in [-1.0, 1.0]:
			_run_x(wall_top + r * 0.3, side * W * 0.5, x0, x1, [], 0.9)

	# --- Roof -----------------------------------------------------------------------------

	func _roof_spec() -> Dictionary:
		return {
			"half_length": L * 0.5 + float(p.gable_overhang),
			"eave_z": W * 0.5 + float(p.eave_overhang),
			"top_y": ridge_y + r * 1.1,   # boards rest on top of the purlins
			"tan_pitch": tan_p,
			"roof_type": p.roof_type,
			"board_color": (p.board_color as Color).lerp(p.log_color, 0.2),
			"trim_color": (p.board_color as Color).lerp(p.log_color, 0.35),
			"turf_color": p.turf_color,
			"thatch_color": p.thatch_color,
			"eave_log": func(y: float, z: float, x0: float, x1: float) -> void:
				_run_x(y + r * 0.5, z, x0, x1, [], 0.6, _log_color().darkened(0.1)),
		}

	func _roof() -> void:
		GableRoof.build(_roof_spec(), roof, cover, wood, rng)

	func _louvre_center() -> Vector3:
		return Vector3(L * 0.15, GableRoof.surface_y(_roof_spec(), 0.0) + 0.15, 0.0)

	func _louvre() -> void:
		var c := _louvre_center()
		BuildingMeshUtils.add_box(wood, c, Vector3(0.8, 0.5, 0.8), (p.board_color as Color).lerp(p.log_color, 0.3))
		BuildingMeshUtils.add_box(wood, c + Vector3(0, 0.32, 0), Vector3(1.0, 0.08, 1.0), p.board_color)

	# --- Door -----------------------------------------------------------------------------

	## Door opening along the front wall, at least `clear` from the corners and cross walls
	## (where the laft joints are); the requested offset is moved to the nearest free spot.
	func _door_span_long() -> Vector2:
		var half := float(p.door_width) * 0.5
		var clear := half + 0.5
		var lo := -L * 0.5 + clear
		var hi := L * 0.5 - clear
		var cx := clampf(float(p.door_offset) * L, lo, hi)
		for x in cross_xs:
			if absf(cx - x) < clear:
				var left := x - clear
				var right := x + clear
				cx = left if (cx <= x and left >= lo) or right > hi else right
		return Vector2(cx - half, cx + half)

	func _door_span_gable() -> Vector2:
		var half := float(p.door_width) * 0.5
		var lim := maxf(0.0, W * 0.5 - half - 0.4)
		var cz := clampf(float(p.door_offset) * W, -lim, lim)
		return Vector2(cz - half, cz + half)

	func _door() -> void:
		var dh: float = p.door_height
		var post := Vector3(0.12, dh + h * 0.5, r * 2.2)
		if p.door_wall == "gable":
			_lintel_gable()
		var door_c := (p.board_color as Color).lerp(p.log_color, 0.25)
		if p.door_wall == "long":
			var s := _door_span_long()
			var z := W * 0.5
			for x in [s.x, s.y]:
				BuildingMeshUtils.add_box(wood, Vector3(x, base_y + post.y * 0.5, z), post, _log_color())
			BuildingMeshUtils.add_box(wood, Vector3((s.x + s.y) * 0.5, base_y + dh * 0.5, z - r * 0.4), Vector3(s.y - s.x, dh, 0.06), door_c)
			if base_y > 0.05:
				BuildingFoundation.threshold_step(stone, Vector3((s.x + s.y) * 0.5, 0.0, z), Vector3(0, 0, 1),
					s.y - s.x, base_y, ground, p.stone_color)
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

	## Header log over a gable door that reaches above the wall: the first gable course above the
	## opening rests on it, so the gable is not left hanging.
	func _lintel_gable() -> void:
		var s := _door_span_gable()
		var y := base_y + float(p.door_height) + r * PROFILE_HALF_HEIGHT
		_log(Vector3(L * 0.5 + r * 0.6, y, s.x - 0.25), Vector3(L * 0.5 + r * 0.6, y, s.y + 0.25), 0.8)

	func _door_outside() -> Vector3:
		if p.door_wall == "long":
			var s := _door_span_long()
			return Vector3((s.x + s.y) * 0.5, 0.0, W * 0.5 + 1.2)
		var g := _door_span_gable()
		return Vector3(L * 0.5 + 1.2, 0.0, (g.x + g.y) * 0.5)

	# --- Foundation -----------------------------------------------------------------------

	func _foundation() -> void:
		if p.foundation == "drystone":
			BuildingFoundation.drystone_ring(drystone, L, W, base_y, p.foundation_width, ground, Color.WHITE)
			BuildingFoundation.earth_platform(stone, L, W, base_y, p.foundation_width, p.earth_color)
			return
		var lines: Array = []
		for side in [-1.0, 1.0]:
			lines.append([Vector3(-L * 0.5, 0.0, side * W * 0.5), Vector3(L * 0.5, 0.0, side * W * 0.5)])
		var walls_x: Array[float] = [-L * 0.5, L * 0.5]
		walls_x.append_array(cross_xs)
		for x in walls_x:
			lines.append([Vector3(x, 0.0, -W * 0.5), Vector3(x, 0.0, W * 0.5)])
		BuildingFoundation.stone_pads(stone, rng, lines, 1.6, base_y, ground, p.stone_color)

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

	func _plain_material(roughness: float) -> StandardMaterial3D:
		var m := StandardMaterial3D.new()
		m.vertex_color_use_as_albedo = true
		m.vertex_color_is_srgb = true
		m.roughness = roughness
		return m
