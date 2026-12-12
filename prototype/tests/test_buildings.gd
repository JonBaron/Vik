extends "res://tests/test_suite.gd"
## Building generator tests (laft, post, foundations, facade, farmyard layout).
## Run: godot --headless --path prototype res://tests/test_runner.tscn -- res://tests/test_buildings.gd


func _run_tests() -> void:
	_test_log_length()
	_test_doors()
	_test_invalid_params()
	_test_determinism()
	_test_winding()
	_test_post_generator()
	_test_foundation_terrain()
	_test_yard_mesh_keeps_slope()
	_test_facade()
	_test_settlement()


func _log_params() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for preset in LogBuildingGenerator.PRESETS:
		out.append(LogBuildingGenerator.params_for(preset, {"seed": 3}))
	var rng := RandomNumberGenerator.new()
	rng.seed = 99
	for i in 24:
		var p := LogBuildingGenerator.random_params(rng, rng.randf())
		p.seed = i
		p.max_log_length = rng.randf_range(3.0, 12.0)
		p.gable_overhang = rng.randf_range(0.0, 1.5)
		p.door_wall = "gable" if i % 3 == 0 else "long"
		p.door_offset = rng.randf_range(-0.5, 0.5)
		out.append(p)
	return out


func _test_log_length() -> void:
	for p in _log_params():
		var node := LogBuildingGenerator.build(p)
		var limit: float = node.get_meta("longest_log")
		var maxlog: float = LogBuildingGenerator.validate(p).params.max_log_length
		check(limit <= maxlog + 1e-3, "longest log %.2f > max %.2f (seed %d)" % [limit, maxlog, p.seed])
		node.free()


## No log reaches into the door opening (whole log profile, including gable triangle logs).
func _test_doors() -> void:
	for p in _log_params():
		var v: Dictionary = LogBuildingGenerator.validate(p)
		var q: Dictionary = v.params
		var node := LogBuildingGenerator.build(p)
		var size: Vector2 = node.get_meta("wall_size")
		var base: float = node.get_meta("floor_height")
		var door: Vector3 = node.get_meta("door_position")
		var gable: bool = q.door_wall == "gable"
		var half_w := float(q.door_width) * 0.5 - 0.01
		var centre := door.z if gable else door.x
		var wall := size.x * 0.5 if gable else size.y * 0.5
		var hit := 0
		for l in node.get_meta("logs"):
			var a: Vector3 = l[0]
			var b: Vector3 = l[1]
			var rad: float = l[2]
			for k in 21:
				var pt := a.lerp(b, k / 20.0)
				var along := pt.z if gable else pt.x
				var across := pt.x if gable else pt.z
				var ext := rad * LogBuildingGenerator.PROFILE_HALF_HEIGHT
				if absf(along - centre) < half_w and absf(across - wall) < rad \
						and pt.y - ext < base + float(q.door_height) - 0.01 and pt.y + ext > base + 0.01:
					hit += 1
		check(hit == 0, "%d log samples in the %s door opening (seed %d)" % [hit, q.door_wall, p.seed])
		node.free()


func _test_invalid_params() -> void:
	var bad := {"length": NAN, "width": 99.0, "log_diameter": -1.0, "roof_type": "glass",
		"door_wall": "roof", "wall_height": INF, "purlins_per_side": 40, "seed": "x", "log_color": 5}
	var v: Dictionary = LogBuildingGenerator.validate(bad)
	check(v.warnings.size() >= 8, "expected warnings for every bad value, got %s" % [v.warnings])
	var node := LogBuildingGenerator.build(bad)
	check(not (node.get_meta("warnings") as Array).is_empty(), "build() keeps warnings")
	check(_finite(node), "invalid params gave non-finite vertices")
	node.free()


