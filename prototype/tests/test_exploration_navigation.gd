extends "res://tests/test_suite.gd"

func _run_tests() -> void:
	var k := ExplorationKnowledge.new()
	var tiles: Array = []
	for x in range(2, 8):
		tiles.append([x, 5, "coast"])
	k.restore({"tiles": tiles}, 20)
	var start := Vector2i(2, 5)
	check_eq(ExplorationNavigation.next_step(k, start, 20, [], Vector2i(7, 5), 0), Vector2i(5, 5), "Known route advances three tiles")
	check_eq(ExplorationNavigation.next_step(k, start, 20, [Vector2i(3, 5)], Vector2i(7, 5), 0), Vector2i(-1, -1), "Blocked route")
	check_eq(ExplorationNavigation.next_step(k, start, 20, [], Vector2i(12, 5), 0), Vector2i(-1, -1), "Unknown route unavailable")
	var frontier := ExplorationNavigation.next_step(k, start, 20, [])
	check(frontier != start and ExplorationNavigation.is_water(k, frontier), "Reachable frontier on known water")
