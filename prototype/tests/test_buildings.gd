extends SceneTree
## Headless building generator tests:
##   godot --headless --path prototype -s res://tests/test_buildings.gd
## Prints "BUILDINGTEST ok N" or one "BUILDINGTEST FAIL ..." line per failure; exit code 1 on failure.

var failures: Array[String] = []
var checks := 0


func _initialize() -> void:
	_test_log_length()
	_test_doors()
	_test_invalid_params()
	_test_determinism()
	_test_winding()
	for f in failures:
		print("BUILDINGTEST FAIL ", f)
	if failures.is_empty():
		print("BUILDINGTEST ok ", checks)
	quit(1 if not failures.is_empty() else 0)


func _check(ok: bool, what: String) -> void:
	checks += 1
	if not ok:
		failures.append(what)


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
		_check(limit <= maxlog + 1e-3, "longest log %.2f > max %.2f (seed %d)" % [limit, maxlog, p.seed])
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
		_check(hit == 0, "%d log samples in the %s door opening (seed %d)" % [hit, q.door_wall, p.seed])
		node.free()


func _test_invalid_params() -> void:
	var bad := {"length": NAN, "width": 99.0, "log_diameter": -1.0, "roof_type": "glass",
		"door_wall": "roof", "wall_height": INF, "purlins_per_side": 40, "seed": "x", "log_color": 5}
	var v: Dictionary = LogBuildingGenerator.validate(bad)
	_check(v.warnings.size() >= 8, "expected warnings for every bad value, got %s" % [v.warnings])
	var node := LogBuildingGenerator.build(bad)
	_check(not (node.get_meta("warnings") as Array).is_empty(), "build() keeps warnings")
	_check(_finite(node), "invalid params gave non-finite vertices")
	node.free()


func _test_determinism() -> void:
	var p := LogBuildingGenerator.params_for("langhus", {"seed": 42})
	var a := _vertex_hash(LogBuildingGenerator.build(p))
	var b := _vertex_hash(LogBuildingGenerator.build(p))
	_check(a == b, "same seed gave different meshes")
	p.seed = 43
	_check(a != _vertex_hash(LogBuildingGenerator.build(p)), "different seeds gave identical meshes")


## Godot front faces are clockwise: (c - a) x (b - a) should agree with the vertex normals.
func _test_winding() -> void:
	for preset in LogBuildingGenerator.PRESETS:
		var node := LogBuildingGenerator.build(LogBuildingGenerator.params_for(preset, {"seed": 5}))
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
		_check(total > 0 and good >= total * 0.99, "%s: %d of %d faces wound against their normals" % [preset, total - good, total])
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
