extends "res://tests/test_suite.gd"
## Run: godot --headless --path prototype res://tests/test_runner.tscn -- res://tests/test_ship_age.gd


func _run_tests() -> void:
	var unit := ShipUnit.new(1, "Test", 2)
	unit.built_tick = 5
	check(unit.age_years(5) == 0.0, "New ship age")
	check(unit.age_years(5 + 10 * TurnClock.TICKS_PER_YEAR) == 10.0, "Simulation age")
	var loaded := ShipUnit.from_dict(unit.to_dict())
	check(loaded.built_tick == 5, "Construction date persisted")
	check(ShipUnit.from_dict({}).built_tick == -1, "Legacy age sentinel")
	var last := Color.WHITE
	for age in range(40):
		var tint := ShipAppearance.age_tint(float(age))
		check(tint.r <= last.r and tint.g <= last.g and tint.b <= last.b, "Monotonic tint")
		last = tint
	var mesh := ArrayMesh.new()
	var primitive := BoxMesh.new()
	var base := StandardMaterial3D.new()
	base.albedo_color = Color(0.8, 0.6, 0.4)
	for i in range(5):
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, primitive.get_mesh_arrays())
		mesh.surface_set_material(i, base)
	var ship := Node3D.new()
	var hull := Node3D.new()
	hull.name = "Hull"
	ship.add_child(hull)
	var unified := MeshInstance3D.new()
	unified.name = "UnifiedHull"
	unified.mesh = mesh
	hull.add_child(unified)
	var paint := StandardMaterial3D.new()
	unified.set_surface_override_material(2, paint)
	ship.set_meta("color_overrides", {"top_strake": 1})
	ShipAppearance.apply_hull_age(ship, 10.0)
	var aged := unified.get_surface_override_material(1) as StandardMaterial3D
	check(aged != null and aged != base, "Private material")
	check(base.albedo_color == Color(0.8, 0.6, 0.4), "Base material untouched")
	check(unified.get_surface_override_material(2) == paint, "Paint preserved")
	check(unified.get_surface_override_material(3) == null, "Deck preserved")
	ShipAppearance.apply_hull_age(ship, 20.0)
	check(aged.albedo_color.r < base.albedo_color.r * ShipAppearance.age_tint(10.0).r, "Hull darkens")
	ship.free()
