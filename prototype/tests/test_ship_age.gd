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
	# Issue #59: every new ship starts with the lightest wood and darkens with age.
	check_eq(ShipLook.create_new().wood_type, 0, "New ships are built with the lightest wood")
	for home in [-1, 0]:
		check_eq(GameState._new_ship_look(home, {}).wood_type, ShipLook.NEW_WOOD_TYPE, "Game builds light ships (home %d)" % home)
	check(not "preferred_wood_type" in Player.new("p").to_dict(), "No per-player wood preference")
	check_eq(Player.from_session_dict({"id": "old", "preferred_wood_type": 6}).id, "old", "Old saves with a wood preference load")
	check(ShipAppearance.age_tint(25.0).r < 0.4, "25 years darkens the hull to tar brown")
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
	var deck := unified.get_surface_override_material(3) as StandardMaterial3D
	check(deck != null and deck.albedo_color.r < base.albedo_color.r, "Deck weathers with the hull")
	ShipAppearance.apply_hull_age(ship, 20.0)
	check(aged.albedo_color.r < base.albedo_color.r * ShipAppearance.age_tint(10.0).r, "Hull darkens")
	ship.free()
