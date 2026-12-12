extends "res://tests/test_suite.gd"
## Billboard MultiMeshes are bucketed into spatial cells so visibility_range is local (#193).


func _run_tests() -> void:
	_test_cell_helpers()
	_test_batches_are_spatial()
	_test_lod_band_unchanged()


func _test_cell_helpers() -> void:
	var cell := TerrainDetails.billboard_cell_key(10.0, 10.0, 128.0)
	check_eq(cell, Vector2i(0, 0), "origin cell")
	check_eq(TerrainDetails.billboard_cell_key(128.0, 0.0, 128.0), Vector2i(1, 0), "next cell on +X")
	check_eq(TerrainDetails.billboard_cell_key(-1.0, -1.0, 128.0), Vector2i(-1, -1), "negative cell")
	var center := TerrainDetails.billboard_cell_center(Vector2i(2, 3), 128.0)
	check(is_equal_approx(center.x, 320.0) and is_equal_approx(center.z, 448.0), "cell centre midpoints")
	check(TerrainDetails.BILLBOARD_CELL_SIZE_M <= TerrainDetails.TREE_LOD_FADE_M * 1.5,
		"cell size stays near the fade band so trees in a batch share distance")


func _test_batches_are_spatial() -> void:
	var details := TerrainDetails.new()
	var near := {"pos": Vector3(40, 2, 40), "scale": 1.0, "rotation_y": 0.0, "scene_name": "CommonTree_1.fbx"}
	var far := {"pos": Vector3(800, 2, 800), "scale": 1.0, "rotation_y": 0.0, "scene_name": "CommonTree_1.fbx"}
	var nodes: Array = details._create_distant_billboard_multimeshes([near, far], [], Vector3.ZERO, 5000.0)
	check(nodes.size() >= 2, "spread-out trees of one variant become separate billboard batches")
	var origins: Array[Vector3] = []
	for n in nodes:
		check(n is MultiMeshInstance3D, "billboard batch is a MultiMeshInstance3D")
		var mmi := n as MultiMeshInstance3D
		check(mmi.visibility_range_begin > 0.0, "batch has a begin distance")
		origins.append(mmi.position)
	check(origins[0].distance_to(origins[1]) > 100.0, "batch nodes sit near their own trees")
	# Same cell → one batch.
	var a := {"pos": Vector3(10, 1, 10), "scale": 1.0, "rotation_y": 0.0, "scene_name": "Pine_1.fbx"}
	var b := {"pos": Vector3(20, 1, 20), "scale": 1.0, "rotation_y": 0.0, "scene_name": "Pine_1.fbx"}
	var same: Array = details._create_distant_billboard_multimeshes([a, b], [], Vector3.ZERO, 5000.0)
	check_eq(same.size(), 1, "trees in one cell share a batch")
	check_eq((same[0] as MultiMeshInstance3D).multimesh.instance_count, 2, "shared batch holds both trees")
	for n in nodes:
		(n as Node).free()
	for n in same:
		(n as Node).free()
	details.free()


func _test_lod_band_unchanged() -> void:
	check(TerrainDetails.BILLBOARD_LOD_BEGIN < TerrainDetails.BILLBOARD_START_DISTANCE, "crossfade band still overlaps")
	check(is_equal_approx(
		TerrainDetails.BILLBOARD_START_DISTANCE - TerrainDetails.BILLBOARD_LOD_BEGIN,
		TerrainDetails.TREE_LOD_FADE_M), "fade width unchanged")
