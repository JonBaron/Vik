extends "res://tests/test_suite.gd"
## VillageSpotFinder without a world scene. The same seed must place the same spots.


func _run_tests() -> void:
	var finder := VillageSpotFinder.new()
	var center := Vector3(400.0, 0.0, 800.0)
	var house := finder._house_footprint(null, center)
	check_eq(house.size, Vector2(VillageSpotFinder.HOUSE_HALF.x * 2.0, VillageSpotFinder.HOUSE_HALF.y * 2.0), "fallback footprint")
	var flat := func(_x: float, _z: float) -> float: return 8.0
	var first := _lay_out(finder, house, center, 3, 0.0, flat)
	var again := _lay_out(finder, house, center, 3, 0.0, flat)
	check_eq(_signature(first), _signature(again), "same seed, same spots")
	check(first.spots.size() > 10, "flat ground has standing spots")
	var saw_idle := false
	for i in first.spots.size():
		var spot: Vector3 = first.spots[i]
		check(is_equal_approx(spot.y, 8.0), "spot sits on the given height")
		check(not house.grow(3.0).has_point(Vector2(spot.x, spot.z)), "spot stays off the house")
		if first.ring_of[i] >= VillageSpotFinder.RINGS.size():
			saw_idle = true
	check(saw_idle, "idle rings lie outside the 3x3 tiles")
	var spot0: Vector3 = first.spots[0]
	check_eq("%.4f,%.4f,%.4f" % [spot0.x, spot0.y, spot0.z], "419.3657,8.0000,798.0588", "first spot")
	check_eq(first.spots.size(), 493, "spot count")
	var steep := func(x: float, _z: float) -> float: return 8.0 + x
	var none := finder._find_spots(house, [], 3, 0.0, steep)
	check_eq(none.spots.size(), 0, "a steep slope has no spots")
	check(finder._blocked(0.0, 0.0, [Vector3(1.0, 0.0, 0.0)], 2.0), "near a ship is blocked")
	check(not finder._blocked(0.0, 0.0, [Vector3(20.0, 0.0, 0.0)], 2.0), "a distant ship is free")
	var spots: Array[Vector3] = [Vector3(0, 0, 0), Vector3(10, 0, 0), Vector3(3, 0, 0)]
	var rings: Array[int] = [0, 0, 0]
	var v := {
		"spots": spots,
		"ring_of": rings,
		"used": {},
		"center": Vector3(0, 0, 0),
	}
	var picked := finder._take_spot(v, Vector3(9.0, 0.0, 0.0), [], 0)
	check_eq(picked, 1, "nearest free spot")
	check(v.used.has(1), "taken spot is marked used")
	var again_pick := finder._take_family_spot(v, 5, false, [])
	var spots2: Array[Vector3] = [Vector3(0, 0, 0), Vector3(10, 0, 0), Vector3(3, 0, 0)]
	var rings2: Array[int] = [0, 0, 0]
	var v2 := {
		"spots": spots2,
		"ring_of": rings2,
		"used": {1: true},
		"center": Vector3(0, 0, 0),
	}
	check_eq(finder._take_family_spot(v2, 5, false, []), again_pick, "family seed picks the same spot")
	check_eq(finder._farmstead_rects([], 0).size(), 0, "no buildings, no rects")
	check(not finder._mesh_rect(Node3D.new()).has_area(), "a node without meshes has no rect")


func _lay_out(finder: VillageSpotFinder, house: Rect2, center: Vector3, village_index: int, water: float, height_at: Callable) -> Dictionary:
	var found := finder._find_spots(house, [], village_index, water, height_at)
	finder._add_outside_spots(found, Vector2(center.x, center.z), 32.0, house, [], village_index, water, height_at)
	return found


func _signature(found: Dictionary) -> String:
	var parts: PackedStringArray = []
	for i in found.spots.size():
		var spot: Vector3 = found.spots[i]
		parts.append("%d:%.4f,%.4f,%.4f" % [found.ring_of[i], spot.x, spot.y, spot.z])
	return "|".join(parts)