func _test_determinism() -> void:
	var p := LogBuildingGenerator.params_for("langhus", {"seed": 42})
	var a := _vertex_hash(LogBuildingGenerator.build(p))
	var b := _vertex_hash(LogBuildingGenerator.build(p))
	check(a == b, "same seed gave different meshes")
	p.seed = 43
	check(a != _vertex_hash(LogBuildingGenerator.build(p)), "different seeds gave identical meshes")


func _test_winding() -> void:
	for preset in LogBuildingGenerator.PRESETS:
		for roof in GableRoof.TYPES:
			var node := LogBuildingGenerator.build(LogBuildingGenerator.params_for(preset, {"seed": 5, "roof_type": roof}))
			_check_winding(node, "laft %s %s" % [preset, roof])
	for preset in PostBuildingGenerator.PRESETS:
		for fill in ["planks", "wattle"]:
			var node := PostBuildingGenerator.build(PostBuildingGenerator.params_for(preset, {"seed": 5, "fill": fill}))
			_check_winding(node, "post %s %s" % [preset, fill])


## Godot front faces are clockwise: (c - a) x (b - a) should agree with the vertex normals.
func _check_winding(node: Node3D, preset: String) -> void:
	var mesh: ArrayMesh = (node.get_child(0) as MeshInstance3D).mesh
	var good := 0
	var total := 0
	for s in mesh.get_surface_count():
		var arr := mesh.surface_get_arrays(s)
		var v: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
		var n: PackedVector3Array = arr[Mesh.ARRAY_NORMAL]
		var idx := PackedInt32Array()
		if arr[Mesh.ARRAY_INDEX] != null:
			idx = arr[Mesh.ARRAY_INDEX]
		var count := idx.size() if not idx.is_empty() else v.size()
		for t in range(0, count, 3):
			var i0 := idx[t] if not idx.is_empty() else t
			var i1 := idx[t + 1] if not idx.is_empty() else t + 1
			var i2 := idx[t + 2] if not idx.is_empty() else t + 2
			var face := (v[i2] - v[i0]).cross(v[i1] - v[i0])
			if face.length_squared() < 1e-12:
				continue
			total += 1
			if face.dot(n[i0] + n[i1] + n[i2]) > 0.0:
				good += 1
	check(total > 0 and good >= total * 0.99, "%s: %d of %d faces wound against their normals" % [preset, total - good, total])
	node.free()


func _finite(node: Node3D) -> bool:
	var mesh: ArrayMesh = (node.get_child(0) as MeshInstance3D).mesh
	for s in mesh.get_surface_count():
		for v in mesh.surface_get_arrays(s)[Mesh.ARRAY_VERTEX]:
			if not v.is_finite():
				return false
	return true


func _vertex_hash(node: Node3D) -> int:
	var mesh: ArrayMesh = (node.get_child(0) as MeshInstance3D).mesh
	var hsh := 0
	for s in mesh.get_surface_count():
		hsh = hash([hsh, mesh.surface_get_arrays(s)[Mesh.ARRAY_VERTEX]])
	node.free()
	return hsh


func _post_params() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for preset in PostBuildingGenerator.PRESETS:
		out.append(PostBuildingGenerator.params_for(preset, {"seed": 3}))
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	for i in 24:
		out.append({"seed": i, "length": rng.randf_range(3.0, 30.0), "width": rng.randf_range(2.5, 10.0),
			"post_spacing": rng.randf_range(1.5, 3.5), "max_timber_length": rng.randf_range(3.0, 10.0),
			"fill": ["planks", "wattle"][i % 2], "base": ["sill", "earthfast"][(i / 2) % 2],
			"door_wall": "gable" if i % 3 == 0 else "long", "door_offset": rng.randf_range(-0.5, 0.5),
			"door_width": rng.randf_range(0.6, 3.5), "roof_type": GableRoof.TYPES[i % 3],
			"inner_posts": ["auto", "yes", "no"][i % 3]})
	return out


