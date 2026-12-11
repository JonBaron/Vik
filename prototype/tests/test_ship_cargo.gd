extends "res://tests/test_suite.gd"
## Issue #54: cargo shows as barrels on deck, one per cargo hold (10 units), at most one per rom.
## Run: godot --headless --path prototype res://tests/test_runner.tscn -- res://tests/test_ship_cargo.gd

const TEST_SCENE := preload("res://dev_tools/ship_test.tscn")


func _run_tests() -> void:
	_test_holds()
	for rom in range(1, 11):
		_test_barrels(rom)
	_test_scene_full_load()


func _test_holds() -> void:
	var unit := ShipUnit.new(1, "L", 3)
	check_eq(unit.cargo_capacity, 3 * ShipUnit.CARGO_PER_HOLD, "capacity is one hold per rom")
	check_eq(unit.cargo_holds(), 0, "empty ship has no barrels")
	unit.add_cargo("timber", 1)
	check_eq(unit.cargo_holds(), 1, "a started hold shows a barrel")
	unit.add_cargo("fish", 9)
	check_eq(unit.cargo_holds(), 1, "10 units fill one hold")
	unit.add_cargo("fish", 11)
	check_eq(unit.cargo_holds(), 3, "21 units use three holds")
	unit.cargo["fish"] = 500
	check_eq(unit.cargo_holds(), 3, "never more barrels than rom")


func _test_barrels(rom: int) -> void:
	var ship := ShipGenerator.create_ship_from_rom(rom, false, true, true)
	var cargo := ship.get_node("Cargo")
	check_eq(cargo.get_child_count(), rom, "rom %d: a barrel spot per rom" % rom)
	var outline: PackedVector2Array = ship.get_node("Hull").get_child(0).get_meta("deck_outline")
	var height := ShipCargoPlacer.barrel_height(ship)
	check(height > 0.7 and height < 1.05, "rom %d: barrel about half crew height (%.2f)" % [rom, height])
	var r := ShipCargoPlacer.BARREL_RADIUS
	var crew: Array[Node3D] = []
	var deck_y := 0.0
	for c in ship.get_node("Crew").get_children():
		if c.has_meta("height"):
			crew.append(c)
			deck_y = (c as Node3D).position.y
	var spots: Array[Vector2] = []
	for b in cargo.get_children():
		var p := (b as Node3D).position
		var at := Vector2(p.x, p.z)
		check(not (b as Node3D).visible, "rom %d: barrels hidden until loaded" % rom)
		check(absf(p.z) < 0.001, "rom %d: %s in a row along the centre line" % [rom, b.name])
		check(absf(p.y - height * 0.5 - deck_y) < 0.001, "rom %d: %s stands on the deck" % [rom, b.name])
		check(absf(p.z) + r <= ShipCargoPlacer.half_width_at(outline, p.x), "rom %d: %s inside the deck" % [rom, b.name])
		check(at.length() >= r + ShipCargoPlacer.MAST_CLEARANCE - 0.001, "rom %d: %s clear of the mast" % [rom, b.name])
		for c in crew:
			check(at.distance_to(Vector2(c.position.x, c.position.z)) >= r + ShipCargoPlacer.CREW_CLEARANCE - 0.001,
				"rom %d: %s clear of %s" % [rom, b.name, c.name])
		for s in spots:
			check(at.distance_to(s) >= 2.0 * r, "rom %d: barrels do not overlap" % rom)
		spots.append(at)
	ShipCargoPlacer.show_cargo(ship, mini(2, rom))
	var shown := 0
	for b in cargo.get_children():
		shown += 1 if (b as Node3D).visible else 0
	check_eq(shown, mini(2, rom), "rom %d: shows one barrel per hold in use" % rom)
	ship.free()


func _test_scene_full_load() -> void:
	for rom in [1, 4, 10]:
		var scene := TEST_SCENE.instantiate()
		scene.current_rom = rom
		add_child(scene)
		var shown := 0
		for b in scene.ship_final.get_node("Cargo").get_children():
			shown += 1 if (b as Node3D).visible else 0
		check_eq(shown, rom, "%d rom: test scene shows a full load" % rom)
		scene.free()
