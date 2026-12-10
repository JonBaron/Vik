class_name PostBuildingGenerator
extends RefCounted
## Procedural post-built (stolpe/stav) building: load-bearing posts at the corners and along the
## walls, wall plates (stavlegje) on top, tie beams across, a gable roof (GableRoof) on purlins and
## a ridge beam, and a light wall fill between the posts:
##   fill "planks" - vertical planks side by side (stave/plank walls)
##   fill "wattle" - wattle and daub panels (one flat panel per bay with a clay texture)
##   base "earthfast" - posts dug into the ground, no foundation
##   base "sill"      - posts stand on sills (svill) on a foundation (dry-stone ring wall or pads)
## Wide buildings get two inner rows of roof-bearing posts carrying their own purlins.
## Same local space and metadata as LogBuildingGenerator: metres, Y up, X along the ridge, origin
## at ground level in the middle (the highest ground under the walls), door wall facing +Z (or the
## +X gable). No timber is longer than max_timber_length: plates, sills and roof beams are split
## over posts or tie beams; beams across the building are whole, so the width is limited to
## max_timber_length - 0.4.

const DEFAULTS: Dictionary = {
	"seed": 0,
	"length": 12.0,              # outer wall line, X (m)
	"width": 6.0,                # outer wall line, Z (m)
	"wall_height": 2.2,          # floor to the top of the wall posts (m)
	"post_spacing": 2.5,         # target distance between wall posts (game value, 2-3 m)
	"post_size": 0.22,           # square post section (m)
	"inner_posts": "auto",       # "auto" (when wider than 6.5 m) | "yes" | "no"
	"fill": "planks",            # "planks" | "wattle"
	"base": "sill",              # "sill" | "earthfast"
	"max_timber_length": 9.0,
	"roof_pitch_deg": 30.0,
	"eave_overhang": 0.5,
	"gable_overhang": 0.45,
	"roof_type": "turf",         # "turf" | "board" | "thatch"
	"door_wall": "long",         # "long" (front +Z) | "gable" (+X)
	"door_width": 1.0,
	"door_height": 1.75,
	"door_offset": 0.0,          # -0.5..0.5 along the door wall
	"foundation": "drystone",    # "drystone" | "pads"; earthfast posts never get a foundation
	"foundation_height": 0.35,
	"foundation_width": 0.45,
	"smoke_louvre": true,
	"wood_color": Color(0.42, 0.33, 0.24),
	"plank_color": Color(0.46, 0.37, 0.27),
	"daub_color": Color(0.62, 0.52, 0.40),
	"board_color": Color(0.24, 0.19, 0.15),
	"turf_color": Color(0.50, 0.58, 0.28),
	"thatch_color": Color(0.62, 0.52, 0.34),
	"stone_color": Color(0.40, 0.39, 0.36),
	"earth_color": Color(0.33, 0.27, 0.20),
}

## Ready-made parameter sets. Values in `overrides` win over the preset.
const PRESETS: Dictionary = {
	"stolpehus": {"length": 8.0, "width": 5.6, "wall_height": 2.1, "fill": "planks", "base": "sill"},
	"langhus": {"length": 20.0, "width": 8.0, "wall_height": 2.0, "fill": "wattle", "base": "earthfast",
		"roof_pitch_deg": 34.0, "door_offset": -0.2, "inner_posts": "yes", "post_spacing": 2.8},
	"bur": {"length": 4.2, "width": 3.6, "wall_height": 1.9, "fill": "planks", "base": "sill", "foundation": "pads",
		"foundation_height": 0.45, "roof_type": "board", "smoke_louvre": false, "door_width": 0.85},
	"naust": {"length": 10.0, "width": 5.6, "wall_height": 2.1, "fill": "planks", "base": "sill",
		"foundation": "pads", "foundation_height": 0.15, "roof_type": "board", "roof_pitch_deg": 32.0,
		"door_wall": "gable", "door_width": 3.4, "door_height": 1.9, "smoke_louvre": false},
}

const PLANK_WIDTH: float = 0.26
const PLANK_T: float = 0.06
const DAUB_T: float = 0.12
const BEAM: float = 0.2
const SILL_H: float = 0.2


static func params_for(preset: String, overrides: Dictionary = {}) -> Dictionary:
	var p := DEFAULTS.duplicate()
	p.merge(PRESETS.get(preset, {}), true)
	p.merge(overrides, true)
	return p