func _test_post_generator() -> void:
	for p in _post_params():
		var q: Dictionary = PostBuildingGenerator.validate(p).params
		var node := PostBuildingGenerator.build(p)
		var longest: float = node.get_meta("longest_timber")
		check(longest <= float(q.max_timber_length) + 1e-3,
			"post: timber %.2f > max %.2f (seed %d)" % [longest, q.max_timber_length, p.seed])
		check(_finite(node), "post: non-finite vertices (seed %d)" % p.seed)
		# No post may stand in the door opening.
		var gable: bool = q.door_wall == "gable"
		var door: Vector3 = node.get_meta("door_position")
		var size: Vector2 = node.get_meta("wall_size")
		var centre := door.z if gable else door.x
		var half := float(q.door_width) * 0.5 - 0.01
		var wall := size.x * 0.5 if gable else size.y * 0.5
		for foot: Vector3 in node.get_meta("posts"):
			var along := foot.z if gable else foot.x
			var across := foot.x if gable else foot.z
			if absf(across - wall) < 0.05:
				check(absf(along - centre) >= half + float(q.post_size) * 0.5 - 0.02,
					"post: post at %.2f inside the door opening %.2f±%.2f (seed %d)" % [along, centre, half, p.seed])
		node.free()
	var bad := {"length": INF, "width": -3.0, "fill": "glass", "base": 3, "post_spacing": NAN, "roof_type": "slate"}
	var v: Dictionary = PostBuildingGenerator.validate(bad)
	check(v.warnings.size() >= 6, "post: expected warnings for every bad value, got %s" % [v.warnings])
	var node := PostBuildingGenerator.build(bad)
	check(_finite(node), "post: invalid params gave non-finite vertices")
	node.free()
	var p := PostBuildingGenerator.params_for("langhus", {"seed": 42})
	var a := _vertex_hash(PostBuildingGenerator.build(p))
	check(a == _vertex_hash(PostBuildingGenerator.build(p)), "post: same seed gave different meshes")
	var earthfast: Dictionary = PostBuildingGenerator.validate({"base": "earthfast", "foundation": "drystone"}).params
	check(earthfast.foundation == "none", "post: earthfast posts must not get a foundation")


