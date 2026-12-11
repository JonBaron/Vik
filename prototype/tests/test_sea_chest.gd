extends "res://tests/test_suite.gd"
## Seated figures sit on their own chest ("Seat"), from the soles to the seat, and crew stand on the deck.
## Run: godot --headless --path prototype res://tests/test_runner.tscn -- res://tests/test_sea_chest.gd


func _run_tests() -> void:
	_test_seat()
	_test_crew_on_deck()


func _test_seat() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	for kind in ["man", "crew", "woman", "child"]:
		var person := HumanGenerator.random_person(rng, kind, "sit")
		add_child(person)
		var seat := person.get_node("Seat") as MeshInstance3D
		var box := seat.mesh as BoxMesh
		var h: float = person.get_meta("seat_height")
		check(seat.visible, "%s: seat shown when sitting" % kind)
		check(absf(seat.position.y - box.size.y * 0.5) < 0.001, "%s: seat stands on the floor" % kind)
		check(absf(box.size.y - h) < 0.001, "%s: seat reaches the seat height" % kind)
		check(box.size.z <= 0.35, "%s: seat narrow enough to stay inside the hull" % kind)
		var sk := person.get_node("Skeleton") as Skeleton3D
		sk.force_update_all_bone_transforms()
		var ankle_y := (sk.transform * sk.get_bone_global_pose(sk.find_bone("Foot.L")).origin).y
		var stand_ankle := float(HumanSkeletonBuilder.compute(HumanBodyParams.new())["ankle_y"])
		check(ankle_y > 0.0 and ankle_y < stand_ankle * 3.0, "%s: soles on the floor when sitting (ankle %.3f)" % [kind, ankle_y])
		HumanPoses.apply(person, "stand")
		check(not seat.visible, "%s: no seat when standing" % kind)
		HumanPoses.apply(person, "row")
		check(seat.visible, "%s: seat shown when rowing" % kind)
		person.free()


func _test_crew_on_deck() -> void:
	for rom in [1, 3, 6]:
		var ship := ShipGenerator.create_ship_from_rom(rom, false, true, true)
		var deck_y: float = -INF
		for c in ship.get_node("Crew").get_children():
			if not c.has_meta("height"):
				continue
			if deck_y == -INF:
				deck_y = c.position.y
			check(absf(c.position.y - deck_y) < 0.001, "rom %d: %s stands on the deck" % [rom, c.name])
			if c.has_meta("rower"):
				check((c.get_node("Seat") as Node3D).visible, "rom %d: %s sits on a chest" % [rom, c.name])
		ship.free()
