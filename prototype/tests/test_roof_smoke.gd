extends "res://tests/test_suite.gd"
## Run: godot --headless --path prototype res://tests/test_runner.tscn -- res://tests/test_roof_smoke.gd


func _run_tests() -> void:
	var still := RoofSmoke.build_mesh(Vector3.ZERO)
	var windy := RoofSmoke.build_mesh(Vector3.LEFT)
	check(still.get_surface_count() == 1, "One mesh surface")
	check_eq(still.surface_get_array_len(0), 3 * RoofSmoke.SEGMENTS * 6, "Bounded vertex count")
	var bounds := windy.get_aabb()
	check(absf(bounds.size.y - RoofSmoke.HEIGHT) < 0.01, "Plume rises to expected height")
	check(bounds.position.x < still.get_aabb().position.x - 2.0, "Wind bends plume downwind")
	check(still.get_aabb().size.x >= 8.0 and RoofSmoke.HEIGHT >= 20.0, "Plume wide enough to read from the map camera")
	var plume := RoofSmoke.create(42, Vector3.LEFT)
	check(plume.material_override is ShaderMaterial, "Shader attached")
	plume.free()