## Sloping ground: the site check, foundation feet down to the ground, no wood below it.
func _test_foundation_terrain() -> void:
	var slope := func(x: float, z: float) -> float: return 0.08 * z + 0.03 * x
	var p := LogBuildingGenerator.params_for("stue", {"seed": 9})
	var q: Dictionary = LogBuildingGenerator.validate(p).params
	var site := BuildingSite.evaluate(slope, q.length, q.width)
	check(site.ok, "site: gentle slope rejected (%s)" % site.reason)
	var under_limit := tan(deg_to_rad(29.0))
	var accepted := BuildingSite.evaluate(func(x: float, _z: float) -> float: return under_limit * x, q.length, q.width)
	check(accepted.ok, "site: 29° rejected (%s)" % accepted.reason)
	var measured: float = accepted.slope_deg
	check(measured < 30.0, "site: 29° measured %.1f°" % measured)
	var over_limit := tan(deg_to_rad(31.0))
	var steep := BuildingSite.evaluate(func(x: float, _z: float) -> float: return over_limit * x, q.length, q.width)
	check(not steep.ok, "site: 31° accepted")
	var mound := func(x: float, z: float) -> float: return 0.15 * (2.0 - absf(x))
	var peaked := BuildingSite.evaluate(mound, 4.0, 4.0)
	check(peaked.ok, "site: gentle interior mound rejected (%s)" % peaked.reason)
	check(peaked.origin_y > 0.25, "site: floor ignored the interior mound (%.2f)" % peaked.origin_y)
	var beach := tan(deg_to_rad(40.0))
	var naust := BuildingSite.evaluate(func(x: float, _z: float) -> float: return 8.0 + beach * x, 8.0, 4.0, BuildingSite.NAUST_MAX_SLOPE_DEG)
	check(naust.ok, "site: naust refused a 40° beach (%s)" % naust.reason)
	var house_on_beach := BuildingSite.evaluate(func(x: float, _z: float) -> float: return 8.0 + beach * x, 8.0, 4.0)
	check(not house_on_beach.ok, "site: a house was allowed on a 40° beach")
	var bad := BuildingSite.evaluate(func(_x: float, _z: float) -> float: return NAN, 5.0, 4.0)
	check(not bad.ok, "site: NaN ground accepted")
	var rise := tan(deg_to_rad(20.0))
	var plan: Array = [{"function": "langhus", "tile": Vector2i.ZERO, "workplace": "sailmaker",
		"overrides": {"length": 14.0}}]
	var placed := SettlementGenerator.layout_tiles(3, plan, func(x: float, _z: float) -> float: return 12.0 + rise * x,
		-50.0, Vector2.ZERO, 32.0)
	check(placed[0].ok, "layout: longhouse refused a 20° yard (%s)" % placed[0].reason)
	var too_steep := SettlementGenerator.layout_tiles(3, plan, func(x: float, _z: float) -> float: return 12.0 + over_limit * x,
		-50.0, Vector2.ZERO, 32.0)
	check(not too_steep[0].ok, "layout: longhouse accepted a 31° yard")
	var ground := BuildingSite.relative(slope, site.origin_y)
	for foundation in ["drystone", "pads"]:
		p.foundation = foundation
		var node := LogBuildingGenerator.build(p, ground)
		var mesh: ArrayMesh = (node.get_child(0) as MeshInstance3D).mesh
		var base: float = node.get_meta("floor_height")
		var floating := 0
		var buried_wood := 0
		for s in mesh.get_surface_count():
			var verts: PackedVector3Array = mesh.surface_get_arrays(s)[Mesh.ARRAY_VERTEX]
			if s == 0:
				for v in verts:
					if v.y < float(ground.call(v.x, v.z)) - 0.02:
						buried_wood += 1
		# Foundation feet: in the stone/dry-stone surfaces, every vertex below the floor line must be
		# at or under the ground where it stands (nothing hangs in the air).
		var inner := Vector2(float(q.length), float(q.width)) * 0.5 - Vector2.ONE * (float(q.foundation_width) * 0.5 - 0.01)
		for s in range(2, mesh.get_surface_count()):
			for v in mesh.surface_get_arrays(s)[Mesh.ARRAY_VERTEX]:
				if absf(v.x) < inner.x and absf(v.z) < inner.y:
					continue   # earth floor inside the ring wall
				if v.y < base - 0.1 and v.y > float(ground.call(v.x, v.z)) + 0.01:
					floating += 1
		check(buried_wood == 0, "%s: %d wood vertices below the ground" % [foundation, buried_wood])
		check(floating == 0, "%s: %d foundation vertices above the ground" % [foundation, floating])
		node.free()


## A founded yard is not pinned to one height. The finished mesh keeps the heightmap's slope.
func _test_yard_mesh_keeps_slope() -> void:
	var grid := WorldGrid.new()
	grid.set_grid_size(8)
	grid.world_seed = 7
	for x in grid.grid_size:
		for y in grid.grid_size:
			grid.heightmap[x][y] = 30.0 + float(x) * 16.0
			grid.terrain[x][y] = Tiles.Meadow.Id
	grid.settlement_tiles.append(Vector2i(3, 3))
	var field := TerrainHeightField.new(grid)
	var builder := TerrainMeshBuilder.new(grid, field)
	builder.build_terrain()
	var left := Vector2(2.7 * grid.TILE_SIZE, 3.5 * grid.TILE_SIZE)
	var right := Vector2(4.3 * grid.TILE_SIZE, 3.5 * grid.TILE_SIZE)
	var low: float = builder.surface_height_at(left.x, left.y)
	var high: float = builder.surface_height_at(right.x, right.y)
	check(high - low > 8.0, "yard mesh was flattened (rise %.2f m over 51 m)" % (high - low))
	grid.free()