## Checks and corrects parameters like LogBuildingGenerator.validate(). Returns {"params", "warnings"}.
static func validate(params: Dictionary) -> Dictionary:
	var V := BuildingValidation
	var p := DEFAULTS.duplicate()
	p.merge(params, true)
	var w: Array = []
	if not p.seed is int:
		w.append("seed: not an int, using 0")
		p.seed = 0
	var maxlen := V.number(p, DEFAULTS, "max_timber_length", 3.0, 15.0, w)
	var spacing := V.number(p, DEFAULTS, "post_spacing", 1.5, minf(3.5, maxlen - 0.5), w)
	V.number(p, DEFAULTS, "post_size", 0.14, 0.4, w)
	var length := V.number(p, DEFAULTS, "length", 3.0, 40.0, w)
	# Tie beams and gable plates span the whole width in one piece.
	var width := V.number(p, DEFAULTS, "width", 2.5, clampf(maxlen - 0.4, 2.5, 12.0), w)
	if width + 0.4 > maxlen:
		w.append("max_timber_length: %.2f too short for the narrowest width, using %.2f" % [maxlen, width + 0.4])
		p.max_timber_length = width + 0.4
	var wh := V.number(p, DEFAULTS, "wall_height", 1.4, 4.0, w)
	V.number(p, DEFAULTS, "roof_pitch_deg", 15.0, 55.0, w)
	V.number(p, DEFAULTS, "eave_overhang", 0.0, 1.5, w)
	V.number(p, DEFAULTS, "gable_overhang", 0.0, 1.5, w)
	V.choice(p, DEFAULTS, "inner_posts", ["auto", "yes", "no"], w)
	V.choice(p, DEFAULTS, "fill", ["planks", "wattle"], w)
	var base := V.choice(p, DEFAULTS, "base", ["sill", "earthfast"], w)
	V.choice(p, DEFAULTS, "roof_type", GableRoof.TYPES, w)
	var door_wall := V.choice(p, DEFAULTS, "door_wall", ["long", "gable"], w)
	var wall_len := length if door_wall == "long" else width
	V.number(p, DEFAULTS, "door_width", 0.6, maxf(0.6, minf(wall_len - 1.4, 4.0)), w)
	V.number(p, DEFAULTS, "door_height", 1.2, wh - 0.25, w)
	V.number(p, DEFAULTS, "door_offset", -0.5, 0.5, w)
	var foundation := V.choice(p, DEFAULTS, "foundation", ["drystone", "pads"], w)
	if base == "earthfast":
		p.foundation = "none"
		p.foundation_height = 0.0
	elif foundation == "drystone":
		V.number(p, DEFAULTS, "foundation_height", 0.25, 0.6, w)
	else:
		V.number(p, DEFAULTS, "foundation_height", 0.0, 1.0, w)
	V.number(p, DEFAULTS, "foundation_width", 0.35, 0.6, w)
	V.flag(p, DEFAULTS, "smoke_louvre", w)
	for key in ["wood_color", "plank_color", "daub_color", "board_color", "turf_color", "thatch_color",
			"stone_color", "earth_color"]:
		V.color(p, DEFAULTS, key, w)
	return {"params": p, "warnings": w}


## Builds the building. Metadata as LogBuildingGenerator ("ridge_height", "smoke_position",
## "footprint", "door_position", "wall_size", "floor_height", "warnings") plus "generator" = "post",
## "longest_timber" and "posts" (Vector3 foot of every post, for tests).
static func build(params: Dictionary, ground: Callable = BuildingSite.flat()) -> Node3D:
	var v := validate(params)
	var b := _Builder.new(v.params, ground)
	var node := b.build()
	node.set_meta("warnings", v.warnings)
	return node


