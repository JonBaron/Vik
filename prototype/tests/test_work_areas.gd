extends "res://tests/test_suite.gd"
## Work areas: deterministic footprint and work positions, ground contact, season, and no overlap.


func _run_tests() -> void:
	for kind in WorkArea.KINDS:
		var small := WorkArea.footprint(kind, 1)
		var large := WorkArea.footprint(kind, 2)
		check(large.x > small.x and large.y >= small.y, "%s grows in a step" % kind)
		var a := WorkArea.work_positions(kind, 11, 2)
		var b := WorkArea.work_positions(kind, 11, 2)
		check_eq(a.size(), b.size(), "%s repeats its work positions" % kind)
		for i in a.size():
			check(a[i].is_equal_approx(b[i]), "%s position %d is stable" % [kind, i])
			check(_in_front(a[i], large), "%s position is in front of the area" % kind)
		var other := WorkArea.work_positions(kind, 12, 2)
		check(not a[0].is_equal_approx(other[0]), "%s changes with the seed" % kind)

	var slope := func(x: float, z: float) -> float: return 1.5 + z * 0.2
	var bog := WorkArea.build("myrmalm", 3, 1, slope, 4)
	var spots: PackedVector3Array = bog.get_meta("work_positions")
	check(spots.size() >= 2, "the bog has room to work")
	for spot in spots:
		check(absf(spot.y - slope.call(spot.x, spot.z)) < 0.05, "a work position sits on the ground")
	check_eq(int(bog.get_meta("capacity")), 1, "capacity 1 is the small step")
	bog.free()

	var winter := WorkArea.build("aker", 4, 1, BuildingSite.flat(), 1)
	check_eq(int(winter.get_meta("crop_rows")), 4, "small field has four rows")
	check(winter.get_node_or_null("Furrows") is MeshInstance3D, "furrows are one mesh between the rows")
	var winter_h: float = winter.get_meta("crop_height")
	WorkArea.apply_phase_under(winter, 4)
	var summer_h: float = winter.get_meta("crop_height")
	check(summer_h > winter_h, "the field grows from winter stubble to summer")
	WorkArea.apply_phase_under(winter, 7)
	check(float(winter.get_meta("crop_height")) < summer_h, "harvest leaves stubble")
	check(winter.get_node_or_null("Crops") is MeshInstance3D, "the rows are one mesh")
	var crops := winter.get_node("Crops") as MeshInstance3D
	check(is_equal_approx(crops.visibility_range_end, WorkArea.LOD_DISTANCE), "crops follow the work-area LOD")
	check(winter.get_node_or_null("Furrows") != null, "furrows stay when the season changes")
	winter.free()

	var large := WorkArea.build("aker", 4, 2, BuildingSite.flat(), 4)
	check_eq(int(large.get_meta("crop_rows")), 7, "large field has more rows")
	check(large.get_meta("footprint").x > WorkArea.footprint("aker", 1).x, "large field has a bigger footprint")
	large.free()

	var slope_field := func(x: float, z: float) -> float: return 2.0 + x * 0.15 + z * 0.08
	var on_slope := WorkArea.build("aker", 9, 1, slope_field, 4)
	var heights: PackedFloat32Array = on_slope.get_meta("crop_heights")
	check(heights.size() == int(on_slope.get_meta("crop_rows")) * int(on_slope.get_meta("crop_samples")),
		"every crop sample has a ground height")
	var again_slope := WorkArea.build("aker", 9, 1, slope_field, 4)
	var heights_b: PackedFloat32Array = again_slope.get_meta("crop_heights")
	var same := heights.size() == heights_b.size()
	if same:
		for i in heights.size():
			if not is_equal_approx(heights[i], heights_b[i]):
				same = false
				break
	check(same, "the same seed and ground repeat the crop sampling")
	var min_h := heights[0]
	var max_h := heights[0]
	for h in heights:
		min_h = minf(min_h, h)
		max_h = maxf(max_h, h)
	check(max_h - min_h > 0.2, "crop rows follow the slope")
	on_slope.free()
	again_slope.free()

	var fold := WorkArea.build("sauekve", 8, 2, BuildingSite.flat(), 4)
	check(fold.get_node_or_null("Fjos") != null, "the fold reuses a barn")
	check(fold.get_node_or_null("Gjerde") is MeshInstance3D, "the fence is one mesh")
	var sheep := 0
	for child in fold.get_children():
		if str(child.name).begins_with("Sau_"):
			sheep += 1
	check_eq(sheep, 6, "the large fold has more sheep")
	var fold_spots: PackedVector3Array = fold.get_meta("work_positions")
	check(_in_front(fold_spots[0], fold.get_meta("footprint")), "fold work is in front of the pen")
	check_eq(fold.get_meta("wall_size"), fold.get_meta("footprint"), "the fold occupies its footprint")
	fold.free()

	var cut := WorkArea.build("hogst", 6, 1, BuildingSite.flat(), 4)
	check(cut.get_child_count() > 3, "the logging site has trees, stumps and a stack")
	check_eq(int(cut.get_meta("capacity")), 1, "small logging site")
	check_eq(int(cut.get_meta("logging_trees")), 2, "small site keeps two standing trees")
	check_eq(int(cut.get_meta("logging_stumps")), 1, "small site has a stump")
	check_eq(int(cut.get_meta("logging_logs")), 2, "small site has two felled logs")
	check(cut.get_node_or_null("FeltStokk_0") != null, "felled log is named")
	check(cut.get_node_or_null("Vedstabel_0") != null, "corded stack is present")
	var again := WorkArea.build("hogst", 6, 1, BuildingSite.flat(), 4)
	var first: PackedVector3Array = cut.get_meta("work_positions")
	var second: PackedVector3Array = again.get_meta("work_positions")
	check(first[0].is_equal_approx(second[0]), "logging positions follow the seed")
	check_eq(again.get_node("FeltStokk_0").position, cut.get_node("FeltStokk_0").position,
		"felled logs stay put for the same seed")
	var big := WorkArea.build("hogst", 6, 3, BuildingSite.flat(), 4)
	check_eq(int(big.get_meta("logging_trees")), 6, "large logging site grows more trees")
	check(big.get_meta("footprint").x > cut.get_meta("footprint").x, "large logging site is wider")
	cut.free()
	again.free()
	big.free()

	var naust := BuildingGenerator.build("naust", 5, {"length": 10.0, "width": 5.4, "door_wall": "gable"})
	WorkArea.attach_boatyard(naust, 5)
	var yard: PackedVector3Array = naust.get_meta("work_positions")
	var walls: Vector2 = naust.get_meta("wall_size")
	check(yard.size() >= 2, "the boatwright has a place to work")
	for spot in yard:
		check(spot.x < -walls.x * 0.5, "the boatwright works inland of the naust wall")
	var naust_b := BuildingGenerator.build("naust", 5, {"length": 10.0, "width": 5.4, "door_wall": "gable"})
	WorkArea.attach_boatyard(naust_b, 5)
	var yard_b: PackedVector3Array = naust_b.get_meta("work_positions")
	check(yard[0].is_equal_approx(yard_b[0]), "the boatyard repeats")
	naust.free()
	naust_b.free()

	var ground := func(x: float, _z: float) -> float: return 2.0 + x * 0.02
	var plan: Array = SettlementWorkView.building_plan(1)
	var entries: Array = SettlementGenerator.layout_tiles(3, plan, ground, -10.0, Vector2.ZERO, 32.0, SettlementWorkView.RING_TILES[1])
	check_eq(entries.size(), 9, "every workplace is laid out")
	var placed: Array = []
	for e in entries:
		check(e.ok, "%s fits its tile (%s)" % [e.function, e.reason])
		if not e.ok:
			continue
		var rect := SettlementGenerator._rect(Vector2(e.position.x, e.position.z), e.yaw, e.size)
		for other in placed:
			var orect := SettlementGenerator._rect(Vector2(other.position.x, other.position.z), other.yaw, other.size)
			check(not SettlementGenerator._overlap(rect, orect), "%s does not cover %s" % [e.function, other.function])
		placed.append(e)


func _in_front(point: Vector3, size: Vector2) -> bool:
	return absf(point.x) <= size.x * 0.5 and point.z > size.y * 0.5 and point.z < size.y * 0.5 + 1.2