func _test_facade() -> void:
	var a := BuildingGenerator.params("langhus", 11)
	var b := BuildingGenerator.params("langhus", 11)
	check(a == b, "facade: same seed, different params")
	var lengths := {}
	for s in 8:
		lengths[snappedf(float(BuildingGenerator.params("stue", s).params.length), 0.01)] = true
	check(lengths.size() > 4, "facade: seeds give too little variation")
	var o := BuildingGenerator.params("stue", 11, {"method": "post", "length": 9.5, "roof_type": "thatch"})
	check(o.method == "post" and o.params.length == 9.5 and o.params.roof_type == "thatch", "facade: overrides must win")
	var same_dims := BuildingGenerator.params("stue", 11, {"method": "laft"})
	var other := BuildingGenerator.params("stue", 11, {"method": "post"})
	check(same_dims.params.length == other.params.length, "facade: method change altered the dimensions")
	for function in BuildingGenerator.FUNCTIONS:
		for method in BuildingGenerator.METHODS:
			var node := BuildingGenerator.build(function, 3, {"method": method})
			check(node.get_meta("function") == function and node.has_meta("door_position"), "facade: %s/%s" % [function, method])
			node.free()


func _test_settlement() -> void:
	var ground := func(x: float, z: float) -> float:
		return 2.4 + sin(x * 0.09) * cos(z * 0.07) * 0.4 - maxf(0.0, x - 15.0) * 0.075
	var a := SettlementGenerator.layout(5, 7, ground, 0.0)
	var b := SettlementGenerator.layout(5, 7, ground, 0.0)
	check(str(a) == str(b), "settlement: not deterministic")
	var ok := a.filter(func(e: Dictionary) -> bool: return e.ok)
	check(ok.size() >= 5, "settlement: only %d of 7 placed" % ok.size())
	check(ok.any(func(e: Dictionary) -> bool: return e.function == "naust"), "settlement: no naust by the sea")
	for i in ok.size():
		for k in range(i + 1, ok.size()):
			var ra := SettlementGenerator._rect(Vector2(ok[i].position.x, ok[i].position.z), ok[i].yaw, ok[i].size)
			var rb := SettlementGenerator._rect(Vector2(ok[k].position.x, ok[k].position.z), ok[k].yaw, ok[k].size)
			check(not SettlementGenerator._overlap(ra, rb), "settlement: %d and %d overlap" % [ok[i].id, ok[k].id])
	for e: Dictionary in ok:
		if e.function == "naust":
			continue
		# Door (local +Z) points towards the yard centre
		var door_dir := Vector2(sin(e.yaw), cos(e.yaw))
		var to_yard := -Vector2(e.position.x, e.position.z).normalized()
		check(door_dir.dot(to_yard) > 0.9, "settlement: %s door not facing the yard" % e.function)
	var grown := SettlementGenerator.layout(5, 9, ground, 0.0, Vector2.ZERO, a)
	check(str(grown.slice(0, 7)) == str(a), "settlement: growing moved existing buildings")
	var water_world := SettlementGenerator.layout(5, 4, func(_x: float, _z: float) -> float: return -1.0, 0.0)
	check(water_world.all(func(e: Dictionary) -> bool: return not e.ok), "settlement: placed buildings in the sea")
	var bounded := SettlementGenerator.layout(5, 7, ground, 0.0, Vector2(4.0, -3.0), [], 26.0)
	check(bounded.any(func(e: Dictionary) -> bool: return e.ok), "settlement: nothing placed within max_radius")
	for e: Dictionary in bounded:
		if not e.ok:
			continue
		for corner in SettlementGenerator._rect(Vector2(e.position.x, e.position.z), e.yaw, e.size):
			check(corner.distance_to(Vector2(4.0, -3.0)) <= 26.0 + 1e-3, "settlement: %s outside max_radius" % e.function)
