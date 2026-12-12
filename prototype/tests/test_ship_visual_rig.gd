extends "res://tests/test_suite.gd"
## #136: 3D mast follows has_rig; naust preview matches; cargo barrels refresh without a move.


func _run_tests() -> void:
	_test_generator_mast()
	await _test_naust_preview_mast()
	await _test_cargo_sync_without_move()


func _test_generator_mast() -> void:
	var rowboat := ShipGenerator.create_ship_from_rom(2, false, false)
	check(rowboat.find_child("MastAndRigging", true, false) == null, "2-rom without mast has no MastAndRigging")
	rowboat.free()
	var sailship := ShipGenerator.create_ship_from_rom(4, false, true)
	check(sailship.find_child("MastAndRigging", true, false) != null, "4-rom with mast has MastAndRigging")
	sailship.free()


func _test_naust_preview_mast() -> void:
	var naust = load("res://game_rendering/ui/naust/naust.tscn").instantiate()
	add_child(naust)
	await get_tree().process_frame
	naust._selected_rom = 2
	naust._rebuild_preview_ship()
	check(naust._preview_ship != null, "naust builds a preview")
	if naust._preview_ship:
		check(naust._preview_ship.find_child("MastAndRigging", true, false) == null, "naust 2-rom preview has no mast")
		naust._selected_rom = 4
		naust._rebuild_preview_ship()
		check(naust._preview_ship.find_child("MastAndRigging", true, false) != null, "naust 4-rom preview has a mast")
	naust.free()


func _test_cargo_sync_without_move() -> void:
	# Relative fill on a 4-rom deck (enough barrel slots to see change).
	var ship := ShipGenerator.create_ship_from_rom(4, false, true)
	ShipCargoPlacer.show_cargo(ship, 0)
	check_eq(_visible_barrels(ship), 0, "empty hold shows no barrels")
	ShipCargoPlacer.show_cargo(ship, 2)
	check_eq(_visible_barrels(ship), 2, "half-full shows two barrels")
	ShipCargoPlacer.show_cargo(ship, 4)
	check_eq(_visible_barrels(ship), 4, "full hold shows all barrels")
	ship.free()

	GameSession.pending_action = "ai_only_game"
	var world: Node = load("res://game_rendering/world/world.tscn").instantiate()
	add_child(world)
	for _i in 40:
		await get_tree().process_frame
	var presenter = world.get("_ship_presenter")
	check(presenter != null, "world has a ship presenter")
	presenter.flush()
	var unit: ShipUnit = null
	for s in GameState.ships:
		unit = s
		break
	check(unit != null, "starter ship exists")
	var node: Node3D = presenter.get_node_for_unit(unit)
	check(node != null, "starter ship has a node")
	check(node.find_child("MastAndRigging", true, false) == null, "starter færing has no mast")
	unit.cargo.clear()
	presenter.sync_all_cargo()
	check_eq(_visible_barrels(node), 0, "cleared cargo hides barrels without a move")
	unit.add_cargo(ResourceConstants.Id.FISH, unit.cargo_capacity)
	presenter.sync_all_cargo()
	check_eq(_visible_barrels(node), unit.cargo_holds(), "full cargo refreshes barrels without a move")
	world.queue_free()
	await get_tree().process_frame


func _visible_barrels(ship: Node3D) -> int:
	var cargo := ship.get_node_or_null("Cargo")
	if cargo == null:
		return 0
	var n := 0
	for c in cargo.get_children():
		if c.visible:
			n += 1
	return n
