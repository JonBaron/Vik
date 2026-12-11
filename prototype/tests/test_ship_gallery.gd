extends "res://tests/test_suite.gd"
## The ship generator showcase builds every mode, ships do not overlap, and a seed gives the same ships.
## Run: godot --headless --path prototype res://tests/test_runner.tscn -- res://tests/test_ship_gallery.gd

const SCENE := preload("res://dev_tools/ship_gallery.tscn")


func _run_tests() -> void:
	var scene := SCENE.instantiate()
	add_child(scene)
	var ships: Node3D = scene.get_node("Ships")

	var sizes := _ships(ships)
	check_eq(sizes.size(), scene.SIZES.size(), "one ship per size")
	var prev_edge := -INF
	var overlap := false
	for i in sizes.size():
		var ship := sizes[i]
		check_eq(int(ship.get_meta("rom")), scene.SIZES[i], "size %d in order" % i)
		var half := float(ship.get_meta("hull_extent").y) * 0.5
		overlap = overlap or ship.position.z - half < prev_edge
		prev_edge = ship.position.z + half
	check(not overlap, "ships side by side without overlap")
	var biggest := sizes[sizes.size() - 1]
	check(biggest.find_child("Oars", true, false).visible, "size ships row")
	check_eq(_barrels(biggest), scene.SIZES[scene.SIZES.size() - 1], "size ships carry a full load")
	check(biggest.get_node_or_null("OceanAudio") == null, "no ocean sound per ship")

	scene._mode = scene.Mode.RANDOM_MODE
	scene._rebuild()
	var first := _looks(ships)
	check_eq(first.size(), scene.GRID * scene.GRID, "random grid is full")
	var roms: Array = _ships(ships).map(func(s: Node3D) -> int: return s.get_meta("rom"))
	var sorted := roms.duplicate()
	sorted.sort()
	check_eq(roms, sorted, "random ships smallest first")
	check(_ships(ships).any(func(s: Node3D) -> bool: return s.find_child("Sail", true, false).visible),
		"some random ships sail")
	scene._rebuild()
	check_eq(_looks(ships), first, "same seed, same ships")
	scene._seed += 1
	scene._rebuild()
	check(_looks(ships) != first, "next seed, new ships")

	check(_ships(ships).all(func(s: Node3D) -> bool: return int(s.get_meta("wood_type")) == ShipLook.NEW_WOOD_TYPE),
		"random ships are built light, like in the game")

	scene._mode = scene.Mode.AGE_MODE
	scene._rebuild()
	var ages: Array = _ships(ships).map(func(s: Node3D) -> int: return s.get_meta("age_years"))
	check_eq(ages, Array(scene.AGES), "one ship per age")
	var hull_r: Array = _ships(ships).map(func(s: Node3D) -> float: return _hull_color(s).r)
	check(hull_r[hull_r.size() - 1] < hull_r[0] * 0.5, "old hull much darker than new")

	scene._mode = scene.Mode.WOOD_MODE
	scene._rebuild()
	var wood: Array = _ships(ships).map(func(s: Node3D) -> int: return s.get_meta("wood_type"))
	check_eq(wood, range(ShipLook.WOOD_TYPE_COUNT), "one ship per wood type")
	scene.queue_free()


func _ships(root: Node3D) -> Array[Node3D]:
	var out: Array[Node3D] = []
	for child in root.get_children():
		if not child.is_queued_for_deletion():
			out.append(child)
	return out


func _looks(root: Node3D) -> Array:
	return _ships(root).map(func(s: Node3D) -> Array: return [s.get_meta("rom"), s.get_meta("wood_seed")])


func _hull_color(ship: Node3D) -> Color:
	var hull := ship.get_node("Hull/UnifiedHull") as MeshInstance3D
	var mat := hull.get_surface_override_material(0) as StandardMaterial3D
	if mat == null:
		mat = hull.mesh.surface_get_material(0) as StandardMaterial3D
	return mat.albedo_color


func _barrels(ship: Node3D) -> int:
	var cargo := ship.get_node_or_null("Cargo")
	if cargo == null:
		return -1
	return cargo.get_children().filter(func(b: Node) -> bool: return (b as Node3D).visible).size()
