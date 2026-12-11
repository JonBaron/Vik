extends "res://tests/test_suite.gd"

func _run_tests() -> void:
	check(is_equal_approx(QuaterniusScale.ASSET_SCALE, 4.0), "NaturePack meshes are two thirds of previous size")
	check(QuaterniusBillboard.BILLBOARD_SIZE.is_equal_approx(Vector2(6.4, 12.0)), "Billboards shrink by the same factor")
	var mesh := QuaterniusBillboard.create_mesh() as QuadMesh
	check(mesh.size.is_equal_approx(QuaterniusBillboard.BILLBOARD_SIZE), "Billboard mesh uses shared dimensions")
	var ground := Vector3(12.0, 3.0, 8.0)
	for variation: float in [0.7, 1.0, 1.3]:
		var instance := QuaterniusBillboard.create_instance(ground, true, variation)
		var bottom: float = instance.position.y - mesh.size.y * variation * 0.5
		check(is_equal_approx(bottom, ground.y), "Billboard bottom remains on ground")
		check(is_equal_approx(instance.position.x, ground.x) and is_equal_approx(instance.position.z, ground.z), "Tile position unchanged")
		instance.free()