class _Builder:
	var p: Dictionary
	var ground: Callable
	var rng := RandomNumberGenerator.new()
	var wood := SurfaceTool.new()
	var daub := SurfaceTool.new()
	var roof := SurfaceTool.new()
	var cover := SurfaceTool.new()
	var stone := SurfaceTool.new()
	var drystone := SurfaceTool.new()

	var L: float
	var W: float
	var ps: float
	var floor_y: float        # top of the sills (or the ground line for earthfast posts)
	var post_top: float
	var plate_top: float
	var tan_p: float
	var inner_z: float = 0.0  # inner post rows at z = ±inner_z (0 = none)
	var long_posts: Array[float] = []
	var gable_posts: Array[float] = []
	var door_span := Vector2.ZERO
	var longest_timber: float = 0.0
	var post_feet: Array = []

	func _init(params: Dictionary, ground_fn: Callable) -> void:
		p = params
		ground = ground_fn
		rng.seed = int(p.seed) * 6151 + 29
		L = p.length
		W = p.width
		ps = p.post_size
		floor_y = float(p.foundation_height) + (SILL_H if p.base == "sill" else 0.0)
		post_top = floor_y + float(p.wall_height)
		plate_top = post_top + BEAM
		tan_p = tan(deg_to_rad(p.roof_pitch_deg))
		var inner: bool = p.inner_posts == "yes" or (p.inner_posts == "auto" and W > 6.5)
		if inner:
			inner_z = W * 0.5 - clampf(W * 0.25, 1.4, 2.6)
		for s in [wood, daub, roof, cover, stone, drystone]:
			s.begin(Mesh.PRIMITIVE_TRIANGLES)
		_layout_posts()

	func build() -> Node3D:
		_foundation()
		_posts()
		_beams()
		_fills()
		_gable_fill()
		_roof_frame()
		GableRoof.build(_roof_spec(), roof, cover, wood, rng)
		_door()
		if p.smoke_louvre:
			_louvre()
		var mesh := ArrayMesh.new()
		_commit(wood, mesh, _wood_material())
		if p.fill == "wattle":
			_commit(daub, mesh, _daub_material())
		_commit(roof, mesh, _wood_material())
		_commit(stone, mesh, _plain_material())
		if p.foundation == "drystone":
			_commit(drystone, mesh, DryStoneTextureGenerator.material(absi(int(p.seed)) % 4))
		if p.roof_type != "board":
			_commit(cover, mesh, GableRoof.cover_material(p.roof_type))
		var mi := MeshInstance3D.new()
		mi.name = "PostBuildingMesh"
		mi.mesh = mesh
		var root := Node3D.new()
		root.name = "PostBuilding"
		root.add_child(mi)
		var spec := _roof_spec()
		root.set_meta("ridge_height", GableRoof.surface_y(spec, 0.0))
		var smoke := _louvre_center() + Vector3(0, 0.45, 0) if p.smoke_louvre \
			else Vector3(L * 0.15, GableRoof.surface_y(spec, 0.0) + 0.3, 0.0)
		root.set_meta("smoke_position", smoke)
		root.set_meta("footprint", Vector2(L + 2.0 * float(p.gable_overhang) + 0.3, W + 2.0 * float(p.eave_overhang) + 0.3))
		root.set_meta("door_position", _door_outside())
		root.set_meta("wall_size", Vector2(L, W))
		root.set_meta("floor_height", floor_y)
		root.set_meta("longest_timber", longest_timber)
		root.set_meta("posts", post_feet)
		root.set_meta("generator", "post")
		return root

	# --- Layout -----------------------------------------------------------------------------

	## Wall posts at about post_spacing; jamb posts at both door edges replace any post that would
	## stand in or right next to the opening. The door keeps clear of the corners.
	func _layout_posts() -> void:
		long_posts = _even(-L * 0.5, L * 0.5, float(p.post_spacing))
		gable_posts = _even(-W * 0.5, W * 0.5, float(p.post_spacing))
		var long_door: bool = p.door_wall == "long"
		var span := L if long_door else W
		var half := float(p.door_width) * 0.5
		var lim := maxf(0.0, span * 0.5 - half - ps - 0.4)
		var c := clampf(float(p.door_offset) * span, -lim, lim)
		door_span = Vector2(c - half, c + half)
		var posts := long_posts if long_door else gable_posts
		var kept: Array[float] = []
		for x in posts:
			if x > door_span.x - ps * 1.6 and x < door_span.y + ps * 1.6:
				continue
			kept.append(x)
		kept.append(door_span.x - ps * 0.5)
		kept.append(door_span.y + ps * 0.5)
		kept.sort()
		if long_door:
			long_posts = kept
		else:
			gable_posts = kept

	static func _even(a: float, b: float, spacing: float) -> Array[float]:
		var n := maxi(1, roundi((b - a) / spacing))
		var out: Array[float] = []
		for i in range(n + 1):
			out.append(lerpf(a, b, float(i) / n))
		return out

	func _ground(x: float, z: float) -> float:
		return float(ground.call(x, z))

	# --- Frame ------------------------------------------------------------------------------

	func _post(x: float, z: float, top: float, size: float = ps) -> void:
		var bottom := floor_y
		if p.base == "earthfast":
			bottom = minf(_ground(x, z), 0.0) - 0.4
		post_feet.append(Vector3(x, bottom, z))
		_timber(Vector3(x, bottom, z), Vector3(x, top, z), Vector2(size, size) * rng.randf_range(0.95, 1.05))

	func _posts() -> void:
		var hl := L * 0.5
		var hw := W * 0.5
		# Posts are centred on the wall lines; plank fill is flush with their outer faces.
		for side: float in [-1.0, 1.0]:
			for x in long_posts:
				_post(x, side * hw, post_top)
			for z in gable_posts:
				if absf(z) < hw - 0.01:
					_post(side * hl, z, post_top)
		if inner_z > 0.0:
			for x in _inner_xs():
				for side: float in [-1.0, 1.0]:
					_post(x, side * inner_z, _under_roof(inner_z) - BEAM)

	## Inner post rows stand every second wall bay (or every bay in short buildings), not in the gables.
	func _inner_xs() -> Array[float]:
		var base := _even(-L * 0.5, L * 0.5, float(p.post_spacing) * 2.0)
		var out: Array[float] = [0.0]
		if base.size() > 2:
			out.assign(base.slice(1, base.size() - 1))
		return out

	## Square timber from a to b; records the longest piece.
	func _timber(a: Vector3, b: Vector3, section: Vector2, color := Color(-1, 0, 0)) -> void:
		var len := a.distance_to(b)
		if len < 0.02:
			return
		longest_timber = maxf(longest_timber, len)
		var d := (b - a) / len
		var up := Vector3.UP if absf(d.y) < 0.95 else Vector3.BACK
		var x := up.cross(d).normalized()
		var y := d.cross(x).normalized()
		var c := _wood_color() if color.r < 0.0 else color
		BuildingMeshUtils.add_box(wood, (a + b) * 0.5, Vector3(section.x, section.y, len), c, Basis(x, y, d))

	## Beam along X at (y, z) from a to b, split over `supports` (x positions) so no piece is longer
	## than max_timber_length; pieces meet on a support.
	func _beam_x(y: float, z: float, a: float, b: float, supports: Array[float], section := Vector2(BEAM, BEAM)) -> void:
		for piece in _split(a, b, supports):
			_timber(Vector3(piece.x, y, z), Vector3(piece.y, y, z), section)

	func _split(a: float, b: float, supports: Array[float]) -> Array[Vector2]:
		var maxlen: float = p.max_timber_length
		var out: Array[Vector2] = []
		var start := a
		while b - start > maxlen:
			var cut := start + maxlen
			var best := -INF
			for s in supports:
				if s > start + 0.5 and s <= cut:
					best = maxf(best, s)
			cut = best if best > -INF else cut
			out.append(Vector2(start, cut))
			start = cut
		out.append(Vector2(start, b))
		return out

	func _beams() -> void:
		var hl := L * 0.5
		var hw := W * 0.5
		var y := post_top + BEAM * 0.5
		for side: float in [-1.0, 1.0]:
			# Wall plates (stavlegje) on the long-wall posts, gable plates across the ends
			_beam_x(y, side * hw, -hl - 0.15, hl + 0.15, long_posts)
			_timber(Vector3(side * hl, y - BEAM * 0.02, -hw), Vector3(side * hl, y - BEAM * 0.02, hw), Vector2(BEAM, BEAM * 0.96))
			if p.base == "sill":
				var sy := floor_y - SILL_H * 0.5
				_beam_x(sy, side * hw, -hl - 0.1, hl + 0.1, long_posts, Vector2(BEAM, SILL_H))
				_timber(Vector3(side * hl, sy, -hw + 0.1), Vector3(side * hl, sy, hw - 0.1), Vector2(BEAM, SILL_H))
		if inner_z > 0.0:
			var iy := _under_roof(inner_z) - BEAM * 0.5
			for side: float in [-1.0, 1.0]:
				_beam_x(iy, side * inner_z, -hl, hl, _inner_xs())
			# Tie beams across the inner rows carry the ridge struts
			for x in _inner_xs():
				_timber(Vector3(x, iy - BEAM, -inner_z - 0.1), Vector3(x, iy - BEAM, inner_z + 0.1), Vector2(BEAM, BEAM))
		else:
			# Tie beams between the post tops, under the plates, clear of the roof at the eaves
			for x in _tie_xs():
				var ty := post_top - BEAM * 0.5
				_timber(Vector3(x, ty, -hw + ps * 0.5), Vector3(x, ty, hw - ps * 0.5), Vector2(BEAM * 0.9, BEAM))

	## Tie beams (bindbjelker) across the walls at the inner long-wall posts.
	func _tie_xs() -> Array[float]:
		var out: Array[float] = []
		for x in long_posts:
			if absf(x) < L * 0.5 - 0.3 and (x < door_span.x - ps or x > door_span.y + ps or p.door_wall != "long"):
				out.append(x)
		return out

	## Height of the underside of the roof boards at distance |z| from the ridge.
	func _under_roof(z: float) -> float:
		return plate_top + (W * 0.5 - absf(z)) * tan_p

	## Ridge beam and purlins under the roof boards, resting on the gables and on struts from the
	## tie beams (or the inner post rows).
	func _roof_frame() -> void:
		var hl := L * 0.5 + float(p.gable_overhang) - 0.05
		var supports := _inner_xs() if inner_z > 0.0 else _tie_xs()
		var tie_top := _under_roof(inner_z) - BEAM if inner_z > 0.0 else post_top
		var zs: Array[float] = [0.0]
		if inner_z == 0.0:
			# Without inner rows, a purlin halfway up each slope on struts from the tie beams
			zs.append_array([-W * 0.25, W * 0.25])
		for z in zs:
			var top := _under_roof(z)
			_beam_x(top - BEAM * 0.5, z, -hl, hl, supports)
			# Struts where beam sections meet, and gable posts under the ridge
			for x in _joints(-hl, hl, supports):
				_timber(Vector3(x, tie_top, z), Vector3(x, top - BEAM, z), Vector2(0.16, 0.16))
			if z == 0.0:
				for side: float in [-1.0, 1.0]:
					_timber(Vector3(side * L * 0.5, plate_top, 0.0), Vector3(side * L * 0.5, top - BEAM, 0.0), Vector2(ps, ps) * 0.9)

	func _joints(a: float, b: float, supports: Array[float]) -> Array[float]:
		var out: Array[float] = []
		var pieces := _split(a, b, supports)
		for i in range(1, pieces.size()):
			out.append(pieces[i].x)
		return out

	# --- Walls ------------------------------------------------------------------------------

	## Fill between consecutive posts of each wall; the door bay is open below the lintel.
	func _fills() -> void:
		var hl := L * 0.5
		var hw := W * 0.5
		var top := post_top
		for side: float in [-1.0, 1.0]:
			var door_here: bool = p.door_wall == "long" and side > 0.0
			_wall_fill(long_posts, side * hw, true, top, door_here)
			_wall_fill(gable_posts, side * hl, false, top, p.door_wall == "gable" and side > 0.0)

	func _wall_fill(posts: Array[float], line: float, along_x: bool, top: float, has_door: bool) -> void:
		for i in posts.size() - 1:
			var a := posts[i] + ps * 0.5
			var b := posts[i + 1] - ps * 0.5
			if b - a < 0.05:
				continue
			var bottom := floor_y
			var is_door := has_door and a >= door_span.x - ps and b <= door_span.y + ps
			if is_door:
				var lintel := floor_y + float(p.door_height)
				_panel(a, b, line, along_x, lintel + BEAM * 0.7, top)
				var la := _pt(a - ps * 0.5, line, along_x)
				var lb := _pt(b + ps * 0.5, line, along_x)
				_timber(Vector3(la.x, lintel + BEAM * 0.35, la.z), Vector3(lb.x, lintel + BEAM * 0.35, lb.z), Vector2(ps, BEAM * 0.7))
				continue
			_panel(a, b, line, along_x, bottom, top)

	func _pt(t: float, line: float, along_x: bool) -> Vector3:
		return Vector3(t, 0.0, line) if along_x else Vector3(line, 0.0, t)

	## Fill panel between a and b along the wall at `line`, from y0 to y1. Earthfast walls reach
	## down to the ground, following it plank by plank.
	func _panel(a: float, b: float, line: float, along_x: bool, y0: float, y1: float) -> void:
		var out_n := signf(line)
		if p.fill == "wattle":
			var bottom := y0
			if p.base == "earthfast" and y0 <= floor_y + 0.01:
				bottom = minf(minf(_ground(_pt(a, line, along_x).x, _pt(a, line, along_x).z),
					_ground(_pt(b, line, along_x).x, _pt(b, line, along_x).z)), 0.0) - 0.05
			var c := _pt((a + b) * 0.5, line, along_x)
			var size := Vector3(b - a, y1 - bottom, DAUB_T) if along_x else Vector3(DAUB_T, y1 - bottom, b - a)
			var col: Color = (p.daub_color as Color) * rng.randf_range(0.92, 1.06)
			col.a = 1.0
			BuildingMeshUtils.add_box(daub, Vector3(c.x, (y1 + bottom) * 0.5, c.z), size, col)
			return
		var n := maxi(1, roundi((b - a) / PLANK_WIDTH))
		var w := (b - a) / n
		# Planks sit a little behind the outer face of the posts, so the posts show.
		var off := out_n * (ps * 0.5 - PLANK_T * 0.5 - 0.04)
		for i in n:
			var t := a + w * (i + 0.5)
			var c := _pt(t, line + off, along_x)
			var bottom := y0
			if p.base == "earthfast" and y0 <= floor_y + 0.01:
				bottom = minf(_ground(c.x, c.z), 0.0) - 0.05
			var size := Vector3(w * 0.97, y1 - bottom, PLANK_T) if along_x else Vector3(PLANK_T, y1 - bottom, w * 0.97)
			BuildingMeshUtils.add_box(wood, Vector3(c.x, (y1 + bottom) * 0.5, c.z), size, _plank_color())

	## Vertical boards closing the gable triangles above the gable plates.
	func _gable_fill() -> void:
		var hw := W * 0.5
		var y0 := plate_top
		var n := maxi(2, roundi(W / PLANK_WIDTH))
		var w := W / n
		for side: float in [-1.0, 1.0]:
			var x := side * (L * 0.5)
			for i in n:
				var z0 := -hw + w * i
				var z1 := z0 + w * 0.97
				var t0 := _under_roof(z0) - 0.02
				var t1 := _under_roof(z1) - 0.02
				if minf(t0, t1) <= y0 + 0.02:
					continue
				var c: Array = []
				var xa := x - PLANK_T * 0.5
				var xb := x + PLANK_T * 0.5
				# Corner bits: 0 = x side, 1 = top, 2 = z side
				for k in 8:
					var z := z1 if k & 4 else z0
					var top := t1 if k & 4 else t0
					c.append(Vector3(xb if k & 1 else xa, top if k & 2 else y0, z))
				BuildingMeshUtils.add_hexahedron(wood, c, _plank_color())

	# --- Roof, door, foundation --------------------------------------------------------------

	func _roof_spec() -> Dictionary:
		var vert := sqrt(1.0 + tan_p * tan_p)
		return {
			"half_length": L * 0.5 + float(p.gable_overhang),
			"eave_z": W * 0.5 + float(p.eave_overhang),
			"top_y": _under_roof(0.0) + GableRoof.BOARD_T * vert,
			"tan_pitch": tan_p,
			"roof_type": p.roof_type,
			"board_color": (p.board_color as Color).lerp(p.wood_color, 0.2),
			"trim_color": (p.board_color as Color).lerp(p.wood_color, 0.35),
			"turf_color": p.turf_color,
			"thatch_color": p.thatch_color,
			"eave_log": func(y: float, z: float, x0: float, x1: float) -> void:
				for piece in _split(x0, x1, long_posts):
					var a := Vector3(piece.x, y + 0.06, z)
					var b := Vector3(piece.y, y + 0.06, z)
					longest_timber = maxf(longest_timber, a.distance_to(b))
					BuildingMeshUtils.add_log(wood, a, b, 0.08, _wood_color().darkened(0.1)),
		}

	func _louvre_center() -> Vector3:
		return Vector3(L * 0.15, GableRoof.surface_y(_roof_spec(), 0.0) + 0.15, 0.0)

	func _louvre() -> void:
		var c := _louvre_center()
		BuildingMeshUtils.add_box(wood, c, Vector3(0.8, 0.5, 0.8), (p.board_color as Color).lerp(p.wood_color, 0.3))
		BuildingMeshUtils.add_box(wood, c + Vector3(0, 0.32, 0), Vector3(1.0, 0.08, 1.0), p.board_color)

	func _door() -> void:
		var dh: float = p.door_height
		var leaf_c := (p.board_color as Color).lerp(p.plank_color, 0.4)
		var mid := (door_span.x + door_span.y) * 0.5
		var w := door_span.y - door_span.x
		if p.door_wall == "long":
			var z := W * 0.5
			BuildingMeshUtils.add_box(wood, Vector3(mid, floor_y + dh * 0.5, z - ps * 0.5), Vector3(w, dh, 0.05), leaf_c)
			if floor_y > 0.05:
				BuildingFoundation.threshold_step(stone, Vector3(mid, 0.0, z), Vector3(0, 0, 1), w, floor_y, ground, p.stone_color)
		else:
			var x := L * 0.5
			var half := w * 0.5
			for i in 2:
				var edge: float = door_span.x if i == 0 else door_span.y
				var dirz := 1.0 if i == 0 else -1.0
				var basis := Basis(Vector3.UP, -deg_to_rad(18.0) * dirz)
				var centre := Vector3(x, floor_y + dh * 0.5, edge) + basis * Vector3(0.03, 0.0, dirz * half * 0.5)
				BuildingMeshUtils.add_box(wood, centre, Vector3(0.05, dh, half), leaf_c, basis)

	func _door_outside() -> Vector3:
		var mid := (door_span.x + door_span.y) * 0.5
		if p.door_wall == "long":
			return Vector3(mid, 0.0, W * 0.5 + 1.2)
		return Vector3(L * 0.5 + 1.2, 0.0, mid)

	func _foundation() -> void:
		if p.base == "earthfast":
			return
		var base := float(p.foundation_height)
		if p.foundation == "drystone":
			BuildingFoundation.drystone_ring(drystone, L, W, base, p.foundation_width, ground, Color.WHITE)
			BuildingFoundation.earth_platform(stone, L, W, base, p.foundation_width, p.earth_color)
			return
		var lines: Array = []
		for side: float in [-1.0, 1.0]:
			lines.append([Vector3(-L * 0.5, 0.0, side * W * 0.5), Vector3(L * 0.5, 0.0, side * W * 0.5)])
			lines.append([Vector3(side * L * 0.5, 0.0, -W * 0.5), Vector3(side * L * 0.5, 0.0, W * 0.5)])
		BuildingFoundation.stone_pads(stone, rng, lines, 1.6, base, ground, p.stone_color)

	# --- Colours and materials -----------------------------------------------------------------

	func _wood_color() -> Color:
		var c: Color = p.wood_color
		var k := rng.randf_range(0.9, 1.08)
		return Color(c.r * k, c.g * k, c.b * k * rng.randf_range(0.95, 1.03))

	func _plank_color() -> Color:
		var c: Color = p.plank_color
		var k := rng.randf_range(0.86, 1.1)
		return Color(c.r * k * rng.randf_range(0.97, 1.03), c.g * k, c.b * k)

	func _commit(st: SurfaceTool, mesh: ArrayMesh, mat: Material) -> void:
		st.set_material(mat)
		st.commit(mesh)

	func _wood_material() -> StandardMaterial3D:
		var m := StandardMaterial3D.new()
		m.vertex_color_use_as_albedo = true
		m.albedo_texture = BuildingMeshUtils.wood_grain_texture()
		m.roughness = 0.9
		return m

	func _daub_material() -> StandardMaterial3D:
		var m := StandardMaterial3D.new()
		m.vertex_color_use_as_albedo = true
		m.albedo_texture = BuildingMeshUtils.daub_texture()
		m.uv1_triplanar = true
		m.uv1_scale = Vector3(0.6, 0.6, 0.6)
		m.roughness = 1.0
		return m

	func _plain_material() -> StandardMaterial3D:
		var m := StandardMaterial3D.new()
		m.vertex_color_use_as_albedo = true
		m.vertex_color_is_srgb = true
		m.roughness = 0.95
		return m
