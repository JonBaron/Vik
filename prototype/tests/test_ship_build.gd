extends "res://tests/test_suite.gd"
## A ship built in steps (ShipBuild, #91) is the same ship as one built at once, its heavy part runs on a
## worker thread, and each main-thread step adds at most one crew figure.


func _run_tests() -> void:
	_test_same_ship()
	await _test_async_steps()
	_test_materials()


func _names(node: Node) -> PackedStringArray:
	var out: PackedStringArray = []
	for c in node.get_children():
		out.append(c.name)
	return out


func _figures(ship: Node3D) -> int:
	return ShipCrewPlacer.crew_stations(ship).size()


func _test_same_ship() -> void:
	var dims := ShipDesignParams.calculate_dimensions(8)
	var whole := ShipGenerator.create_ship(dims.length, dims.beam, 8, false, false, true, true, 0, Color.RED, false,
		false, false, false, -1.0, 7, 1234, 3)
	var build := ShipGenerator.build_from_rom(4, Color.RED, 7, 1234, 3)
	var stepped := build.run()
	check_eq(_names(stepped), _names(whole), "stepped ship has the same parts")
	check_eq(_names(stepped.get_node("Crew")), _names(whole.get_node("Crew")), "stepped ship has the same crew stations")
	check_eq(stepped.get_meta("wood_seed"), 1234, "wood seed kept")
	var hull := stepped.get_node("Hull/UnifiedHull") as MeshInstance3D
	check(hull.mesh.surface_get_material(1) is StandardMaterial3D, "hull has its wood")
	whole.free()
	stepped.free()


func _test_async_steps() -> void:
	var build := ShipGenerator.build_from_rom(6, Color.BLUE, 3, 99, 5)
	build.start_async()
	var frames := 0
	while not build.is_ready() and frames < 600:
		await get_tree().process_frame
		frames += 1
	check(build.is_ready(), "the worker thread finishes the wood images")
	check_eq(build.ship.get_child_count(), 0, "nothing is added to the ship off the main thread")
	var steps := 0
	var before := 0
	var most := 0
	while not build.step():
		steps += 1
		var now := _figures(build.ship)
		most = maxi(most, now - before)
		before = now
	check(steps > ShipCrewSpec.crew(6), "built in more steps than crew figures (%d)" % steps)
	check(most <= 1, "each step adds at most one crew figure")
	check_eq(_figures(build.ship), ShipCrewSpec.crew(6), "full crew in the end")
	check(not build.ship.is_inside_tree(), "the ship is built outside the scene tree")
	build.ship.free()
	var cancelled := ShipGenerator.build_from_rom(2, Color.BLUE, 3, 99, 5)
	cancelled.start_async()
	cancelled.cancel()
	check(not is_instance_valid(cancelled.ship), "a cancelled build frees its ship")


func _test_materials() -> void:
	var a := ShipWoodTextureGenerator.ship_materials(42, 2, 3.0)
	var b := ShipWoodTextureGenerator.materials_from_images(ShipWoodTextureGenerator.ship_images(42, 2, 3.0))
	for k in ["hull", "deck", "oar"]:
		check_eq((a[k] as StandardMaterial3D).albedo_texture.get_image().get_data(),
			(b[k] as StandardMaterial3D).albedo_texture.get_image().get_data(), "%s wood is the same either way" % k)
	check(a.hull.albedo_texture.get_image().has_mipmaps(), "wood textures have mipmaps")
