extends "res://tests/test_suite.gd"
## #120: stock tiers drive heap rebuilds; empty stock clears the pile.


func _run_tests() -> void:
	_test_tiers()
	_test_refresh_rebuilds_on_tier_change()


func _test_tiers() -> void:
	check_eq(WorkplaceStockpiles.tier_of(0), 0, "empty")
	check_eq(WorkplaceStockpiles.tier_of(1), 1, "first piece")
	check_eq(WorkplaceStockpiles.tier_of(5), 1, "top of tier 1")
	check_eq(WorkplaceStockpiles.tier_of(6), 2, "tier 2 starts at 6")
	check_eq(WorkplaceStockpiles.tier_of(20), 2, "top of tier 2")
	check_eq(WorkplaceStockpiles.tier_of(21), 3, "tier 3")
	check_eq(WorkplaceStockpiles.tier_of(60), 3, "top of tier 3")
	check_eq(WorkplaceStockpiles.tier_of(61), 4, "tier 4")
	check_eq(WorkplaceStockpiles.pieces_for_tier(0), 0, "no meshes when empty")
	check_eq(WorkplaceStockpiles.pieces_for_tier(4), 10, "largest heap")


func _test_refresh_rebuilds_on_tier_change() -> void:
	var piles := WorkplaceStockpiles.new()
	var root := Node3D.new()
	add_child(root)
	var v := {
		"root": root,
		"workplaces": {"forest": Vector3(10, 0, 10)},
		"stockpile_tiers": {},
	}
	var player := Player.new("ai_0", false, "Test", 0)
	player.resources[ResourceConstants.Id.LUMBER] = 0
	var height := func(_x: float, _z: float) -> float: return 1.0
	piles.refresh(v, player, height)
	check_eq(int(v.stockpile_tiers.get("forest", -1)), 0, "empty stock is tier 0")
	check(v.stockpile_root.get_node_or_null("Heap_forest") == null, "no heap when empty")
	player.resources[ResourceConstants.Id.LUMBER] = 4
	piles.refresh(v, player, height)
	check_eq(int(v.stockpile_tiers.forest), 1, "4 lumber is tier 1")
	var heap: Node3D = v.stockpile_root.get_node_or_null("Heap_forest")
	check(heap != null, "heap appears")
	check_eq(heap.get_child_count(), WorkplaceStockpiles.pieces_for_tier(1), "tier 1 piece count")
	var before := heap.get_instance_id()
	player.resources[ResourceConstants.Id.LUMBER] = 5
	piles.refresh(v, player, height)
	var same: Node3D = v.stockpile_root.get_node_or_null("Heap_forest")
	check(same != null and same.get_instance_id() == before, "same tier does not rebuild")
	player.resources[ResourceConstants.Id.LUMBER] = 25
	piles.refresh(v, player, height)
	check_eq(int(v.stockpile_tiers.forest), 3, "25 lumber is tier 3")
	var bigger: Node3D = v.stockpile_root.get_node_or_null("Heap_forest")
	check(bigger != null and bigger.get_instance_id() != before, "tier change rebuilds")
	check_eq(bigger.get_child_count(), WorkplaceStockpiles.pieces_for_tier(3), "tier 3 piece count")
	player.resources[ResourceConstants.Id.LUMBER] = 0
	piles.refresh(v, player, height)
	check(v.stockpile_root.get_node_or_null("Heap_forest") == null, "empty again clears heap")
	root.queue_free()
