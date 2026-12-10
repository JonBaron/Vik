extends SceneTree
## Run after project import: godot --headless --path prototype --script res://dev_tools/roof_smoke_test.gd
var failures := 0

func _initialize() -> void:
	var still := RoofSmoke.build_mesh(Vector3.ZERO)
	var windy := RoofSmoke.build_mesh(Vector3.LEFT)
	_check(still.get_surface_count() == 1, "One mesh surface")
	_check(still.surface_get_array_len(0) == 3 * RoofSmoke.SEGMENTS * 6, "Bounded vertex count")
	var bounds := windy.get_aabb()
	_check(absf(bounds.size.y - RoofSmoke.HEIGHT) < 0.01, "Plume rises to expected height")
	_check(bounds.position.x < still.get_aabb().position.x - 2.0, "Wind bends plume downwind")
	var plume := RoofSmoke.create(42, Vector3.LEFT)
	_check(plume.material_override is ShaderMaterial, "Shader attached")
	plume.free()
	print("Roof smoke test: %d failures" % failures)
	quit(1 if failures else 0)

func _check(ok: bool, message: String) -> void:
	if not ok:
		failures += 1
		push_error(message)
